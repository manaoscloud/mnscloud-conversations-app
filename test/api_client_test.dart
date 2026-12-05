import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mnscloud_conversations_app/src/core/api_client.dart';
import 'package:mnscloud_conversations_app/src/core/ids.dart';
import 'package:mnscloud_conversations_app/src/version/client_identity.dart';

import 'support/fake_backend.dart';

void main() {
  test('every call carries the client identity and the selected environment', () async {
    final backend = FakeBackend()..json('GET', 'conversations', {'data': {}});
    final api = backend.api()..environmentUuid = '11111111-2222-3333-4444-555555555555';
    await api.get('conversations', query: {'assigned': 'me', 'search': ''});
    final request = backend.requests.single;
    expect(request.uri.queryParameters, {'assigned': 'me'});
    expect(request.headers['X-Mns-Client'], startsWith('conversations-app/'));
    expect(request.headers['X-Mns-Client-Platform'], 'web');
    expect(
      request.headers['X-Environment-UUID'],
      '11111111-2222-3333-4444-555555555555',
    );
    // Reads never send the CSRF header.
    expect(request.headers.containsKey('X-CSRF-Token'), isFalse);
  });

  test('session endpoints do not send the tenant, except user/me (the App rule)', () {
    expect(ApiClient.sendsEnvironment('user/profile'), isFalse);
    expect(ApiClient.sendsEnvironment('user/access'), isFalse);
    expect(ApiClient.sendsEnvironment('auth/signout'), isFalse);
    expect(ApiClient.sendsEnvironment('user/me'), isTrue);
    expect(ApiClient.sendsEnvironment('conversations'), isTrue);
    expect(ApiClient.sendsEnvironment('/conversations/unread-summary'), isTrue);
  });

  test('mutations send the CSRF header from the App cookie and an idempotency key', () async {
    final backend = FakeBackend()
      ..json('POST', 'conversations/c1/read', {'status': 'success'});
    final api = backend.api(cookies: {csrfCookieName: 'abc123'});
    await api.post('conversations/c1/read');
    final headers = backend.requests.single.headers;
    expect(headers[csrfHeaderName], 'abc123');
    expect(headers['Idempotency-Key'], isNotEmpty);
    expect(headers['Content-Type'], contains('application/json'));
  });

  test('without the cookie no CSRF header is sent', () async {
    final backend = FakeBackend()..json('PUT', 'conversations/c1', {'data': {}});
    await backend.api(cookies: const {}).put('conversations/c1', body: {'a': 1});
    expect(backend.requests.single.headers.containsKey(csrfHeaderName), isFalse);
  });

  test('a 401 leaves once for the App sign-in with the return url', () async {
    final backend = FakeBackend()
      ..json('GET', 'user/profile', {'message': 'no session'}, status: 401)
      ..json('GET', 'conversations', {'message': 'no session'}, status: 401);
    final visited = <String>[];
    final api = backend.api(navigate: visited.add);
    await expectLater(
      api.get('user/profile'),
      throwsA(isA<ApiException>().having((e) => e.status, 'status', 401)),
    );
    await expectLater(api.get('conversations'), throwsA(isA<ApiException>()));
    expect(visited, ['/signin?returnUrl=/conversations-app/']);
    expect(api.leaving, isTrue);
  });

  test('sign out calls the App endpoint and goes to the sign-in', () async {
    final backend = FakeBackend()..json('POST', 'auth/signout', {'status': 'success'});
    final visited = <String>[];
    await backend.api(navigate: visited.add).signOut();
    expect(backend.where('POST', 'auth/signout'), hasLength(1));
    expect(visited, ['/signin']);
  });

  test('a retried send repeats the same body (clientMessageId) and idempotency key', () async {
    var calls = 0;
    final backend = FakeBackend()
      ..on('POST', 'conversations/c1/messages', (request) {
        calls++;
        if (calls < 3) return http.Response('boom', 503);
        return FakeBackend.jsonResponse({'data': {}}, 201);
      });
    final clientMessageId = newUuidV4();
    await backend.api().post(
      'conversations/c1/messages',
      body: {'kind': 'text', 'body': 'Oi', 'clientMessageId': clientMessageId},
    );
    final sent = backend.where('POST', 'conversations/c1/messages').toList();
    expect(sent, hasLength(3));
    expect({for (final r in sent) r.json['clientMessageId']}, {clientMessageId});
    expect({for (final r in sent) r.headers['Idempotency-Key']}, hasLength(1));
  });

  test('a client error is not retried and carries the API code', () async {
    final backend = FakeBackend()
      ..json('POST', 'conversations/c1/messages', {
        'status': 'error',
        'code': 'CONVERSATION_WINDOW_CLOSED',
        'message': 'closed',
      }, status: 409);
    await expectLater(
      backend.api().post('conversations/c1/messages', body: {'body': 'x'}),
      throwsA(
        isA<ApiException>()
            .having((e) => e.code, 'code', 'CONVERSATION_WINDOW_CLOSED')
            .having((e) => e.isConflict, 'conflict', isTrue),
      ),
    );
    expect(backend.requests, hasLength(1));
  });

  test('reads give up after the retries and report a network failure as status 0', () async {
    final api = ApiClient(
      client: _FailingClient(),
      baseUrl: '/api/v1',
      cookies: (_) => null,
      navigate: (_) {},
      retryDelays: const [Duration.zero],
      sleep: (_) async {},
    );
    await expectLater(
      api.get('conversations'),
      throwsA(isA<ApiException>().having((e) => e.isNetwork, 'network', isTrue)),
    );
  });

  test('426 CLIENT_VERSION_UNSUPPORTED marks the client as rejected', () async {
    clientVersionRejected.value = false;
    final backend = FakeBackend()
      ..json('GET', 'conversations', {
        'code': clientVersionUnsupportedCode,
      }, status: 426);
    await expectLater(backend.api().get('conversations'), throwsA(isA<ApiException>()));
    expect(clientVersionRejected.value, isTrue);
    clientVersionRejected.value = false;
  });

  test('uuid v4 and environment uuid normalization', () {
    expect(newUuidV4(), matches(RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$')));
    expect(newUuidV4(), isNot(newUuidV4()));
    expect(
      normalizeUuid('AAAAAAAABBBBCCCCDDDDEEEEEEEEEEEE'),
      'aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee',
    );
    expect(normalizeUuid('null'), isNull);
  });
}

class _FailingClient extends http.BaseClient {
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) =>
      Future.error(http.ClientException('offline'));
}
