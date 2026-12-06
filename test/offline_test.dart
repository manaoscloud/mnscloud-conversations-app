import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mnscloud_conversations_app/src/conversations/conversations_api.dart';
import 'package:mnscloud_conversations_app/src/conversations/inbox_controller.dart';
import 'package:mnscloud_conversations_app/src/conversations/models.dart';
import 'package:mnscloud_conversations_app/src/offline/offline_api.dart';
import 'package:mnscloud_conversations_app/src/offline/offline_controller.dart';
import 'package:mnscloud_conversations_app/src/offline/offline_database.dart';
import 'package:mnscloud_conversations_app/src/offline/offline_database_name.dart';
import 'package:mnscloud_conversations_app/src/offline/offline_models.dart';
import 'package:mnscloud_conversations_app/src/offline/offline_storage_io.dart';
import 'package:sqlite3/sqlite3.dart' as sqlite;

import 'support/fake_backend.dart';
import 'support/test_app.dart';

const _envA = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa';
const _envB = 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb';
const _deviceId = '0123456789abcdef0123456789abcdef';

Map<String, Object?> grantIssueBody({
  String grantUuid = 'grant-1',
  String deviceId = _deviceId,
  String deviceLabel = 'Chrome (Linux)',
  DateTime? issuedAt,
  DateTime? expiresAt,
  Map<String, Object?>? policy,
  Map<String, Object?>? previous,
}) {
  final issued = (issuedAt ?? DateTime.utc(2026, 12, 6, 10)).toUtc();
  final expires = (expiresAt ?? issued.add(const Duration(hours: 72))).toUtc();
  return {
    'status': 'success',
    'data': {
      'grant': {
        'uuid': grantUuid,
        'deviceId': deviceId,
        'deviceLabel': deviceLabel,
        'issuedAt': issued.toIso8601String(),
        'expiresAt': expires.toIso8601String(),
      },
      'policy':
          policy ??
          {
            'enabled': true,
            'maxConversations': 50,
            'maxMessagesPerConversation': 100,
            'grantHours': 72,
            'outboxMax': 50,
            'revision': '1',
          },
      'previous': previous,
    },
  };
}

void main() {
  group('offline database naming and encryption', () {
    test('database name is deterministic per (user, environment)', () {
      final a = offlineDatabaseName('user-1', _envA);
      final aUpper = offlineDatabaseName('USER-1', _envA.toUpperCase());
      final b = offlineDatabaseName('user-1', _envB);
      final otherUser = offlineDatabaseName('user-2', _envA);
      expect(a, matches(RegExp(r'^mnscloud-conversations-[0-9a-f]{16}$')));
      expect(a, aUpper);
      expect(a, isNot(b));
      expect(a, isNot(otherUser));
    });

    test('encrypted file has no plaintext SQLite header, rejects wrong key and survives reopen', () async {
      final dir = Directory.systemTemp.createTempSync('mnscloud_offline_test_');
      addTearDown(() {
        if (dir.existsSync()) dir.deleteSync(recursive: true);
      });
      final backend = FileOfflineStorageBackend(dir, deviceId: _deviceId);
      final db = await OfflineDatabase.open(
        userUuid: 'user-1',
        environmentUuid: _envA,
        backend: backend,
      );
      expect(db.isEncrypted, isTrue);

      await db.saveDraft('c1', 'Mensagem secreta do cliente 998877');
      await db.upsertConversations(
        [conversationJson('c1', lastMessage: 'Segredo confidencial')],
        syncedAt: DateTime.utc(2026, 12, 6, 12),
        maxConversations: 50,
      );
      expect(backend.flushed, isNotEmpty);
      db.close();

      final file = backend.fileFor(db.dbName);
      final rawBytes = file.readAsBytesSync();
      final latin = latin1.decode(rawBytes);
      expect(latin, isNot(startsWith('SQLite format 3')));
      expect(latin, isNot(contains('Mensagem secreta')));
      expect(latin, isNot(contains('Segredo confidencial')));

      // Opening directly with a wrong key must fail.
      final rawDb = sqlite.sqlite3.open(file.path);
      rawDb.execute("PRAGMA key = '${'0' * 64}';");
      expect(() => rawDb.select('SELECT count(*) FROM sqlite_master;'), throwsException);
      rawDb.close();

      // Reopening with the stored key recovers persisted data.
      final reopened = await OfflineDatabase.open(
        userUuid: 'user-1',
        environmentUuid: _envA,
        backend: backend,
      );
      expect(reopened.readDraft('c1'), 'Mensagem secreta do cliente 998877');
      expect(reopened.readConversations().single.uuid, 'c1');
      reopened.close();

      // Replacing the stored key with a different key deletes the unreadable file and starts empty.
      await backend.writeKey(db.dbName, 'f' * 64);
      final reset = await OfflineDatabase.open(
        userUuid: 'user-1',
        environmentUuid: _envA,
        backend: backend,
      );
      expect(reset.readDraft('c1'), isNull);
      expect(reset.readConversations(), isEmpty);
      reset.close();
    });

    test('enqueue outbox removes draft atomically and refuses when full', () async {
      final backend = MemoryOfflineStorageBackend(deviceId: _deviceId);
      final db = await OfflineDatabase.open(
        userUuid: 'user-1',
        environmentUuid: _envA,
        backend: backend,
      );
      addTearDown(db.close);

      await db.saveDraft('c1', 'Rascunho 1');
      await db.enqueueOutboxAndClearDraft(
        OutboxItem(
          clientMessageId: 'cm-1',
          conversationUuid: 'c1',
          kind: 'text',
          body: 'Rascunho 1',
          queuedAt: DateTime.utc(2026, 12, 6, 12, 0),
          grantUuid: 'g-1',
        ),
        outboxMax: 2,
      );
      expect(db.readDraft('c1'), isNull);
      expect(db.readOutbox(conversationUuid: 'c1'), hasLength(1));

      await db.enqueueOutboxAndClearDraft(
        OutboxItem(
          clientMessageId: 'cm-2',
          conversationUuid: 'c1',
          kind: 'note',
          body: 'Nota 2',
          queuedAt: DateTime.utc(2026, 12, 6, 12, 1),
          grantUuid: 'g-1',
        ),
        outboxMax: 2,
      );

      // 3rd item exceeds outboxMax=2: throws and preserves draft.
      await db.saveDraft('c2', 'Mantém rascunho');
      await expectLater(
        db.enqueueOutboxAndClearDraft(
          OutboxItem(
            clientMessageId: 'cm-3',
            conversationUuid: 'c2',
            kind: 'text',
            body: 'Mantém rascunho',
            queuedAt: DateTime.utc(2026, 12, 6, 12, 2),
            grantUuid: 'g-1',
          ),
          outboxMax: 2,
        ),
        throwsA(isA<OutboxFullException>()),
      );
      expect(db.readDraft('c2'), 'Mantém rascunho');
      expect(db.unsentOutboxCount(), 2);
    });

    test('eviction limits enforce maxConversations and maxMessagesPerConversation', () async {
      final backend = MemoryOfflineStorageBackend(deviceId: _deviceId);
      final db = await OfflineDatabase.open(
        userUuid: 'user-1',
        environmentUuid: _envA,
        backend: backend,
      );
      addTearDown(db.close);

      await db.saveDraft('c1', 'Rascunho sobrevivente');
      await db.upsertConversations(
        [
          {...conversationJson('c1'), 'CnvLastMessageAt': '2026-12-06T10:00:00Z'},
          {...conversationJson('c2'), 'CnvLastMessageAt': '2026-12-06T11:00:00Z'},
          {...conversationJson('c3'), 'CnvLastMessageAt': '2026-12-06T12:00:00Z'},
          {...conversationJson('c4'), 'CnvLastMessageAt': '2026-12-06T13:00:00Z'},
        ],
        syncedAt: DateTime.utc(2026, 12, 6, 13, 5),
        maxConversations: 2,
      );
      final kept = db.readConversations();
      expect(kept.map((c) => c.uuid).toList(), ['c4', 'c3']);
      // Drafts are never deleted by cache eviction.
      expect(db.readDraft('c1'), 'Rascunho sobrevivente');

      await db.upsertMessages(
        'c4',
        [
          messageJson('m1', 'Um', sentAt: '2026-12-06T10:00:00Z'),
          messageJson('m2', 'Dois', sentAt: '2026-12-06T11:00:00Z'),
          messageJson('m3', 'Três', sentAt: '2026-12-06T12:00:00Z'),
          messageJson('m4', 'Quatro', sentAt: '2026-12-06T13:00:00Z'),
          messageJson('m5', 'Cinco', sentAt: '2026-12-06T14:00:00Z'),
        ],
        maxMessages: 3,
      );
      final msgs = db.readMessages('c4');
      expect(msgs.map((m) => m.uuid).toList(), ['m3', 'm4', 'm5']);
    });
  });

  group('outbox state machine', () {
    test('offline -> online sends with clientMessageId/grant/queuedAt and dedupes 200 duplicate', () async {
      var now = DateTime.utc(2026, 12, 6, 12, 0);
      var online = true;
      void Function(bool)? onlineListener;

      final backend = inboxBackend();
      backend.json(
        'POST',
        'conversations/app/offline-grants',
        grantIssueBody(issuedAt: now, expiresAt: now.add(const Duration(hours: 72))),
      );
      final sentPayloads = <Map<String, dynamic>>[];
      backend.on('POST', 'conversations/c1/messages', (req) {
        sentPayloads.add(req.json);
        // Simulate 200 duplicate answer with the stored message carrying CnmClientMessageId.
        return FakeBackend.jsonResponse({
          'status': 'success',
          'data': {
            'message': {
              ...messageJson('m-srv-1', req.json['body'] as String, direction: 'outbound', delivery: 'sent'),
              'CnmClientMessageId': req.json['clientMessageId'],
            },
          },
        }, 200);
      });

      final apiClient = backend.api(retryDelays: const []);
      final storage = MemoryOfflineStorageBackend(deviceId: _deviceId);
      final offline = OfflineController(
        userUuid: 'user-1',
        environmentUuid: _envA,
        offlineApi: OfflineApi(apiClient),
        conversationsApi: ConversationsApi(apiClient),
        backend: storage,
        now: () => now,
        isBrowserOnline: () => online,
        listenOnline: (fn) {
          onlineListener = fn;
          return () {};
        },
        listenVisibility: (_) => () {},
        persistStorage: () async {},
        enablePeriodicFlush: false,
      );
      final inbox = InboxController(
        api: ConversationsApi(apiClient),
        me: testUser,
        offline: offline,
        realtime: false,
      );
      addTearDown(() {
        inbox.dispose();
        offline.dispose();
      });

      await inbox.init();
      await inbox.select(inbox.conversations.first);

      // Go offline and send a reply.
      online = false;
      onlineListener!(false);
      expect(inbox.isOffline, isTrue);

      final ok = await inbox.send('Oi offline!');
      expect(ok, isTrue);
      expect(inbox.selectedOutbox, hasLength(1));
      final queued = inbox.selectedOutbox.single;
      expect(queued.state, OutboxState.queued);
      expect(queued.body, 'Oi offline!');
      expect(sentPayloads, isEmpty);

      // Update backend thread to include the server message with the same clientMessageId.
      backend.json('GET', 'conversations/c1/messages', listBody([
        {
          ...messageJson('m-srv-1', 'Oi offline!', direction: 'outbound', delivery: 'sent'),
          'CnmClientMessageId': queued.clientMessageId,
        },
        messageJson('m1', 'Olá'),
      ]));

      // Come back online -> flushes and reconciles without duplicate bubble.
      online = true;
      onlineListener!(true);
      await Future<void>.delayed(const Duration(milliseconds: 50));

      expect(sentPayloads, hasLength(1));
      expect(sentPayloads.single['clientMessageId'], queued.clientMessageId);
      expect(sentPayloads.single['offlineGrantId'], 'grant-1');
      expect(sentPayloads.single['clientQueuedAt'], queued.queuedAt.toUtc().toIso8601String());
      expect(inbox.selectedOutbox, isEmpty);
      expect(inbox.messages.where((m) => m.body == 'Oi offline!'), hasLength(1));
    });

    test('CONVERSATION_WINDOW_CLOSED marks rejected and allows explicit send-as-note or dismiss', () async {
      var now = DateTime.utc(2026, 12, 6, 12, 0);
      var online = true;
      final backend = inboxBackend();
      backend.json('POST', 'conversations/app/offline-grants', grantIssueBody(issuedAt: now));

      final kindsSent = <String>[];
      final idsSent = <String>[];
      backend.on('POST', 'conversations/c1/messages', (req) {
        final kind = req.json['kind'] as String;
        kindsSent.add(kind);
        idsSent.add(req.json['clientMessageId'] as String);
        if (kind == 'text') {
          return FakeBackend.jsonResponse({
            'status': 'error',
            'code': 'CONVERSATION_WINDOW_CLOSED',
            'message': '24h window closed',
          }, 409);
        }
        return FakeBackend.jsonResponse({'status': 'success', 'data': {}}, 201);
      });

      final apiClient = backend.api(retryDelays: const []);
      final offline = OfflineController(
        userUuid: 'user-1',
        environmentUuid: _envA,
        offlineApi: OfflineApi(apiClient),
        conversationsApi: ConversationsApi(apiClient),
        backend: MemoryOfflineStorageBackend(deviceId: _deviceId),
        now: () => now,
        isBrowserOnline: () => online,
        listenOnline: (_) => () {},
        listenVisibility: (_) => () {},
        persistStorage: () async {},
        enablePeriodicFlush: false,
      );
      addTearDown(offline.dispose);
      await offline.start();

      // Go offline, enqueue a text reply, then flush online.
      online = false;
      offline.markNetworkOffline();
      final original = await offline.enqueue(
        conversationUuid: 'c1',
        note: false,
        body: 'Tentativa após 24h',
      );

      online = true;
      offline.markNetworkOnline();
      await Future<void>.delayed(const Duration(milliseconds: 50));

      final items = offline.outboxFor('c1');
      expect(items, hasLength(1));
      expect(items.single.state, OutboxState.rejected);
      expect(items.single.isWindowClosed, isTrue);
      // Never converted automatically!
      expect(kindsSent, ['text']);

      // User clicks "Enviar como nota" -> creates a new note item with a NEW clientMessageId.
      final note = await offline.sendRejectedAsNote(original.clientMessageId);
      expect(note, isNotNull);
      expect(note!.kind, 'note');
      expect(note.clientMessageId, isNot(original.clientMessageId));
      await Future<void>.delayed(const Duration(milliseconds: 50));

      expect(kindsSent, ['text', 'note']);
      expect(idsSent[1], note.clientMessageId);
      expect(offline.outboxFor('c1').single.state, OutboxState.sent);

      // Dismiss deletes an item cleanly.
      await offline.dismissOutboxItem(note.clientMessageId);
      expect(offline.outboxFor('c1'), isEmpty);
    });

    test('retryable errors use exponential backoff capped at 5 min; 401 locks without wipe', () async {
      expect(OfflineController.backoffForAttempt(1), const Duration(seconds: 5));
      expect(OfflineController.backoffForAttempt(2), const Duration(seconds: 10));
      expect(OfflineController.backoffForAttempt(3), const Duration(seconds: 20));
      expect(OfflineController.backoffForAttempt(4), const Duration(seconds: 40));
      expect(OfflineController.backoffForAttempt(5), const Duration(seconds: 80));
      expect(OfflineController.backoffForAttempt(6), const Duration(seconds: 160));
      expect(OfflineController.backoffForAttempt(7), const Duration(minutes: 5));
      expect(OfflineController.backoffForAttempt(12), const Duration(minutes: 5));

      var now = DateTime.utc(2026, 12, 6, 12, 0);
      var statusToReturn = 503;
      var callCount = 0;

      final backend = inboxBackend();
      backend.json('POST', 'conversations/app/offline-grants', grantIssueBody(issuedAt: now));
      backend.on('POST', 'conversations/c1/messages', (_) {
        callCount++;
        return FakeBackend.jsonResponse({'status': 'error'}, statusToReturn);
      });

      final apiClient = backend.api(retryDelays: const []);
      final storage = MemoryOfflineStorageBackend(deviceId: _deviceId);
      final offline = OfflineController(
        userUuid: 'user-1',
        environmentUuid: _envA,
        offlineApi: OfflineApi(apiClient),
        conversationsApi: ConversationsApi(apiClient),
        backend: storage,
        now: () => now,
        isBrowserOnline: () => true,
        listenOnline: (_) => () {},
        listenVisibility: (_) => () {},
        persistStorage: () async {},
        enablePeriodicFlush: false,
      );
      addTearDown(offline.dispose);
      await offline.start();

      // Enqueue while temporarily offline so we control flush explicitly.
      offline.markNetworkOffline();
      await offline.enqueue(conversationUuid: 'c1', note: false, body: 'Retry me');

      await offline.flushOutbox();
      expect(callCount, 1);
      var item = offline.outboxFor('c1').single;
      expect(item.state, OutboxState.failed);
      expect(item.attempts, 1);
      expect(item.nextAttemptAt, now.add(const Duration(seconds: 5)));

      // Before backoff elapses -> not retried.
      now = now.add(const Duration(seconds: 4));
      await offline.flushOutbox();
      expect(callCount, 1);

      // After backoff elapses -> retried; now server returns 401 -> locks without wiping!
      now = now.add(const Duration(seconds: 2));
      statusToReturn = 401;
      await offline.flushOutbox();
      expect(callCount, 2);
      expect(offline.isLockedForAuth, isTrue);
      item = offline.outboxFor('c1').single;
      expect(item.state, OutboxState.queued);
      expect(storage.deleted, isEmpty);
      expect(storage.hasKey(offline.dbName), isTrue);

      // Subsequent flushes do nothing while locked for auth.
      await offline.flushOutbox();
      expect(callCount, 2);
    });

    test('403/404/grant-revoked/expired/invalid/author-invalid mark items rejected', () async {
      final codes = [
        (403, null),
        (404, null),
        (409, offlineGrantExpiredCode),
        (409, offlineGrantInvalidCode),
        (409, authorInvalidCode),
      ];
      for (final (status, code) in codes) {
        final now = DateTime.utc(2026, 12, 6, 12, 0);
        final backend = inboxBackend();
        backend.json('POST', 'conversations/app/offline-grants', grantIssueBody(issuedAt: now));
        backend.on('POST', 'conversations/c1/messages', (_) {
          return FakeBackend.jsonResponse({'status': 'error', 'code': code}, status);
        });
        final apiClient = backend.api(retryDelays: const []);
        final offline = OfflineController(
          userUuid: 'user-1',
          environmentUuid: _envA,
          offlineApi: OfflineApi(apiClient),
          conversationsApi: ConversationsApi(apiClient),
          backend: MemoryOfflineStorageBackend(deviceId: _deviceId),
          now: () => now,
          isBrowserOnline: () => true,
          listenOnline: (_) => () {},
          listenVisibility: (_) => () {},
          persistStorage: () async {},
          enablePeriodicFlush: false,
        );
        await offline.start();
        offline.markNetworkOffline();
        await offline.enqueue(conversationUuid: 'c1', note: false, body: 'Test $status $code');
        await offline.flushOutbox();
        final item = offline.outboxFor('c1').single;
        expect(item.state, OutboxState.rejected, reason: 'Failed for $status $code');
        expect(item.lastCode, code ?? 'HTTP_$status');
        offline.dispose();
      }
    });
  });

  group('grant lifecycle, drafts resync and sign-out', () {
    test('grant renewal triggers only when less than half validity remains', () async {
      var now = DateTime.utc(2026, 12, 6, 0, 0);
      var issueCalls = 0;
      final backend = inboxBackend();
      backend.on('POST', 'conversations/app/offline-grants', (_) {
        issueCalls++;
        return FakeBackend.jsonResponse(
          grantIssueBody(
            grantUuid: 'grant-1',
            issuedAt: now,
            expiresAt: now.add(const Duration(hours: 72)),
          ),
        );
      });
      final apiClient = backend.api(retryDelays: const []);
      final offline = OfflineController(
        userUuid: 'user-1',
        environmentUuid: _envA,
        offlineApi: OfflineApi(apiClient),
        conversationsApi: ConversationsApi(apiClient),
        backend: MemoryOfflineStorageBackend(deviceId: _deviceId),
        now: () => now,
        isBrowserOnline: () => true,
        listenOnline: (_) => () {},
        listenVisibility: (_) => () {},
        persistStorage: () async {},
        enablePeriodicFlush: false,
      );
      addTearDown(offline.dispose);

      await offline.start();
      expect(issueCalls, 1);

      // 20 h elapsed (52 h left >= 36 h half) -> no renewal.
      now = now.add(const Duration(hours: 20));
      await offline.syncGrant();
      expect(issueCalls, 1);

      // 40 h elapsed (32 h left < 36 h half) -> renews keeping UUID.
      now = now.add(const Duration(hours: 20));
      await offline.syncGrant();
      expect(issueCalls, 2);
      expect(offline.grant!.uuid, 'grant-1');
    });

    test('revocation via previous.state=revoked wipes cache & drafts and marks queued rejected', () async {
      var now = DateTime.utc(2026, 12, 6, 10, 0);
      var call = 0;
      final backend = inboxBackend();
      backend.on('POST', 'conversations/app/offline-grants', (_) {
        call++;
        if (call == 1) {
          return FakeBackend.jsonResponse(
            grantIssueBody(grantUuid: 'grant-old', issuedAt: now),
          );
        }
        return FakeBackend.jsonResponse(
          grantIssueBody(
            grantUuid: 'grant-new',
            issuedAt: now,
            previous: {
              'uuid': 'grant-old',
              'state': 'revoked',
              'revokedAt': now.toIso8601String(),
            },
          ),
        );
      });

      final apiClient = backend.api(retryDelays: const []);
      final offline = OfflineController(
        userUuid: 'user-1',
        environmentUuid: _envA,
        offlineApi: OfflineApi(apiClient),
        conversationsApi: ConversationsApi(apiClient),
        backend: MemoryOfflineStorageBackend(deviceId: _deviceId),
        now: () => now,
        isBrowserOnline: () => true,
        listenOnline: (_) => () {},
        listenVisibility: (_) => () {},
        persistStorage: () async {},
        enablePeriodicFlush: false,
      );
      addTearDown(offline.dispose);
      await offline.start();

      // Populate cache, draft and queued outbox item under grant-old.
      await offline.cacheConversations([ConversationItem.fromJson(conversationJson('c1'))!]);
      await offline.saveDraft('c1', 'Meu rascunho');
      offline.markNetworkOffline();
      await offline.enqueue(conversationUuid: 'c1', note: false, body: 'Na fila');

      // Reconnect & force grant sync -> learns previous grant-old was revoked!
      now = now.add(const Duration(hours: 40));
      await offline.syncGrant(force: true);

      expect(offline.grant!.uuid, 'grant-new');
      expect(offline.grantRevokedNotice, isTrue);
      expect(offline.readDraft('c1'), isNull);
      expect(offline.database!.readConversations(), isEmpty);
      final outbox = offline.outboxFor('c1');
      expect(outbox, hasLength(1));
      expect(outbox.single.state, OutboxState.rejected);
      expect(outbox.single.lastCode, offlineGrantRevokedCode);
    });

    test('CONVERSATION_OFFLINE_DISABLED wipes everything and flags disabled', () async {
      final now = DateTime.utc(2026, 12, 6, 10, 0);
      var disabled = false;
      final backend = inboxBackend();
      backend.on('POST', 'conversations/app/offline-grants', (_) {
        if (disabled) {
          return FakeBackend.jsonResponse(
            {'status': 'error', 'code': offlineDisabledCode},
            409,
          );
        }
        return FakeBackend.jsonResponse(grantIssueBody(issuedAt: now));
      });
      final apiClient = backend.api(retryDelays: const []);
      final offline = OfflineController(
        userUuid: 'user-1',
        environmentUuid: _envA,
        offlineApi: OfflineApi(apiClient),
        conversationsApi: ConversationsApi(apiClient),
        backend: MemoryOfflineStorageBackend(deviceId: _deviceId),
        now: () => now,
        isBrowserOnline: () => true,
        listenOnline: (_) => () {},
        listenVisibility: (_) => () {},
        persistStorage: () async {},
        enablePeriodicFlush: false,
      );
      addTearDown(offline.dispose);
      await offline.start();

      await offline.cacheConversations([ConversationItem.fromJson(conversationJson('c1'))!]);
      await offline.saveDraft('c1', 'Rascunho');
      offline.markNetworkOffline();
      await offline.enqueue(conversationUuid: 'c1', note: false, body: 'Fila');

      disabled = true;
      await offline.syncGrant(force: true);

      expect(offline.offlineDisabledByAdmin, isTrue);
      expect(offline.grant, isNull);
      expect(offline.database!.readConversations(), isEmpty);
      expect(offline.readDraft('c1'), isNull);
      expect(offline.allOutbox, isEmpty);
    });

    test('expired grant while offline hides cache and refuses new items, keeps already queued', () async {
      var now = DateTime.utc(2026, 12, 6, 10, 0);
      final backend = inboxBackend();
      backend.json(
        'POST',
        'conversations/app/offline-grants',
        grantIssueBody(issuedAt: now, expiresAt: now.add(const Duration(hours: 2))),
      );
      backend.json('POST', 'conversations/c1/messages', {'status': 'success', 'data': {}}, status: 201);

      final apiClient = backend.api(retryDelays: const []);
      final offline = OfflineController(
        userUuid: 'user-1',
        environmentUuid: _envA,
        offlineApi: OfflineApi(apiClient),
        conversationsApi: ConversationsApi(apiClient),
        backend: MemoryOfflineStorageBackend(deviceId: _deviceId),
        now: () => now,
        isBrowserOnline: () => true,
        listenOnline: (_) => () {},
        listenVisibility: (_) => () {},
        persistStorage: () async {},
        enablePeriodicFlush: false,
      );
      addTearDown(offline.dispose);
      await offline.start();

      await offline.cacheConversations([
        ConversationItem.fromJson(conversationJson('c1', assignedTo: 'user-1'))!,
      ]);
      offline.markNetworkOffline();
      await offline.enqueue(conversationUuid: 'c1', note: false, body: 'Antes de expirar');

      // Advance clock past expiresAt while still offline.
      now = now.add(const Duration(hours: 3));
      expect(offline.isGrantExpired, isTrue);
      expect(offline.canUseOfflineCache, isFalse);
      expect(
        offline.readCachedConversations(tab: InboxTab.mine, meUuid: 'user-1'),
        isEmpty,
      );
      await expectLater(
        offline.enqueue(conversationUuid: 'c1', note: false, body: 'Depois de expirar'),
        throwsStateError,
      );
      // Already queued item stays and is flushed when online (server decides!).
      expect(offline.allOutbox, hasLength(1));
      await offline.flushOutbox();
      expect(backend.where('POST', 'conversations/c1/messages'), hasLength(1));
    });

    test('full resync never deletes drafts of authorized conversations', () async {
      final now = DateTime.utc(2026, 12, 6, 10, 0);
      final backend = inboxBackend();
      backend.json('POST', 'conversations/app/offline-grants', grantIssueBody(issuedAt: now));
      final apiClient = backend.api(retryDelays: const []);
      final offline = OfflineController(
        userUuid: 'user-1',
        environmentUuid: _envA,
        offlineApi: OfflineApi(apiClient),
        conversationsApi: ConversationsApi(apiClient),
        backend: MemoryOfflineStorageBackend(deviceId: _deviceId),
        now: () => now,
        isBrowserOnline: () => true,
        listenOnline: (_) => () {},
        listenVisibility: (_) => () {},
        persistStorage: () async {},
        enablePeriodicFlush: false,
      );
      final inbox = InboxController(
        api: ConversationsApi(apiClient),
        me: testUser,
        offline: offline,
        realtime: false,
      );
      addTearDown(() {
        inbox.dispose();
        offline.dispose();
      });
      await inbox.init();
      await inbox.saveDraft('c1', 'Rascunho importante c1');
      await inbox.saveDraft('c2', 'Rascunho importante c2');

      await inbox.resync();
      expect(inbox.readDraft('c1'), 'Rascunho importante c1');
      expect(inbox.readDraft('c2'), 'Rascunho importante c2');
    });

    test('sign-out revokes grant best-effort, wipes DB and deletes wrapped key', () async {
      final now = DateTime.utc(2026, 12, 6, 10, 0);
      final backend = inboxBackend();
      backend.json('POST', 'conversations/app/offline-grants', grantIssueBody(issuedAt: now));
      backend.json('POST', 'conversations/app/offline-grants/grant-1/revoke', {'status': 'success'});

      final apiClient = backend.api(retryDelays: const []);
      final storage = MemoryOfflineStorageBackend(deviceId: _deviceId);
      final offline = OfflineController(
        userUuid: 'user-1',
        environmentUuid: _envA,
        offlineApi: OfflineApi(apiClient),
        conversationsApi: ConversationsApi(apiClient),
        backend: storage,
        now: () => now,
        isBrowserOnline: () => true,
        listenOnline: (_) => () {},
        listenVisibility: (_) => () {},
        persistStorage: () async {},
        enablePeriodicFlush: false,
      );
      addTearDown(offline.dispose);
      await offline.start();
      expect(storage.hasKey(offline.dbName), isTrue);

      await offline.prepareForSignOut();
      expect(backend.where('POST', 'conversations/app/offline-grants/grant-1/revoke'), hasLength(1));
      expect(storage.deleted, contains(offline.dbName));
      expect(storage.hasKey(offline.dbName), isFalse);
    });
  });
}
