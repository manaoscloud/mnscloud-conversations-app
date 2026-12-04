import 'package:flutter_test/flutter_test.dart';
import 'package:mnscloud_conversations_app/src/auth/session.dart';
import 'package:mnscloud_conversations_app/src/core/browser.dart' as browser;

import 'support/fake_backend.dart';

const envA = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa';
const envB = 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb';

FakeBackend sessionBackend({List<Map<String, Object?>>? access}) {
  return FakeBackend()
    ..json('GET', 'user/profile', {
      'data': {
        'UserUUID': 'u1',
        'Email': 'ana@example.com',
        'FirstName': 'Ana',
        'LastName': 'Lima',
      },
    })
    ..json('GET', 'user/access', {
      'data': {
        'access': access ??
            [
              {'EnvironmentUUID': envA, 'EnvironmentName': 'Alfa', 'IsDefault': 0},
              {'EnvironmentUUID': envB, 'EnvironmentName': 'Beta', 'IsDefault': 1},
            ],
      },
    });
}

void main() {
  setUp(() {
    browser.writeLocal(appEnvironmentKey, null);
    browser.writeLocal(environmentKeyFor('u1'), null);
  });

  test('the session is checked with user/profile and the default environment is used', () async {
    final backend = sessionBackend();
    final api = backend.api();
    final session = SessionController(api);
    await session.start();

    expect(session.status, SessionStatus.ready);
    expect(session.user!.displayName, 'Ana Lima');
    expect(session.user!.initials, 'AL');
    expect(session.environment!.uuid, envB);
    expect(api.environmentUuid, envB);
    expect(session.canSwitchEnvironment, isTrue);
    // The profile and access calls are session endpoints: no tenant header.
    expect(
      backend.requests.every((r) => !r.headers.containsKey('X-Environment-UUID')),
      isTrue,
    );
  });

  test('an unauthenticated user is sent to the App sign-in', () async {
    final backend = FakeBackend()
      ..json('GET', 'user/profile', {'message': 'unauthorized'}, status: 401);
    final visited = <String>[];
    final session = SessionController(backend.api(navigate: visited.add));
    await session.start();
    expect(session.status, SessionStatus.signedOut);
    expect(visited, ['/signin?returnUrl=/conversations-app/']);
  });

  test('a server error is a retryable failure, not a redirect', () async {
    final backend = FakeBackend()..json('GET', 'user/profile', {}, status: 500);
    final visited = <String>[];
    final session = SessionController(
      backend.api(navigate: visited.add, retryDelays: const []),
    );
    await session.start();
    expect(session.status, SessionStatus.failed);
    expect(visited, isEmpty);
  });

  test('the choice is remembered per user (only the environment uuid)', () async {
    final backend = sessionBackend();
    final session = SessionController(backend.api());
    await session.start();
    final alfa = session.environments.firstWhere((e) => e.uuid == envA);
    session.selectEnvironment(alfa);
    expect(session.environment!.uuid, envA);
    expect(browser.readLocal(environmentKeyFor('u1')), envA);

    // A new start restores it, whatever the default is.
    final again = SessionController(sessionBackend().api());
    await again.start();
    expect(again.environment!.uuid, envA);
    expect(again.api.environmentUuid, envA);
  });

  test('without a remembered choice the App environment, then the default, then the first', () {
    const list = [
      EnvironmentAccess(uuid: envA, name: 'Alfa'),
      EnvironmentAccess(uuid: envB, name: 'Beta', isDefault: true),
    ];
    expect(pickEnvironment(list, appChoice: envA)!.uuid, envA);
    expect(pickEnvironment(list)!.uuid, envB);
    expect(pickEnvironment(const [EnvironmentAccess(uuid: envA, name: 'x')])!.uuid, envA);
    // A remembered environment the user lost access to is ignored.
    expect(
      pickEnvironment(list, remembered: 'cccccccc-cccc-cccc-cccc-cccccccccccc')!.uuid,
      envB,
    );
    expect(pickEnvironment(const []), isNull);
  });

  test('a single environment does not show the selector', () async {
    final backend = sessionBackend(
      access: [
        {'EnvironmentUUID': envA, 'EnvironmentName': 'Alfa'},
      ],
    );
    final session = SessionController(backend.api());
    await session.start();
    expect(session.canSwitchEnvironment, isFalse);
    expect(session.environment!.uuid, envA);
  });
}
