@TestOn('browser')
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mnscloud_conversations_app/main.dart';
import 'package:mnscloud_conversations_app/src/app/app_locale.dart';
import 'package:mnscloud_conversations_app/src/auth/session.dart';
import 'package:mnscloud_conversations_app/src/offline/db_lock.dart';
import 'package:mnscloud_conversations_app/src/offline/offline_database_name.dart';
import 'package:mnscloud_conversations_app/src/offline/offline_storage_web.dart';
import 'package:mnscloud_conversations_app/src/version/app_update_controller.dart';

import '../support/fake_backend.dart';
import '../support/test_app.dart';

const _env = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa';

Map<String, Object?> _grant() {
  final issued = DateTime.now().toUtc();
  return {
    'status': 'success',
    'data': {
      'grant': {
        'uuid': 'grant-1',
        'deviceId': '0123456789abcdef0123456789abcdef',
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
}

FakeBackend _backend(List<Map<String, dynamic>> sent) {
  final backend = inboxBackend();
  backend.json('GET', 'user/profile', {
    'data': {'UserUUID': 'user-1', 'Email': 'ana@example.com', 'FirstName': 'Ana', 'LastName': 'Lima'},
  });
  backend.json('GET', 'user/access', {
    'data': {
      'access': [
        {'EnvironmentUUID': _env, 'EnvironmentName': 'Alfa', 'IsDefault': 1},
      ],
    },
  });
  backend.on('POST', 'conversations/app/offline-grants', (_) => FakeBackend.jsonResponse(_grant()));
  backend.on('POST', 'conversations/c1/messages', (req) {
    sent.add(Map<String, dynamic>.from(req.json));
    return FakeBackend.jsonResponse({'status': 'success', 'data': {}}, 201);
  });
  return backend;
}

/// Real Chrome: real IndexedDB, real Web Locks, real sqlite3mc. Simulates "send offline, reload
/// offline, network returns" (DEV browser acceptance, C6).
void main() {
  setUp(() => appLocale.value = const Locale('pt'));
  tearDown(() => appLocale.value = null);

  testWidgets('a reply queued offline survives a reload and is delivered once the session is confirmed', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final sent = <Map<String, dynamic>>[];
    final updates = AppUpdateController(reader: () async => null, runningVersion: '0.1.0', web: true);

    // ---- Page 1: signed in, network drops, reply queued -----------------------------------
    final backend1 = _backend(sent);
    // Each page has its own sqlite wasm instance and IndexedDB file system, like a real reload:
    // page 2 only sees what page 1 left in IndexedDB.
    final page1Storage = WebOfflineStorageBackend(wasmUri: Uri.base.resolve('sqlite3mc.wasm'));
    final page2Storage = WebOfflineStorageBackend(wasmUri: Uri.base.resolve('sqlite3mc.wasm'));
    final session1 = SessionController(backend1.api(retryDelays: const []), offlineBackend: page1Storage);
    await tester.runAsync(() async {});
    await tester.pumpWidget(
      ConversationsApp(session: session1, updates: updates, loadBrand: false, realtime: false, offlineBackend: page1Storage),
    );
    await _settle(tester);
    await _waitFor(tester, find.byKey(const Key('conversation-c1')));
    await tester.tap(find.byKey(const Key('conversation-c1')));
    await _settle(tester);
    backend1.down = true;
    await tester.enterText(find.byKey(const Key('composerField')), 'Fila antes do reload');
    await tester.tap(find.byKey(const Key('sendMessage')));
    await _settle(tester);
    // The bubble shows only once the item is durable in IndexedDB.
    await _waitFor(tester, find.text('Fila antes do reload'));
    expect(find.text('Fila antes do reload'), findsOneWidget);
    expect(sent, isEmpty);

    // ---- Reload: the page goes away right after the bubble showed ---------------------------
    await tester.pumpWidget(const SizedBox());
    await _settle(tester);
    session1.dispose();
    // A reload frees the page's Web Locks before the next page starts; wait for that here.
    await tester.runAsync(() async {
      final name = offlineDatabaseName('user-1', _env);
      for (var i = 0; i < 50; i++) {
        final free = await acquireExclusiveDbLock(name);
        if (free != null) {
          free();
          break;
        }
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
    });

    // ---- Page 2: still offline ----------------------------------------------------------------
    final backend2 = _backend(sent)..down = true;
    final session2 = SessionController(
      backend2.api(retryDelays: const []),
      offlineBackend: page2Storage,
      retryBase: const Duration(milliseconds: 200),
      retryMax: const Duration(milliseconds: 400),
    );
    addTearDown(session2.dispose);
    await tester.pumpWidget(
      ConversationsApp(session: session2, updates: updates, loadBrand: false, realtime: false, offlineBackend: page2Storage),
    );
    await _settle(tester);
    expect(session2.offlineBoot, isTrue, reason: 'offline boot from the hint');
    expect(find.byKey(const Key('offlineBanner')), findsOneWidget);
    await _waitFor(tester, find.byKey(const Key('conversation-c1')));
    await tester.tap(find.byKey(const Key('conversation-c1')));
    await _settle(tester);
    expect(find.text('Fila antes do reload'), findsOneWidget, reason: 'queued bubble after the reload');

    // ---- The network returns ---------------------------------------------------------------------
    backend2.down = false;
    for (var i = 0; i < 30 && sent.isEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(session2.offlineBoot, isFalse);
    expect(sent.map((m) => m['body']), ['Fila antes do reload']);
    await tester.pumpWidget(const SizedBox());
    updates.dispose();
  });
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 60)));
    await tester.pump(const Duration(milliseconds: 60));
  }
}

Future<void> _waitFor(WidgetTester tester, Finder finder) async {
  for (var i = 0; i < 30 && finder.evaluate().isEmpty; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await tester.pump(const Duration(milliseconds: 50));
  }
}
