import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mnscloud_conversations_app/src/conversations/conversations_api.dart';
import 'package:mnscloud_conversations_app/src/core/api_client.dart';
import 'package:mnscloud_conversations_app/src/conversations/inbox_controller.dart';
import 'package:mnscloud_conversations_app/src/conversations/models.dart';
import 'package:mnscloud_conversations_app/src/offline/offline_api.dart';
import 'package:mnscloud_conversations_app/src/offline/offline_controller.dart';
import 'package:mnscloud_conversations_app/src/offline/offline_database_name.dart';
import 'package:mnscloud_conversations_app/src/offline/offline_exceptions.dart';
import 'package:mnscloud_conversations_app/src/offline/offline_models.dart';
import 'package:mnscloud_conversations_app/src/offline/offline_storage.dart';
import 'package:mnscloud_conversations_app/src/offline/offline_storage_io.dart';
import 'package:mnscloud_conversations_app/src/offline/owner_channel.dart';
import 'package:sqlite3/common.dart';

import 'support/fake_backend.dart';
import 'support/test_app.dart';

const _envA = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa';
const _deviceId = '0123456789abcdef0123456789abcdef';
final _t0 = DateTime.utc(2026, 12, 6, 12);

Map<String, Object?> _grantBody({
  String uuid = 'grant-1',
  Map<String, Object?>? previous,
  int outboxMax = 50,
  DateTime? issuedAt,
  DateTime? expiresAt,
}) {
  final issued = issuedAt ?? _t0;
  return {
    'status': 'success',
    'data': {
      'grant': {
        'uuid': uuid,
        'deviceId': _deviceId,
        'deviceLabel': 'Chrome (Linux)',
        'issuedAt': issued.toIso8601String(),
        'expiresAt': (expiresAt ?? issued.add(const Duration(hours: 72)))
            .toIso8601String(),
      },
      'policy': {
        'enabled': true,
        'maxConversations': 50,
        'maxMessagesPerConversation': 100,
        'grantHours': 72,
        'outboxMax': outboxMax,
        'revision': '1',
      },
      'previous': previous,
    },
  };
}

class _Harness {
  _Harness(
    this.backend, {
    OfflineStorageBackend? storage,
    Future<void Function()?> Function(String)? acquireDbLock,
    bool Function()? environmentIsCurrent,
    bool Function()? networkBlocked,
    bool enablePeriodicFlush = false,
    Duration flushInterval = const Duration(seconds: 30),
    OwnerChannel? Function(String)? openChannel,
    void Function() Function(void Function(bool))? onVisibility,
    Duration ownerReplyTimeout = const Duration(seconds: 2),
    Duration ownerAckTimeout = const Duration(seconds: 3),
  }) {
    api = backend.api(retryDelays: const []);
    offline = OfflineController(
      userUuid: 'user-1',
      environmentUuid: _envA,
      offlineApi: OfflineApi(api),
      conversationsApi: ConversationsApi(api),
      backend: storage ?? MemoryOfflineStorageBackend(deviceId: _deviceId),
      now: () => _t0,
      isBrowserOnline: () => online,
      listenOnline: (fn) {
        onlineListener = fn;
        return () {};
      },
      listenVisibility: onVisibility ?? (_) => () {},
      persistStorage: () async {},
      openChannel: openChannel,
      ownerReplyTimeout: ownerReplyTimeout,
      ownerAckTimeout: ownerAckTimeout,
      acquireDbLock: acquireDbLock ?? (_) async => () {},
      environmentIsCurrent: environmentIsCurrent,
      networkBlocked: networkBlocked,
      enablePeriodicFlush: enablePeriodicFlush,
      flushInterval: flushInterval,
    );
  }

  final FakeBackend backend;
  late final ApiClient api;
  late final OfflineController offline;
  bool online = true;
  void Function(bool)? onlineListener;

  Future<void> goOffline() async {
    online = false;
    onlineListener?.call(false);
  }

  Future<void> goOnline() async {
    online = true;
    onlineListener?.call(true);
    await Future<void>.delayed(const Duration(milliseconds: 60));
  }
}

/// Delegates to [MemoryOfflineStorageBackend] and records the order of storage calls.
class _SpyBackend implements OfflineStorageBackend {
  _SpyBackend(this.events, {this.unreadable = false});

  final List<String> events;
  final bool unreadable;
  Future<void>? openGate;
  bool failOpen = false;
  final inner = MemoryOfflineStorageBackend(deviceId: _deviceId);

  @override
  bool get supportsEncryption => false;
  @override
  Future<CommonDatabase> open(String dbName) async {
    events.add('open');
    if (openGate != null) await openGate;
    if (failOpen) throw StateError('storage broke');
    return inner.open(dbName);
  }

  @override
  Future<void> flush(String dbName) => inner.flush(dbName);
  @override
  Future<void> delete(String dbName) {
    events.add('delete');
    return inner.delete(dbName);
  }

  @override
  Future<String?> readKey(String dbName) async {
    events.add('readKey');
    if (unreadable) throw const OfflineKeyUnreadableException('test');
    return inner.readKey(dbName);
  }

  @override
  Future<void> writeKey(String dbName, String keyHex) {
    events.add('writeKey');
    return inner.writeKey(dbName, keyHex);
  }

  @override
  Future<void> deleteKey(String dbName) {
    events.add('deleteKey');
    return inner.deleteKey(dbName);
  }

  @override
  Future<String> getOrCreateDeviceId() => inner.getOrCreateDeviceId();
  @override
  Future<String?> readSessionHint() => inner.readSessionHint();
  @override
  Future<void> writeSessionHint(String json) => inner.writeSessionHint(json);
  @override
  Future<void> deleteSessionHint() => inner.deleteSessionHint();
}

FakeBackend _backend({Map<String, Object?>? grant, void Function(FakeBackend)? extra}) {
  final backend = inboxBackend();
  backend.json('POST', 'conversations/app/offline-grants', grant ?? _grantBody());
  extra?.call(backend);
  return backend;
}

void main() {
  group('M2 renewal span', () {
    test('renews on half of the policy hours, not on expiresAt - issuedAt', () {
      // Renewed grants keep their original issuedAt: the old span grew without bound.
      final grant = OfflineGrant(
        uuid: 'g',
        deviceId: _deviceId,
        issuedAt: _t0.subtract(const Duration(hours: 1000)),
        expiresAt: _t0.add(const Duration(hours: 40)),
      );
      expect(grant.shouldRenewAt(_t0, policyGrantHours: 72), isFalse);
      final later = _t0.add(const Duration(hours: 5)); // 35 h remain < 36 h
      expect(grant.shouldRenewAt(later, policyGrantHours: 72), isTrue);
    });
  });

  group('B1 exclusive database ownership', () {
    test('lock is taken before the key is read; released on dispose', () async {
      final events = <String>[];
      var released = false;
      final h = _Harness(
        _backend(),
        storage: _SpyBackend(events),
        acquireDbLock: (name) async {
          events.add('lock:$name');
          return () => released = true;
        },
      );
      await h.offline.start();
      expect(events.first, 'lock:${offlineDatabaseName('user-1', _envA)}');
      expect(events.indexOf('readKey'), greaterThan(0));
      expect(h.offline.ready, isTrue);
      expect(h.offline.onlineOnlyNotice, isFalse);
      h.offline.dispose();
      expect(released, isTrue);
    });

    test('a tab that does not get the lock is online-only and touches nothing', () async {
      final events = <String>[];
      final backend = _backend();
      final h = _Harness(
        backend,
        storage: _SpyBackend(events),
        acquireDbLock: (_) async => null,
      );
      addTearDown(h.offline.dispose);
      await h.offline.start();
      expect(h.offline.ready, isFalse);
      expect(h.offline.onlineOnlyNotice, isTrue);
      expect(h.offline.canQueueOffline, isFalse);
      expect(h.offline.canUseOfflineCache, isFalse);
      expect(events, isEmpty); // no key read/created, no database opened
      await h.offline.saveDraft('c1', 'x');
      expect(h.offline.readDraft('c1'), isNull);
      await expectLater(
        h.offline.enqueue(conversationUuid: 'c1', note: false, body: 'x'),
        throwsStateError,
      );
      expect(
        backend.requests.where((r) => r.route.contains('offline-grants')),
        isEmpty,
      );
    });
  });

  group('m6 unreadable key', () {
    test('never creates a new key nor deletes the database', () async {
      final events = <String>[];
      var released = false;
      final h = _Harness(
        _backend(),
        storage: _SpyBackend(events, unreadable: true),
        acquireDbLock: (_) async => () => released = true,
      );
      addTearDown(h.offline.dispose);
      await h.offline.start();
      expect(h.offline.ready, isFalse);
      expect(h.offline.onlineOnlyNotice, isTrue);
      expect(events, ['readKey']);
      expect(released, isTrue);
    });
  });

  group('M3 / M1 grant sync', () {
    test('start forces one grant call even with a valid stored grant', () async {
      final dir = Directory.systemTemp.createTempSync('mnscloud_c6_review_');
      addTearDown(() => dir.deleteSync(recursive: true));
      final storage = FileOfflineStorageBackend(dir, deviceId: _deviceId);
      final backend = _backend();
      var posts = 0;
      backend.on('POST', 'conversations/app/offline-grants', (_) {
        posts++;
        return FakeBackend.jsonResponse(_grantBody());
      });
      final first = _Harness(backend, storage: storage);
      await first.offline.start();
      expect(posts, 1);
      first.offline.dispose();
      final second = _Harness(backend, storage: storage);
      addTearDown(second.offline.dispose);
      await second.offline.start();
      expect(second.offline.grant?.uuid, 'grant-1'); // the stored grant was valid
      expect(posts, 2); // ... and was still re-validated at start
    });

    test('the tick probes while only the network-failure flag is set', () async {
      var posts = 0;
      final backend = _backend();
      backend.on('POST', 'conversations/app/offline-grants', (_) {
        posts++;
        return FakeBackend.jsonResponse(_grantBody());
      });
      final h = _Harness(
        backend,
        enablePeriodicFlush: true,
        flushInterval: const Duration(milliseconds: 40),
      );
      addTearDown(h.offline.dispose);
      var reconnected = 0;
      h.offline.onReconnected = () async => reconnected++;
      await h.offline.start();
      final base = posts;
      h.offline.markNetworkOffline();
      expect(h.offline.isOffline, isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 150));
      expect(h.offline.isOffline, isFalse);
      expect(posts, greaterThan(base));
      expect(reconnected, 1);
    });

    test('visibility visible also probes', () async {
      final h = _Harness(_backend());
      addTearDown(h.offline.dispose);
      await h.offline.start();
      h.offline.markNetworkOffline();
      await h.offline.handleVisibilityVisible();
      expect(h.offline.isOffline, isFalse);
    });
  });

  group('M4 revocation detection', () {
    Future<_Harness> started(FakeBackend backend) async {
      final h = _Harness(backend);
      addTearDown(h.offline.dispose);
      await h.offline.start();
      await h.offline.cacheConversations([
        ConversationItem.fromJson(conversationJson('c1'))!,
      ]);
      return h;
    }

    test('wipes only when previous is this device\'s revoked grant', () async {
      var body = _grantBody();
      final backend = _backend();
      backend.on('POST', 'conversations/app/offline-grants', (_) => FakeBackend.jsonResponse(body));
      final h = await started(backend);
      body = _grantBody(
        uuid: 'grant-2',
        previous: {'uuid': 'someone-else', 'state': 'revoked'},
      );
      await h.offline.syncGrant(force: true);
      expect(h.offline.database!.readConversations(), hasLength(1));
      expect(h.offline.grantRevokedNotice, isFalse);

      body = _grantBody(
        uuid: 'grant-3',
        previous: {'uuid': 'grant-2', 'state': 'revoked'},
      );
      await h.offline.syncGrant(force: true);
      expect(h.offline.database!.readConversations(), isEmpty);
      expect(h.offline.grantRevokedNotice, isTrue);
    });

    test('after a self-revoke the next issue does not wipe again', () async {
      var body = _grantBody();
      final backend = _backend();
      backend.on('POST', 'conversations/app/offline-grants', (_) => FakeBackend.jsonResponse(body));
      final h = await started(backend);
      await h.offline.handleLocalGrantRevoked();
      expect(h.offline.grant, isNull);
      await h.offline.cacheConversations([
        ConversationItem.fromJson(conversationJson('c1'))!,
      ]);
      h.offline.dismissGrantRevokedNotice();
      body = _grantBody(
        uuid: 'grant-2',
        previous: {'uuid': 'grant-1', 'state': 'revoked'},
      );
      await h.offline.syncGrant(force: true);
      expect(h.offline.database!.readConversations(), hasLength(1));
      expect(h.offline.grantRevokedNotice, isFalse);
    });
  });

  group('outbox flush', () {
    test('m1: after a revoked-grant answer the rest of that grant is never sent', () async {
      var sends = 0;
      final backend = _backend(extra: (b) {
        b.on('POST', 'conversations/c1/messages', (_) {
          sends++;
          return FakeBackend.jsonResponse({
            'status': 'error',
            'code': 'CONVERSATION_OFFLINE_GRANT_REVOKED',
          }, 403);
        });
      });
      final h = _Harness(backend);
      addTearDown(h.offline.dispose);
      await h.offline.start();
      await h.goOffline();
      await h.offline.enqueue(conversationUuid: 'c1', note: false, body: 'um');
      await h.offline.enqueue(conversationUuid: 'c1', note: false, body: 'dois');
      await h.goOnline();
      expect(sends, 1);
      final items = h.offline.outboxFor('c1');
      expect(items.map((i) => i.state), everyElement(OutboxState.rejected));
    });

    test('m2: an unlisted 409 is a definitive rejection, 502 is retried', () async {
      var status = 409;
      final backend = _backend(extra: (b) {
        b.on('POST', 'conversations/c1/messages', (_) {
          return FakeBackend.jsonResponse({
            'status': 'error',
            'code': 'SOMETHING_NEW',
          }, status);
        });
      });
      final h = _Harness(backend);
      addTearDown(h.offline.dispose);
      await h.offline.start();
      await h.goOffline();
      final a = await h.offline.enqueue(conversationUuid: 'c1', note: false, body: 'a');
      await h.goOnline();
      final rejected = h.offline.outboxFor('c1').single;
      expect(rejected.clientMessageId, a.clientMessageId);
      expect(rejected.state, OutboxState.rejected);
      expect(rejected.lastCode, 'SOMETHING_NEW');

      status = 502;
      await h.offline.dismissOutboxItem(a.clientMessageId);
      await h.goOffline();
      await h.offline.enqueue(conversationUuid: 'c1', note: false, body: 'b');
      await h.goOnline();
      expect(h.offline.outboxFor('c1').single.state, OutboxState.failed);
    });

    test('m3: send-as-note uses the current grant, or goes online without one', () async {
      var grantCalls = 0;
      var failText = true;
      final sent = <Map<String, dynamic>>[];
      final backend = _backend(extra: (b) {
        b.on('POST', 'conversations/app/offline-grants', (_) {
          grantCalls++;
          return FakeBackend.jsonResponse(
            _grantBody(uuid: grantCalls == 1 ? 'grant-old' : 'grant-new'),
          );
        });
        b.on('POST', 'conversations/c1/messages', (req) {
          sent.add(Map<String, dynamic>.from(req.json));
          if (req.json['kind'] == 'text' && failText) {
            return FakeBackend.jsonResponse({
              'status': 'error',
              'code': 'CONVERSATION_WINDOW_CLOSED',
            }, 409);
          }
          return FakeBackend.jsonResponse({'status': 'success', 'data': {}}, 201);
        });
      });
      final h = _Harness(backend);
      addTearDown(h.offline.dispose);
      await h.offline.start();
      expect(h.offline.grant!.uuid, 'grant-old');
      await h.goOffline();
      final original = await h.offline.enqueue(conversationUuid: 'c1', note: false, body: 'oi');
      h.online = true;
      h.offline.markNetworkOnline();
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(h.offline.outboxFor('c1').single.state, OutboxState.rejected);
      // A newer grant replaced the old one meanwhile.
      await h.offline.syncGrant(force: true);
      expect(h.offline.grant!.uuid, 'grant-new');
      final note = await h.offline.sendRejectedAsNote(original.clientMessageId);
      expect(note!.grantUuid, 'grant-new');
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(sent.last['offlineGrantId'], 'grant-new');

      // Without a valid grant while online the note is sent online (no grant id).
      sent.clear();
      failText = true;
      await h.offline.dismissOutboxItem(note.clientMessageId);
      await h.goOffline();
      final second = await h.offline.enqueue(conversationUuid: 'c1', note: false, body: 'de novo');
      h.online = true;
      h.offline.markNetworkOnline();
      await Future<void>.delayed(const Duration(milliseconds: 60));
      await h.offline.handleLocalGrantRevoked();
      expect(h.offline.canQueueOffline, isFalse);
      sent.clear();
      await h.offline.sendRejectedAsNote(second.clientMessageId);
      expect(sent.single['kind'], 'note');
      expect(sent.single.containsKey('offlineGrantId'), isFalse);
      expect(h.offline.outboxFor('c1'), isEmpty);

      // Offline without a grant: nothing is queued and the rejected item stays.
      final third = OutboxItem(
        clientMessageId: 'cm-3',
        conversationUuid: 'c1',
        kind: 'text',
        body: 'x',
        queuedAt: _t0,
        grantUuid: 'grant-old',
        state: OutboxState.rejected,
      );
      await h.offline.database!.enqueueOutboxAndClearDraft(third, outboxMax: 50);
      await h.offline.database!.updateOutboxState('cm-3', state: OutboxState.rejected);
      await h.goOffline();
      sent.clear();
      expect(await h.offline.sendRejectedAsNote('cm-3'), isNull);
      expect(sent, isEmpty);
      expect(h.offline.outboxFor('c1'), hasLength(1));
    });

    test('m7: a controller of another environment (or halted) sends nothing', () async {
      var sends = 0;
      var posts = 0;
      var current = true;
      final backend = _backend(extra: (b) {
        b.on('POST', 'conversations/c1/messages', (_) {
          sends++;
          return FakeBackend.jsonResponse({'status': 'success', 'data': {}}, 201);
        });
        b.on('POST', 'conversations/app/offline-grants', (_) {
          posts++;
          return FakeBackend.jsonResponse(_grantBody());
        });
      });
      final h = _Harness(backend, environmentIsCurrent: () => current);
      addTearDown(h.offline.dispose);
      await h.offline.start();
      await h.goOffline();
      await h.offline.enqueue(conversationUuid: 'c1', note: false, body: 'a');
      current = false; // the api client moved to another environment
      final before = posts;
      await h.goOnline();
      expect(sends, 0);
      expect(posts, before);
      expect(h.offline.outboxFor('c1').single.state, OutboxState.queued);

      current = true;
      h.offline.halt();
      await h.offline.flushOutbox();
      expect(sends, 0);
    });
  });

  group('H1/H2 not-ready tabs and disabled mode', () {
    test('H1: a tab that is not ready never reports offline', () async {
      final h = _Harness(_backend(), acquireDbLock: (_) async => null);
      addTearDown(h.offline.dispose);
      await h.offline.start();
      h.online = false;
      h.offline.markNetworkOffline();
      expect(h.offline.isOffline, isFalse);
      h.offline.markNetworkOnline();
      expect(h.offline.isOffline, isFalse);
    });

    test('H2: after a disabled answer nothing is issued until a manual action', () async {
      final backend = _backend(grant: {
        'status': 'error',
        'code': 'CONVERSATION_OFFLINE_DISABLED',
      });
      backend.on('POST', 'conversations/app/offline-grants', (_) {
        return FakeBackend.jsonResponse({
          'status': 'error',
          'code': 'CONVERSATION_OFFLINE_DISABLED',
        }, 403);
      });
      int posts() => backend.requests.where((r) => r.route.contains('offline-grants')).length;
      final h = _Harness(backend);
      addTearDown(h.offline.dispose);
      await h.offline.start();
      expect(posts(), 1);
      expect(h.offline.offlineDisabledByAdmin, isTrue);
      await h.offline.syncGrant();
      await h.offline.syncGrant(force: true);
      await h.offline.handleVisibilityVisible();
      expect(posts(), 1);
      await h.offline.syncGrant(force: true, manual: true);
      expect(posts(), 2);
    });

    test('H2: a non-network error clears the network-failure flag', () async {
      final backend = _backend();
      final h = _Harness(backend);
      addTearDown(h.offline.dispose);
      await h.offline.start();
      h.offline.markNetworkOffline();
      backend.on('POST', 'conversations/app/offline-grants', (_) {
        return FakeBackend.jsonResponse({'status': 'error'}, 500);
      });
      await h.offline.handleVisibilityVisible();
      expect(h.offline.isOffline, isFalse);
    });
  });

  group('M-a / M-c / minors', () {
    test('M-a: an environment switch during the state write puts the item back', () async {
      var sends = 0;
      var current = true;
      final backend = _backend(extra: (b) {
        b.on('POST', 'conversations/c1/messages', (_) {
          sends++;
          return FakeBackend.jsonResponse({'status': 'success', 'data': {}}, 201);
        });
      });
      final h = _Harness(backend, environmentIsCurrent: () => current);
      addTearDown(h.offline.dispose);
      await h.offline.start();
      await h.goOffline();
      await h.offline.enqueue(conversationUuid: 'c1', note: false, body: 'a');
      h.offline.addListener(() {
        // Fires when the item turns `sending`: the environment moves right then.
        if (h.offline.outboxFor('c1').any((i) => i.state == OutboxState.sending)) {
          current = false;
        }
      });
      await h.goOnline();
      expect(sends, 0);
      expect(h.offline.outboxFor('c1').single.state, OutboxState.queued);
    });

    test('M-c / minor-1: a failing backend.open keeps data, releases the lock, shows the notice', () async {
      final events = <String>[];
      var released = false;
      final spy = _SpyBackend(events)..failOpen = true;
      final h = _Harness(
        _backend(),
        storage: spy,
        acquireDbLock: (_) async => () => released = true,
      );
      addTearDown(h.offline.dispose);
      await h.offline.start();
      expect(h.offline.ready, isFalse);
      expect(h.offline.onlineOnlyNotice, isTrue);
      expect(released, isTrue);
      expect(events, isNot(contains('delete')));
      expect(events, isNot(contains('deleteKey')));
    });

    test('minor-2: dispose during open waits for the open before releasing the lock', () async {
      final events = <String>[];
      var released = false;
      final gate = Completer<void>();
      final spy = _SpyBackend(events)..openGate = gate.future;
      final h = _Harness(
        _backend(),
        storage: spy,
        acquireDbLock: (_) async => () => released = true,
      );
      final started = h.offline.start();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      h.offline.dispose();
      expect(released, isFalse);
      gate.complete();
      await started;
      expect(released, isTrue);
    });

    test('minor-3: a tab without the lock becomes the owner when it is released', () async {
      var grantLock = false;
      void Function(bool)? visible;
      final backend = _backend();
      final h = _Harness(
        backend,
        acquireDbLock: (_) async => grantLock ? () {} : null,
        onVisibility: (fn) {
          visible = fn;
          return () {};
        },
      );
      addTearDown(h.offline.dispose);
      await h.offline.start();
      expect(h.offline.onlineOnlyNotice, isTrue);
      visible!(true); // still held elsewhere
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(h.offline.ready, isFalse);
      grantLock = true;
      visible!(true);
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(h.offline.ready, isTrue);
      expect(h.offline.onlineOnlyNotice, isFalse);
    });

    test('minor-5: a successful probe makes backed-off items due again', () async {
      var status = 502;
      final backend = _backend(extra: (b) {
        b.on('POST', 'conversations/c1/messages', (_) {
          return FakeBackend.jsonResponse({'status': 'success', 'data': {}}, status == 201 ? 201 : status);
        });
      });
      final h = _Harness(backend);
      addTearDown(h.offline.dispose);
      await h.offline.start();
      await h.goOffline();
      await h.offline.enqueue(conversationUuid: 'c1', note: false, body: 'a');
      await h.goOnline();
      expect(h.offline.outboxFor('c1').single.state, OutboxState.failed);
      status = 201;
      h.offline.markNetworkOffline();
      await h.offline.handleVisibilityVisible();
      expect(h.offline.outboxFor('c1').single.state, OutboxState.sent);
    });
  });

  group('M-d cross-tab sign-out protocol', () {
    test('a non-owner tab asks the owner, then the owner revokes, wipes and acks', () async {
      final bus = _Bus();
      var ownerReleased = false;
      final backend = _backend(extra: (b) {
        b.json('POST', 'conversations/app/offline-grants/grant-1/revoke', {'status': 'success'});
      });
      final storage = MemoryOfflineStorageBackend(deviceId: _deviceId);
      final owner = _Harness(
        backend,
        storage: storage,
        acquireDbLock: (_) async => () => ownerReleased = true,
        openChannel: bus.open,
      );
      final other = _Harness(
        backend,
        acquireDbLock: (_) async => null,
        openChannel: bus.open,
        ownerReplyTimeout: const Duration(milliseconds: 80),
        ownerAckTimeout: const Duration(milliseconds: 500),
      );
      addTearDown(owner.offline.dispose);
      addTearDown(other.offline.dispose);
      await owner.offline.start();
      await other.offline.start();
      await owner.goOffline();
      await owner.offline.enqueue(conversationUuid: 'c1', note: false, body: 'na fila');
      expect(owner.offline.unsentOutboxCount, 1);

      expect(await other.offline.unsentCountForSignOut(), 1);
      await other.offline.prepareForSignOut();
      expect(owner.offline.ready, isFalse);
      expect(storage.deleted, isNotEmpty);
      expect(ownerReleased, isTrue);
      expect(
        backend.requests.where((r) => r.route.endsWith('offline-grants/grant-1/revoke')),
        hasLength(1),
      );
    });

    test('without an owner answer the count is 0 and sign-out proceeds', () async {
      final bus = _Bus();
      final other = _Harness(
        _backend(),
        acquireDbLock: (_) async => null,
        openChannel: bus.open,
        ownerReplyTimeout: const Duration(milliseconds: 50),
        ownerAckTimeout: const Duration(milliseconds: 50),
      );
      addTearDown(other.offline.dispose);
      await other.offline.start();
      expect(await other.offline.unsentCountForSignOut(), 0);
      await other.offline.prepareForSignOut(); // returns after the ack timeout
    });
  });

  group('unconfirmed offline boot', () {
    test('nothing reaches the server until the session is confirmed', () async {
      var blocked = false;
      final backend = _backend();
      final h = _Harness(backend, networkBlocked: () => blocked);
      addTearDown(h.offline.dispose);
      await h.offline.start(); // a stored grant exists from the earlier online session
      backend.requests.clear();
      blocked = true;
      expect(h.offline.isOffline, isTrue);
      await h.offline.enqueue(conversationUuid: 'c1', note: false, body: 'na fila');
      h.onlineListener!(true);
      await h.offline.handleVisibilityVisible();
      await h.offline.syncGrant(force: true);
      await h.offline.flushOutbox();
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(backend.requests, isEmpty);
      expect(h.offline.outboxFor('c1').single.state, OutboxState.queued);

      blocked = false;
      backend.json('POST', 'conversations/c1/messages', {'status': 'success', 'data': {}}, status: 201);
      await h.offline.resumeAfterSessionConfirmed();
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(backend.requests.any((r) => r.route == 'conversations/app/offline-grants'), isTrue);
      expect(backend.requests.any((r) => r.route == 'conversations/c1/messages'), isTrue);
    });
  });

  group('shell network gate independent of the offline controller', () {
    test('a blocked inbox never calls the server even when the controller is not ready', () async {
      var blocked = true;
      final backend = _backend();
      final h = _Harness(backend, acquireDbLock: (_) async => null); // never ready
      final inbox = InboxController(
        api: ConversationsApi(h.api),
        me: testUser,
        offline: h.offline,
        networkBlocked: () => blocked,
        realtime: false,
      );
      addTearDown(() {
        inbox.dispose();
        h.offline.dispose();
      });
      await inbox.init();
      expect(h.offline.ready, isFalse);
      await inbox.openByUuid('c1');
      await inbox.markRead('c1');
      expect(await inbox.send('x'), isFalse);
      expect(backend.requests, isEmpty);

      blocked = false;
      await inbox.resumeAfterConfirmation();
      expect(backend.requests.any((r) => r.route == 'conversations'), isTrue);
      expect(backend.requests.any((r) => r.route == 'conversations/unread-summary'), isTrue);
    });
  });

  group('durable ordered writes', () {
    test('a draft equal to a queued outbox text is never stored', () async {
      final h = _Harness(_backend());
      addTearDown(h.offline.dispose);
      await h.offline.start();
      await h.goOffline();
      await h.offline.enqueue(conversationUuid: 'c1', note: false, body: 'Texto');
      await h.offline.saveDraft('c1', 'Texto');
      expect(h.offline.readDraft('c1'), isNull);
      await h.offline.saveDraft('c1', 'Texto diferente');
      expect(h.offline.readDraft('c1'), 'Texto diferente');
    });

    test('an enqueued item is invisible (no "Na fila") until its flush finished', () async {
      final storage = _SlowFlushBackend();
      final h = _Harness(_backend(), storage: storage);
      addTearDown(h.offline.dispose);
      await h.offline.start();
      await h.goOffline();
      storage.delay = const Duration(milliseconds: 150);
      final pending = h.offline.enqueue(conversationUuid: 'c1', note: false, body: 'devagar');
      // Committed in memory, not yet in IndexedDB: a reload now would lose it, so it is not shown.
      expect(h.offline.outboxFor('c1'), isEmpty);
      expect(h.offline.allOutbox, isEmpty);
      await pending;
      expect(h.offline.outboxFor('c1').map((i) => i.body), ['devagar']);
    });

    test('an item whose flush fails is neither queued nor left visible', () async {
      final storage = _SlowFlushBackend();
      final h = _Harness(_backend(), storage: storage);
      addTearDown(h.offline.dispose);
      await h.offline.start();
      await h.goOffline();
      storage.failNext = true;
      await expectLater(
        h.offline.enqueue(conversationUuid: 'c1', note: false, body: 'falha'),
        throwsA(anything),
      );
      expect(h.offline.outboxFor('c1'), isEmpty);
    });

    test('flushes never overlap and each write returns only after its own flush', () async {
      final storage = _SlowFlushBackend();
      final h = _Harness(_backend(), storage: storage);
      addTearDown(h.offline.dispose);
      await h.offline.start();
      storage.flushes.clear();
      storage.completed = 0;
      await h.goOffline();
      final a = h.offline.saveDraft('c1', 'um');
      final b = h.offline.saveDraft('c2', 'dois');
      final c = h.offline.enqueue(conversationUuid: 'c1', note: false, body: 'tres');
      await Future.wait([a, b, c]);
      expect(storage.maxConcurrent, 1, reason: 'one flush at a time');
      expect(storage.flushes.length, greaterThanOrEqualTo(3));
      expect(storage.completed, storage.flushes.length);
    });
  });

  group('inbox', () {
    Future<(_Harness, InboxController)> inboxFor(
      FakeBackend backend, {
      bool select = true,
    }) async {
      final h = _Harness(backend);
      final inbox = InboxController(
        api: ConversationsApi(h.api),
        me: testUser,
        offline: h.offline,
        realtime: false,
      );
      addTearDown(() {
        inbox.dispose();
        h.offline.dispose();
      });
      await inbox.init();
      if (select) await inbox.select(inbox.conversations.first);
      return (h, inbox);
    }

    test('M5: a double send while offline enqueues once', () async {
      final (h, inbox) = await inboxFor(_backend());
      await h.goOffline();
      final first = inbox.send('Oi');
      final second = inbox.send('Oi');
      expect(await second, isFalse);
      expect(await first, isTrue);
      expect(h.offline.allOutbox, hasLength(1));
    });

    test('M6: offline retries after a full outbox reuse the clientMessageId', () async {
      final (h, inbox) = await inboxFor(
        _backend(grant: _grantBody(outboxMax: 1)),
      );
      await h.goOffline();
      final filler = await h.offline.enqueue(
        conversationUuid: 'c1',
        note: false,
        body: 'ocupa a fila',
      );
      expect(await inbox.send('B'), isFalse);
      final id = inbox.pendingClientMessageId;
      expect(id, isNotNull);
      expect(await inbox.send('B'), isFalse);
      expect(inbox.pendingClientMessageId, id);
      await h.offline.dismissOutboxItem(filler.clientMessageId);
      expect(await inbox.send('B'), isTrue);
      expect(h.offline.allOutbox.single.clientMessageId, id);
    });

    test('m4: regained connection reloads the list and the open thread', () async {
      final backend = _backend();
      int count(String method, String route) => backend.requests
          .where((r) => r.method == method && r.route == route)
          .length;
      final (h, _) = await inboxFor(backend);
      final l0 = count('GET', 'conversations');
      final t0 = count('GET', 'conversations/c1/messages');
      await h.goOffline();
      await h.goOnline();
      expect(count('GET', 'conversations'), greaterThan(l0));
      expect(count('GET', 'conversations/c1/messages'), greaterThan(t0));
    });

    test('m5: an unfiltered refresh replaces the cached set', () async {
      var all = <Object?>[
        conversationJson('c1', assignedTo: 'user-1'),
        conversationJson('c2'),
      ];
      final backend = _backend(extra: (b) {
        b.on('GET', 'conversations', (_) => FakeBackend.jsonResponse(listBody(all)));
      });
      final (h, inbox) = await inboxFor(backend, select: false);
      await inbox.setTab(InboxTab.all);
      await Future<void>.delayed(const Duration(milliseconds: 30));
      await h.offline.cacheMessages('c2', [
        MessageItem.fromJson(messageJson('m9', 'x'))!,
      ]);
      await h.offline.saveDraft('c2', 'rascunho');
      await h.offline.saveDraft('c1', 'fica');
      expect(h.offline.database!.readConversations(), hasLength(2));
      all = [conversationJson('c1', assignedTo: 'user-1')];
      await inbox.loadList();
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(h.offline.database!.readConversations().map((c) => c.uuid), ['c1']);
      expect(h.offline.database!.readMessages('c2'), isEmpty);
      // M-b: drafts are never pruned by a refresh.
      expect(h.offline.database!.readDraft('c2'), 'rascunho');
      expect(h.offline.database!.readDraft('c1'), 'fica');
    });

    test('M-b: the open conversation is protected; a 404 removes row, messages and draft', () async {
      var all = <Object?>[
        conversationJson('c1', assignedTo: 'user-1'),
        conversationJson('c2'),
      ];
      var thread404 = false;
      final backend = _backend(extra: (b) {
        b.on('GET', 'conversations', (_) => FakeBackend.jsonResponse(listBody(all)));
        b.on('GET', 'conversations/c2/messages', (_) {
          return thread404
              ? FakeBackend.jsonResponse({'status': 'error'}, 404)
              : FakeBackend.jsonResponse(listBody([messageJson('m3', 'oi')]));
        });
      });
      final (h, inbox) = await inboxFor(backend, select: false);
      await inbox.setTab(InboxTab.all);
      await inbox.select(inbox.conversations.firstWhere((c) => c.uuid == 'c2'));
      await Future<void>.delayed(const Duration(milliseconds: 30));
      await h.offline.saveDraft('c2', 'rascunho');
      all = [conversationJson('c1', assignedTo: 'user-1')];
      await inbox.loadList();
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(
        h.offline.database!.readConversations().map((c) => c.uuid),
        containsAll(['c1', 'c2']),
      );
      thread404 = true;
      await inbox.loadThread(silent: true);
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(h.offline.database!.readConversation('c2'), isNull);
      expect(h.offline.database!.readMessages('c2'), isEmpty);
      expect(h.offline.database!.readDraft('c2'), isNull);
    });

    test('minor-4: send-as-note is idempotent, guarded in flight and shows failures', () async {
      var status = 500;
      final ids = <String>[];
      final backend = _backend(extra: (b) {
        b.on('POST', 'conversations/c1/messages', (req) {
          if (req.json['kind'] == 'text') {
            return FakeBackend.jsonResponse({'status': 'error', 'code': 'CONVERSATION_WINDOW_CLOSED'}, 409);
          }
          ids.add(req.json['clientMessageId'] as String);
          return FakeBackend.jsonResponse({'status': 'x'}, status);
        });
      });
      final (h, inbox) = await inboxFor(backend);
      await h.goOffline();
      final item = await h.offline.enqueue(conversationUuid: 'c1', note: false, body: 'oi');
      await h.goOnline();
      expect(h.offline.outboxFor('c1').single.state, OutboxState.rejected);
      await h.offline.handleLocalGrantRevoked(); // no grant: the note goes online
      // handleLocalGrantRevoked rejects queued items; keep ours rejected for the test.
      final notices = <InboxNotice>[];
      inbox.events.listen((e) => notices.add(e.notice));
      final a = inbox.sendRejectedAsNote(item.clientMessageId);
      expect(inbox.isSendingRejectedAsNote(item.clientMessageId), isTrue);
      final b = inbox.sendRejectedAsNote(item.clientMessageId); // double tap
      await Future.wait([a, b]);
      expect(inbox.isSendingRejectedAsNote(item.clientMessageId), isFalse);
      expect(ids, ['n-${item.clientMessageId}']);
      await Future<void>.delayed(Duration.zero);
      expect(notices, contains(InboxNotice.sendFailed));
      expect(h.offline.outboxFor('c1'), hasLength(1)); // still there for a retry
      status = 201;
      await inbox.sendRejectedAsNote(item.clientMessageId);
      expect(ids, ['n-${item.clientMessageId}', 'n-${item.clientMessageId}']);
      expect(h.offline.outboxFor('c1'), isEmpty);
      expect(OfflineController.noteIdFor('x' * 80), hasLength(64));
    });
  });
}

/// In-process BroadcastChannel: a message reaches every other channel of the same name.
class _Bus {
  final List<_FakeChannel> _channels = [];

  OwnerChannel? open(String name) {
    final channel = _FakeChannel(this, name);
    _channels.add(channel);
    return channel;
  }
}

class _FakeChannel implements OwnerChannel {
  _FakeChannel(this._bus, this.name);

  final _Bus _bus;
  final String name;
  final StreamController<String> _controller = StreamController<String>.broadcast();

  @override
  Stream<String> get messages => _controller.stream;

  @override
  void post(String message) {
    for (final other in List.of(_bus._channels)) {
      if (!identical(other, this) && other.name == name && !other._controller.isClosed) {
        scheduleMicrotask(() {
          if (!other._controller.isClosed) other._controller.add(message);
        });
      }
    }
  }

  @override
  void close() {
    _bus._channels.remove(this);
    unawaited(_controller.close());
  }
}

/// Memory backend whose flushes are slow and counted: proves flushes run one at a time.
class _SlowFlushBackend extends MemoryOfflineStorageBackend {
  _SlowFlushBackend() : super(deviceId: _deviceId);

  final List<int> flushes = [];
  int running = 0;
  int maxConcurrent = 0;
  int completed = 0;
  Duration delay = const Duration(milliseconds: 20);
  bool failNext = false;

  @override
  Future<void> flush(String dbName) async {
    if (failNext) {
      failNext = false;
      throw StateError('IndexedDB failed');
    }
    flushes.add(flushes.length);
    running++;
    if (running > maxConcurrent) maxConcurrent = running;
    await Future<void>.delayed(delay);
    running--;
    completed++;
  }
}
