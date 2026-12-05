import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mnscloud_conversations_app/main.dart';
import 'package:mnscloud_conversations_app/src/app/app_locale.dart';
import 'package:mnscloud_conversations_app/src/auth/session.dart';
import 'package:mnscloud_conversations_app/src/core/browser.dart' as browser;
import 'package:mnscloud_conversations_app/src/version/app_update_controller.dart';

import 'support/fake_backend.dart';
import 'support/test_app.dart';

const envA = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa';
const envB = 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb';

/// The inbox routes plus the session routes (profile, environments, sign out).
FakeBackend appBackend({List<Map<String, Object?>>? access}) {
  final backend = inboxBackend();
  backend.json('GET', 'user/profile', {
    'data': {'UserUUID': 'user-1', 'Email': 'ana@example.com', 'FirstName': 'Ana', 'LastName': 'Lima'},
  });
  backend.json('GET', 'user/access', {
    'data': {
      'access': access ??
          [
            {'EnvironmentUUID': envA, 'EnvironmentName': 'Alfa', 'IsDefault': 0},
            {'EnvironmentUUID': envB, 'EnvironmentName': 'Beta', 'IsDefault': 1},
          ],
    },
  });
  backend.json('POST', 'auth/signout', {'status': 'success'});
  return backend;
}

AppUpdateController quietUpdates() => AppUpdateController(
  reader: () async => null,
  runningVersion: '0.1.0',
  web: true,
);

Future<void> pumpApp(
  WidgetTester tester,
  SessionController session,
  AppUpdateController updates, {
  bool settle = true,
}) async {
  tester.view.physicalSize = const Size(1280, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    ConversationsApp(
      session: session,
      updates: updates,
      loadBrand: false,
      realtime: false,
    ),
  );
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    // A mocked navigation leaves the redirect spinner running indefinitely.
    await tester.pump();
  }
}

Future<void> unmount(WidgetTester tester, AppUpdateController updates) async {
  await tester.pumpWidget(const SizedBox());
  updates.dispose();
}

void main() {
  setUp(() {
    appLocale.value = const Locale('pt');
    browser.writeLocal(environmentKeyFor('user-1'), null);
  });
  tearDown(() => appLocale.value = null);

  testWidgets('a signed-in user lands on the inbox of the default environment', (tester) async {
    final backend = appBackend();
    final session = SessionController(backend.api());
    final updates = quietUpdates();
    await pumpApp(tester, session, updates);

    expect(find.text('MNSCloud Atendimento'), findsOneWidget);
    expect(find.byKey(const Key('environmentName')), findsOneWidget);
    expect(tester.widget<Text>(find.byKey(const Key('environmentName'))).data, 'Beta');
    expect(find.text('Minhas'), findsOneWidget);
    expect(find.byKey(const Key('conversation-c1')), findsOneWidget);
    // Every tenant call carries the selected environment.
    expect(
      backend.where('GET', 'conversations').every((r) => r.headers['X-Environment-UUID'] == envB),
      isTrue,
    );
    await unmount(tester, updates);
  });

  testWidgets('with several environments the selector switches and reloads the inbox', (tester) async {
    final backend = appBackend();
    final session = SessionController(backend.api());
    final updates = quietUpdates();
    await pumpApp(tester, session, updates);

    await tester.tap(find.byKey(const Key('environmentMenu')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('environment-$envA')));
    await tester.pumpAndSettle();

    expect(tester.widget<Text>(find.byKey(const Key('environmentName'))).data, 'Alfa');
    expect(backend.where('GET', 'conversations').last.headers['X-Environment-UUID'], envA);
    await unmount(tester, updates);
  });

  testWidgets('a single environment shows no selector', (tester) async {
    final backend = appBackend(
      access: [
        {'EnvironmentUUID': envA, 'EnvironmentName': 'Alfa'},
      ],
    );
    final session = SessionController(backend.api());
    final updates = quietUpdates();
    await pumpApp(tester, session, updates);
    expect(find.byKey(const Key('environmentMenu')), findsNothing);
    expect(find.byKey(const Key('accountMenu')), findsOneWidget);
    await unmount(tester, updates);
  });

  testWidgets('the unread summary shows in the header', (tester) async {
    final backend = appBackend();
    final session = SessionController(backend.api());
    final updates = quietUpdates();
    await pumpApp(tester, session, updates);
    final badge = tester.widget<Badge>(find.byKey(const Key('unreadSummary')));
    expect(badge.isLabelVisible, isTrue);
    expect((badge.label! as Text).data, '2');
    await unmount(tester, updates);
  });

  testWidgets('sign out asks the App and goes to the sign-in', (tester) async {
    final backend = appBackend();
    final visited = <String>[];
    final session = SessionController(backend.api(navigate: visited.add));
    final updates = quietUpdates();
    await pumpApp(tester, session, updates);

    await tester.tap(find.byKey(const Key('accountMenu')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('signOut')));
    await tester.pumpAndSettle();
    expect(backend.where('POST', 'auth/signout'), hasLength(1));
    expect(visited, ['/signin']);
    await unmount(tester, updates);
  });

  testWidgets('without a session the user is taken to the App sign-in', (tester) async {
    final backend = FakeBackend()..json('GET', 'user/profile', {}, status: 401);
    final visited = <String>[];
    final session = SessionController(backend.api(navigate: visited.add));
    final updates = quietUpdates();
    await pumpApp(tester, session, updates, settle: false);
    expect(session.status, SessionStatus.signedOut);
    expect(find.text('Levando você para o login…'), findsOneWidget);
    expect(visited, ['/signin?returnUrl=/conversations-app/']);
    await unmount(tester, updates);
  });

  testWidgets('a failed session check can be retried', (tester) async {
    final backend = FakeBackend()..json('GET', 'user/profile', {}, status: 500);
    final session = SessionController(backend.api(retryDelays: const []));
    final updates = quietUpdates();
    await pumpApp(tester, session, updates);
    expect(find.byKey(const Key('retrySession')), findsOneWidget);
    await unmount(tester, updates);
  });

  testWidgets('the language menu switches the whole app', (tester) async {
    final backend = appBackend();
    final session = SessionController(backend.api());
    final updates = quietUpdates();
    await pumpApp(tester, session, updates);

    await tester.tap(find.byKey(const Key('accountMenu')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('English'));
    await tester.pumpAndSettle();
    expect(find.text('Mine'), findsOneWidget);
    expect(find.text('Queue'), findsOneWidget);
    expect(appLocale.value, const Locale('en'));
    await unmount(tester, updates);
  });
}
