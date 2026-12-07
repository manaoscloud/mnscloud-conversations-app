import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mnscloud_conversations_app/main.dart';
import 'package:mnscloud_conversations_app/src/app/app_locale.dart';
import 'package:mnscloud_conversations_app/src/auth/session.dart';
import 'package:mnscloud_conversations_app/src/auth/session_hint.dart';
import 'package:mnscloud_conversations_app/src/conversations/conversations_api.dart';
import 'package:mnscloud_conversations_app/src/core/api_client.dart';
import 'package:mnscloud_conversations_app/src/conversations/models.dart';
import 'package:mnscloud_conversations_app/src/offline/offline_storage.dart';
import 'package:mnscloud_conversations_app/src/notifications/deep_link.dart';
import 'package:mnscloud_conversations_app/src/offline/offline_api.dart';
import 'package:mnscloud_conversations_app/src/offline/offline_controller.dart';
import 'package:mnscloud_conversations_app/src/offline/offline_database.dart';
import 'package:mnscloud_conversations_app/src/offline/offline_database_name.dart';
import 'package:mnscloud_conversations_app/src/offline/offline_models.dart';
import 'package:mnscloud_conversations_app/src/offline/offline_storage_io.dart';
import 'package:mnscloud_conversations_app/src/version/app_update_controller.dart';

import 'support/fake_backend.dart';
import 'support/test_app.dart';

const _env = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa';
const _deviceId = '0123456789abcdef0123456789abcdef';
final _now = DateTime.now().toUtc();
final _csrfHash = sha256.convert(utf8.encode('csrf-token-1')).toString();

Map<String, Object?> _grant(DateTime issued) => {
  'status': 'success',
  'data': {
    'grant': {
      'uuid': 'grant-1',
      'deviceId': _deviceId,
      'deviceLabel': 'Chrome (Linux)',
      'issuedAt': issued.toIso8601String(),
      'expiresAt': issued.add(const Duration(hours: 72)).toIso8601String(),
    },
    'policy': {
      'enabled': true,
      'maxConversations': 50,
      'maxMessagesPerConversation': 100,
      'grantHours': 72,
      'outboxMax': 50,
      'revision': '1',
    },
    'previous': null,
  },
};

void _online(FakeBackend backend, {String user = 'user-1'}) {
  backend.json('GET', 'user/profile', {
    'data': {'UserUUID': user, 'Email': 'ana@example.com', 'FirstName': 'Ana', 'LastName': 'Lima'},
  });
  backend.json('GET', 'user/access', {
    'data': {
      'access': [
        {'EnvironmentUUID': _env, 'EnvironmentName': 'Alfa', 'IsDefault': 1},
      ],
    },
  });
  backend.json('POST', 'conversations/app/offline-grants', _grant(_now));
}

/// A previous online run: cache, one queued item and the session hint on disk.
Future<FileOfflineStorageBackend> _seed(Directory dir, FakeBackend backend) async {
  final storage = FileOfflineStorageBackend(dir, deviceId: _deviceId);
  final api = backend.api(retryDelays: const []);
  final offline = OfflineController(
    userUuid: 'user-1',
    environmentUuid: _env,
    offlineApi: OfflineApi(api),
    conversationsApi: ConversationsApi(api),
    backend: storage,
    isBrowserOnline: () => true,
    listenOnline: (_) => () {},
    listenVisibility: (_) => () {},
    persistStorage: () async {},
    acquireDbLock: (_) async => () {},
    enablePeriodicFlush: false,
  );
  await offline.start();
  await offline.cacheConversations([
    ConversationItem.fromJson(conversationJson('c1', assignedTo: 'user-1'))!,
  ]);
  final queued = OutboxItem(
    clientMessageId: 'cm-1',
    conversationUuid: 'c1',
    kind: 'text',
    body: 'Mensagem na fila',
    queuedAt: _now,
    grantUuid: 'grant-1',
  );
  await offline.database!.enqueueOutboxAndClearDraft(queued, outboxMax: 50);
  offline.dispose();
  await storage.writeSessionHint(
    SessionHint(
      userUuid: 'user-1',
      environmentUuid: _env,
      displayName: 'Ana Lima',
      environmentName: 'Alfa',
      locale: 'pt',
      csrfHash: _csrfHash,
    ).toJsonString(),
  );
  return storage;
}

SessionController _session(
  FakeBackend backend,
  OfflineStorageBackend storage, {
  List<String>? visited,
  Map<String, String> cookies = const {csrfCookieName: 'csrf-token-1'},
}) => SessionController(
  backend.api(
    navigate: (visited ?? <String>[]).add,
    retryDelays: const [],
    cookies: cookies,
  ),
  offlineBackend: storage,
  acquireDbLock: (_) async => () {},
  listenOnline: (fn) {
    onlineListener = fn;
    return () => onlineListener = null;
  },
  retryBase: const Duration(milliseconds: 50),
  retryMax: const Duration(milliseconds: 100),
);

void Function(bool)? onlineListener;

void main() {
  setUp(() => appLocale.value = const Locale('pt'));
  tearDown(() => appLocale.value = null);

  group('session auto retry', () {
    test('a network failure retries by itself: online event and timer, no click', () async {
      final backend = FakeBackend()..down = true;
      _online(backend);
      final session = _session(backend, MemoryOfflineStorageBackend());
      addTearDown(session.dispose);
      await session.start();
      expect(session.status, SessionStatus.failed);

      // The network returns: the browser online event retries immediately.
      backend.down = false;
      onlineListener!(true);
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(session.status, SessionStatus.ready);
    });

    test('the timer retries with backoff while the failure lasts', () async {
      final backend = FakeBackend()..down = true;
      _online(backend);
      final session = _session(backend, MemoryOfflineStorageBackend());
      addTearDown(session.dispose);
      await session.start();
      final first = backend.requests.length;
      await Future<void>.delayed(const Duration(milliseconds: 80));
      expect(backend.requests.length, greaterThan(first)); // retried on its own
      backend.down = false;
      await Future<void>.delayed(const Duration(milliseconds: 250));
      expect(session.status, SessionStatus.ready);
    });

    test('a 401 stops the retries and writes no hint', () async {
      final backend = FakeBackend()..json('GET', 'user/profile', {}, status: 401);
      final storage = MemoryOfflineStorageBackend();
      final session = _session(backend, storage);
      addTearDown(session.dispose);
      await session.start();
      expect(session.status, SessionStatus.signedOut);
      expect(await storage.readSessionHint(), isNull);
    });
  });

  group('session hint', () {
    test('written after a successful start and removed on sign-out', () async {
      final backend = FakeBackend();
      _online(backend);
      backend.json('POST', 'auth/signout', {'status': 'success'});
      final storage = MemoryOfflineStorageBackend();
      final session = _session(backend, storage);
      addTearDown(session.dispose);
      await session.start();
      final hint = SessionHint.parse(await storage.readSessionHint())!;
      expect(hint.userUuid, 'user-1');
      expect(hint.environmentUuid, _env);
      expect(hint.displayName, 'Ana Lima');
      expect(hint.csrfHash, _csrfHash);
      expect(hint.toJsonString(), isNot(contains('csrf-token-1')));
      await session.signOut();
      expect(await storage.readSessionHint(), isNull);
    });
  });

  group('hint bound to the browser session', () {
    late Directory dir;
    setUp(() => dir = Directory.systemTemp.createTempSync('mnscloud_bind_'));
    tearDown(() => dir.deleteSync(recursive: true));

    Future<SessionController> boot(
      OfflineStorageBackend storage, {
      Map<String, String> cookies = const {csrfCookieName: 'csrf-token-1'},
      FakeBackend? backend,
    }) async {
      final session = _session(backend ?? (FakeBackend()..down = true), storage, cookies: cookies);
      addTearDown(session.dispose);
      await session.start();
      return session;
    }

    test('same cookie boots offline', () async {
      final seed = inboxBackend();
      _online(seed);
      final storage = await _seed(dir, seed);
      expect((await boot(storage)).offlineBoot, isTrue);
    });

    test('after an App sign-out (cookie gone) there is no boot', () async {
      final seed = inboxBackend();
      _online(seed);
      final storage = await _seed(dir, seed);
      final session = await boot(storage, cookies: const {});
      expect(session.offlineBoot, isFalse);
      expect(session.status, SessionStatus.failed);
      expect(session.user, isNull);
      // The hint stays for the same user's next online start.
      expect(await storage.readSessionHint(), isNotNull);
    });

    test('another user signed in (different cookie): no boot, the old cache is never shown', () async {
      final seed = inboxBackend();
      _online(seed);
      final storage = await _seed(dir, seed);
      final session = await boot(storage, cookies: const {csrfCookieName: 'someone-else'});
      expect(session.offlineBoot, isFalse);
      expect(session.status, SessionStatus.failed);
      expect(session.user, isNull);
      expect(session.environment, isNull);
    });

    test('a hint without a cookie hash never boots', () async {
      final seed = inboxBackend();
      _online(seed);
      final storage = await _seed(dir, seed);
      await storage.writeSessionHint(
        const SessionHint(userUuid: 'user-1', environmentUuid: _env).toJsonString(),
      );
      expect((await boot(storage)).offlineBoot, isFalse);
    });

    test('a 401 deletes the hint, from start() and from any API call', () async {
      final seed = inboxBackend();
      _online(seed);
      final storage = await _seed(dir, seed);
      final backend = FakeBackend()..json('GET', 'user/profile', {}, status: 401);
      final session = await boot(storage, backend: backend);
      expect(session.status, SessionStatus.signedOut);
      expect(await storage.readSessionHint(), isNull);

      await storage.writeSessionHint(
        SessionHint(userUuid: 'user-1', environmentUuid: _env, csrfHash: _csrfHash).toJsonString(),
      );
      backend.json('GET', 'conversations/x', {}, status: 401);
      final other = _session(backend, storage);
      addTearDown(other.dispose);
      await expectLater(other.api.get('conversations/x'), throwsA(isA<ApiException>()));
      await Future<void>.delayed(Duration.zero);
      expect(await storage.readSessionHint(), isNull);
    });

    test('while offline-booted a 503 keeps the shell and retries; a 403 ends it', () async {
      final seed = inboxBackend();
      _online(seed);
      final storage = await _seed(dir, seed);
      final backend = FakeBackend()..down = true;
      final session = await boot(storage, backend: backend);
      expect(session.offlineBoot, isTrue);
      backend.down = false;
      backend.json('GET', 'user/profile', {'status': 'error'}, status: 503);
      onlineListener!(true);
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(session.offlineBoot, isTrue);
      expect(session.status, SessionStatus.ready);
      backend.json('GET', 'user/profile', {'status': 'error'}, status: 403);
      onlineListener?.call(true);
      await Future<void>.delayed(const Duration(milliseconds: 120));
      expect(session.offlineBoot, isFalse);
      expect(session.status, SessionStatus.signedOut);
      expect(storage.deleted, isEmpty);
    });

    test('502/503/504 on a cold reload are treated like no answer: offline boot and retry', () async {
      final seed = inboxBackend();
      _online(seed);
      final storage = await _seed(dir, seed);
      for (final status in [502, 503, 504]) {
        final backend = FakeBackend()..json('GET', 'user/profile', {'status': 'error'}, status: status);
        final session = await boot(storage, backend: backend);
        expect(session.offlineBoot, isTrue, reason: 'status $status');
      }
      // Another cookie: no boot, but the retry is armed (status failed, then recovers).
      final backend = FakeBackend()..json('GET', 'user/profile', {'status': 'error'}, status: 503);
      _online(backend);
      backend.json('GET', 'user/profile', {'status': 'error'}, status: 503);
      final session = await boot(
        MemoryOfflineStorageBackend(),
        backend: backend,
      );
      expect(session.status, SessionStatus.failed);
      backend.json('GET', 'user/profile', {
        'data': {'UserUUID': 'user-1', 'Email': 'a@b.c', 'FirstName': 'A', 'LastName': 'B'},
      });
      await Future<void>.delayed(const Duration(milliseconds: 250));
      expect(session.status, SessionStatus.ready);
    });

    test('the 403 branch drops the hint, and a 401 awaits the delete before navigating', () async {
      final seed = inboxBackend();
      _online(seed);
      final storage = await _seed(dir, seed);
      final backend = FakeBackend()..down = true;
      final session = await boot(storage, backend: backend);
      expect(session.offlineBoot, isTrue);
      backend.down = false;
      backend.json('GET', 'user/profile', {'status': 'error'}, status: 403);
      onlineListener!(true);
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(session.status, SessionStatus.signedOut);
      expect(await storage.readSessionHint(), isNull);

      // 401: at the moment of navigation the hint is already gone.
      await storage.writeSessionHint(
        SessionHint(userUuid: 'user-1', environmentUuid: _env, csrfHash: _csrfHash).toJsonString(),
      );
      String? atNavigation = 'unset';
      final b2 = FakeBackend()..json('GET', 'conversations/x', {}, status: 401);
      final s2 = SessionController(
        b2.api(
          navigate: (_) => storage.readSessionHint().then((v) => atNavigation = v),
          retryDelays: const [],
        ),
        offlineBackend: storage,
        listenOnline: (_) => () {},
      );
      addTearDown(s2.dispose);
      await expectLater(s2.api.get('conversations/x'), throwsA(isA<ApiException>()));
      await Future<void>.delayed(Duration.zero);
      expect(atNavigation, isNull);
    });

    test('the lock of the offline boot is kept and handed over once, never released early', () async {
      final seed = inboxBackend();
      _online(seed);
      final storage = await _seed(dir, seed);
      var released = 0;
      final session = SessionController(
        (FakeBackend()..down = true).api(retryDelays: const []),
        offlineBackend: storage,
        acquireDbLock: (_) async => () => released++,
        listenOnline: (_) => () {},
      );
      addTearDown(session.dispose);
      await session.start();
      expect(session.offlineBoot, isTrue);
      expect(released, 0, reason: 'a release would let the shell request be refused');
      expect(session.takeBootLock('other-db'), isNull);
      final lock = session.takeBootLock(offlineDatabaseName('user-1', _env));
      expect(lock, isNotNull);
      expect(session.takeBootLock(offlineDatabaseName('user-1', _env)), isNull);
      lock!();
      expect(released, 1);
    });

    test('an untaken boot lock is released when the offline boot ends', () async {
      final seed = inboxBackend();
      _online(seed);
      final storage = await _seed(dir, seed);
      var released = 0;
      final backend = FakeBackend()..down = true;
      final session = SessionController(
        backend.api(retryDelays: const []),
        offlineBackend: storage,
        acquireDbLock: (_) async => () => released++,
        listenOnline: (fn) {
          onlineListener = fn;
          return () {};
        },
      );
      addTearDown(session.dispose);
      await session.start();
      expect(released, 0);
      backend.down = false;
      backend.json('GET', 'user/profile', {}, status: 401);
      onlineListener!(true);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(released, 1);
    });

    test('selecting an environment rewrites the hint (environment and cookie hash)', () async {
      final backend = FakeBackend();
      _online(backend);
      backend.json('GET', 'user/access', {
        'data': {
          'access': [
            {'EnvironmentUUID': _env, 'EnvironmentName': 'Alfa', 'IsDefault': 1},
            {'EnvironmentUUID': 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb', 'EnvironmentName': 'Beta'},
          ],
        },
      });
      final storage = MemoryOfflineStorageBackend();
      final session = _session(backend, storage);
      addTearDown(session.dispose);
      await session.start();
      session.selectEnvironment(session.environments.last);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      final hint = SessionHint.parse(await storage.readSessionHint())!;
      expect(hint.environmentUuid, 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb');
      expect(hint.environmentName, 'Beta');
      expect(hint.csrfHash, _csrfHash);
    });
  });

  group('offline boot from the hint', () {
    late Directory dir;
    setUp(() => dir = Directory.systemTemp.createTempSync('mnscloud_boot_'));
    tearDown(() => dir.deleteSync(recursive: true));

    test('boots offline from the hint when database and grant are valid', () async {
      final seedBackend = inboxBackend();
      _online(seedBackend);
      final storage = await _seed(dir, seedBackend);
      final backend = FakeBackend()..down = true;
      final session = _session(backend, storage);
      addTearDown(session.dispose);
      await session.start();
      expect(session.status, SessionStatus.ready);
      expect(session.offlineBoot, isTrue);
      expect(session.user!.uuid, 'user-1');
      expect(session.user!.displayName, 'Ana Lima');
      expect(session.environment!.uuid, _env);
    });

    test('no hint, expired grant or missing database keep the error screen state', () async {
      final seedBackend = inboxBackend();
      _online(seedBackend);
      final storage = await _seed(dir, seedBackend);
      await storage.deleteSessionHint();
      final backend = FakeBackend()..down = true;
      final noHint = _session(backend, storage);
      addTearDown(noHint.dispose);
      await noHint.start();
      expect(noHint.status, SessionStatus.failed);
      expect(noHint.offlineBoot, isFalse);

      await storage.writeSessionHint(
        SessionHint(userUuid: 'user-1', environmentUuid: _env, csrfHash: _csrfHash).toJsonString(),
      );
      final expired = SessionController(
        backend.api(retryDelays: const []),
        offlineBackend: storage,
        acquireDbLock: (_) async => () {},
        now: () => _now.add(const Duration(days: 30)),
        listenOnline: (_) => () {},
      );
      addTearDown(expired.dispose);
      await expired.start();
      expect(expired.status, SessionStatus.failed);

      await storage.writeSessionHint(
        SessionHint(userUuid: 'user-9', environmentUuid: _env, csrfHash: _csrfHash).toJsonString(),
      );
      final other = _session(backend, storage);
      addTearDown(other.dispose);
      await other.start();
      expect(other.status, SessionStatus.failed); // no database for that user
    });

    testWidgets('a deep link survives a confirmation that switches environment', (tester) async {
      final seedBackend = inboxBackend();
      _online(seedBackend);
      final storage = await _seed(dir, seedBackend);
      const envB = 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb';
      final backend = inboxBackend()..down = true;
      _online(backend);
      backend.json('GET', 'user/access', {
        'data': {
          'access': [
            {'EnvironmentUUID': _env, 'EnvironmentName': 'Alfa', 'IsDefault': 1},
            {'EnvironmentUUID': envB, 'EnvironmentName': 'Beta'},
          ],
        },
      });
      backend.json('GET', 'conversations/c2', {'data': conversationJson('c2', name: 'João Alves')});
      final session = SessionController(
        backend.api(retryDelays: const []),
        deepLink: const DeepLink(conversationUuid: 'c2', environmentUuid: envB),
        offlineBackend: storage,
        acquireDbLock: (_) async => () {},
        listenOnline: (fn) {
          onlineListener = fn;
          return () => onlineListener = null;
        },
        retryBase: const Duration(milliseconds: 50),
        retryMax: const Duration(milliseconds: 100),
      );
      final updates = AppUpdateController(reader: () async => null, runningVersion: '0.1.0', web: true);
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
          offlineBackend: storage,
        ),
      );
      await tester.pumpAndSettle();
      expect(session.offlineBoot, isTrue);

      backend.down = false;
      onlineListener!(true);
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(session.environment!.uuid, envB);
      expect(backend.requests.any((r) => r.route == 'conversations/c2' && r.method == 'GET'), isTrue);
      await tester.pumpWidget(const SizedBox());
      updates.dispose();
    });

    for (final scenario in ['same user', 'other user', '401']) {
      testWidgets('reload offline then the network returns: $scenario', (tester) async {
        // Real file I/O of the seeded database.
        await tester.runAsync(() async {});
        final seedBackend = inboxBackend();
        _online(seedBackend);
        final storage = await _seed(dir, seedBackend);

        final backend = inboxBackend()..down = true;
        _online(backend, user: scenario == 'other user' ? 'user-2' : 'user-1');
        if (scenario == '401') {
          backend.json('GET', 'user/profile', {}, status: 401);
        }
        final sent = <Map<String, dynamic>>[];
        backend.on('POST', 'conversations/c1/messages', (req) {
          sent.add(Map<String, dynamic>.from(req.json));
          return FakeBackend.jsonResponse({'status': 'success', 'data': {}}, 201);
        });
        final visited = <String>[];
        final session = _session(backend, storage, visited: visited);
        final updates = AppUpdateController(reader: () async => null, runningVersion: '0.1.0', web: true);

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
            offlineBackend: storage,
          ),
        );
        await tester.pumpAndSettle();

        // Before the server confirms the user nothing but the session check talks to it.
        expect(
          backend.requests.map((r) => r.route).toSet(),
          {'user/profile'},
        );
        // Offline session: cache and queue are on screen, no error screen.
        expect(find.byKey(const Key('retrySession')), findsNothing);
        expect(find.byKey(const Key('conversation-c1')), findsOneWidget);
        expect(find.byKey(const Key('offlineBanner')), findsOneWidget);
        await tester.tap(find.byKey(const Key('conversation-c1')));
        await tester.pumpAndSettle();
        expect(find.text('Mensagem na fila'), findsOneWidget);

        // A new reply can still be queued.
        await tester.enterText(find.byKey(const Key('composerField')), 'Nova resposta offline');
        await tester.tap(find.byKey(const Key('sendMessage')));
        await tester.pumpAndSettle();
        expect(find.text('Nova resposta offline'), findsOneWidget);
        expect(sent, isEmpty);

        // The network returns: the session retries on the online event.
        backend.down = false;
        onlineListener!(true);
        for (var i = 0; i < 5; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }

        if (scenario == 'same user') {
          expect(session.offlineBoot, isFalse);
          expect(session.status, SessionStatus.ready);
          expect(sent.map((m) => m['body']), containsAll(['Mensagem na fila', 'Nova resposta offline']));
          expect(visited, isEmpty);
        } else {
          expect(session.status, SessionStatus.signedOut);
          expect(sent, isEmpty);
          expect(visited, isNotEmpty); // the normal sign-in
          expect(find.byKey(const Key('conversation-c1')), findsNothing);
          // Closed, not wiped: database file, key and hint are still there.
          expect(storage.deleted, isEmpty);
          expect(storage.fileFor(offlineDatabaseName('user-1', _env)).existsSync(), isTrue);
          // A's queue is untouched: neither sent nor rejected, and nothing of B was written.
          final db = await OfflineDatabase.open(
            userUuid: 'user-1',
            environmentUuid: _env,
            backend: storage,
          );
          final states = db.readOutbox().map((i) => i.state).toSet();
          expect(states, {OutboxState.queued});
          expect(db.readConversations().map((c) => c.uuid), ['c1']);
          db.close();
          expect(
            backend.requests.where((r) => r.method == 'POST' && r.route != 'x').toList(),
            isEmpty,
          );
        }
        await tester.pumpWidget(const SizedBox());
        updates.dispose();
      });
    }
  });
}
