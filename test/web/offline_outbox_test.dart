@TestOn('browser')
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mnscloud_conversations_app/main.dart';
import 'package:mnscloud_conversations_app/src/app/app_locale.dart';
import 'package:mnscloud_conversations_app/src/auth/session.dart';
import 'package:mnscloud_conversations_app/src/offline/db_lock.dart';
import 'package:mnscloud_conversations_app/src/offline/offline_database.dart';
import 'package:mnscloud_conversations_app/src/offline/offline_database_name.dart';
import 'package:mnscloud_conversations_app/src/offline/offline_models.dart';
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

/// Real Chrome. What the page leaves in IndexedDB the moment the "Na fila" bubble shows (what a
/// reload keeps): the outbox item must be there and the draft must not, even when the text is typed
/// and sent inside the 500 ms draft debounce and the text field echoes the sent text afterwards.
void main() {
  setUp(() => appLocale.value = const Locale('pt'));
  tearDown(() => appLocale.value = null);

  for (final echo in [false, true]) {
    testWidgets('send inside the debounce window: outbox persisted, draft gone (echo: $echo)', (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final sent = <Map<String, dynamic>>[];
      final updates = AppUpdateController(reader: () async => null, runningVersion: '0.1.0', web: true);
      // The previous case left its page (and Web Lock) behind: wait until it is gone.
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
      final backend = _backend(sent);
      final pageStorage = WebOfflineStorageBackend(wasmUri: Uri.base.resolve('sqlite3mc.wasm'));
      final session = SessionController(backend.api(retryDelays: const []), offlineBackend: pageStorage);
      addTearDown(session.dispose);
      await tester.pumpWidget(
        ConversationsApp(session: session, updates: updates, loadBrand: false, realtime: false, offlineBackend: pageStorage),
      );
      await _waitFor(tester, find.byKey(const Key('conversation-c1')));
      await tester.tap(find.byKey(const Key('conversation-c1')));
      await _settle(tester);
      backend.down = true;

      const text = 'Digitada e enviada logo';
      await tester.enterText(find.byKey(const Key('composerField')), text);
      await tester.tap(find.byKey(const Key('sendMessage'))); // inside the 500 ms debounce
      await _settle(tester);
      await _waitFor(tester, find.text(text));
      expect(find.text(text), findsOneWidget); // the bubble (shown once durable)
      if (echo) {
        // The browser text field echoes the stale text back after the composer was cleared.
        await tester.enterText(find.byKey(const Key('composerField')), text);
      }
      await tester.pump(const Duration(milliseconds: 900));
      await _settle(tester);

      // What IndexedDB holds right now, read by a second, independent file system instance.
      final fresh = WebOfflineStorageBackend(wasmUri: Uri.base.resolve('sqlite3mc.wasm'));
      final db = await tester.runAsync(
        () => OfflineDatabase.open(userUuid: 'user-1', environmentUuid: _env, backend: fresh),
      );
      final outbox = db!.readOutbox(conversationUuid: 'c1');
      expect(outbox.map((i) => i.body), [text], reason: 'the queued item survives a reload');
      expect(outbox.single.state, OutboxState.queued);
      expect(db.readDraft('c1'), isNull, reason: 'a sent text never comes back as a draft');
      db.close();

      await tester.pumpWidget(const SizedBox());
      updates.dispose();
    });
  }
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
