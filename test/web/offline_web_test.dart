@TestOn('browser')
library;

import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:mnscloud_conversations_app/src/offline/db_lock_web.dart';
import 'package:mnscloud_conversations_app/src/offline/offline_database.dart';
import 'package:mnscloud_conversations_app/src/offline/offline_exceptions.dart';
import 'package:mnscloud_conversations_app/src/offline/offline_database_name.dart';
import 'package:mnscloud_conversations_app/src/offline/offline_models.dart';
import 'package:mnscloud_conversations_app/src/offline/owner_channel_web.dart';
import 'package:mnscloud_conversations_app/src/offline/offline_storage_web.dart';
import 'package:mnscloud_conversations_app/src/offline/web_key_store.dart';
import 'package:sqlite3/wasm.dart';

/// Real Chrome / IndexedDB test for the C6 encrypted offline SQLite database.
/// Run with `flutter test --platform chrome test/web`.
///
/// Proves:
/// 1. The database opens with the AES-GCM-wrapped key from IndexedDB (`multipleciphers-<vfs>`).
/// 2. The raw IndexedDB `blocks` store contains no plaintext `SQLite format 3` header or content.
/// 3. Opening the persisted encrypted file with a wrong key is refused.
/// 4. Data survives closing and reopening in a fresh WASM + IndexedDbFileSystem instance after
///    `flush()`.
void main() {
  const userUuid = '11111111-1111-1111-1111-111111111111';
  const envUuid = '22222222-2222-2222-2222-222222222222';
  final dbName = offlineDatabaseName(userUuid, envUuid);
  final wasmUri = Uri.base.resolve('sqlite3mc.wasm');

  setUp(() async {
    await _deleteIndexedDb(dbName);
    await _deleteIndexedDb('mnscloud_conversations_keys_test');
  });

  test('opens with wrapped key, encrypts stored blocks, rejects wrong key and survives reopen', () async {
    final keyStore = WebKeyStore(dbName: 'mnscloud_conversations_keys_test');
    final firstBackend = WebOfflineStorageBackend(
      wasmUri: wasmUri,
      keyStore: keyStore,
    );

    final db = await OfflineDatabase.open(
      userUuid: userUuid,
      environmentUuid: envUuid,
      backend: firstBackend,
    );
    expect(db.isEncrypted, isTrue);

    await db.saveDraft('conv-1', 'Segredo bancário 4242');
    await db.upsertConversations(
      [
        {
          'CnvUUID': 'conv-1',
          'ContactName': 'Cliente Confidencial',
          'LastMessage': 'Token secreto 9988',
          'CnvState': 'open',
          'CnvLastMessageAt': '2026-12-06T12:00:00Z',
        },
      ],
      syncedAt: DateTime.utc(2026, 12, 6, 12, 0),
      maxConversations: 50,
    );
    await db.enqueueOutboxAndClearDraft(
      OutboxItem(
        clientMessageId: 'cm-web-1',
        conversationUuid: 'conv-1',
        kind: 'text',
        body: 'Mensagem na fila web',
        queuedAt: DateTime.utc(2026, 12, 6, 12, 5),
        grantUuid: 'grant-web-1',
      ),
      outboxMax: 50,
    );
    await db.saveDraft('conv-2', 'Outro rascunho persistido');

    db.close();
    await firstBackend.closeFileSystem(dbName);

    // 2. Inspect raw bytes stored in IndexedDB `blocks` store: must NOT start with
    //    `SQLite format 3` and must NOT contain any plaintext payload.
    final rawBlocks = await _readIndexedDbBlocks(dbName);
    expect(rawBlocks, isNotEmpty);
    final combined = latin1.decode([for (final b in rawBlocks) ...b]);
    expect(combined, isNot(contains('SQLite format 3')));
    expect(combined, isNot(contains('Cliente Confidencial')));
    expect(combined, isNot(contains('Mensagem na fila web')));
    expect(combined, isNot(contains('Outro rascunho persistido')));

    // 3. Opening the stored file directly with a wrong key MUST fail.
    final wrongSqlite = await WasmSqlite3.loadFromUrl(wasmUri);
    final wrongFs = await IndexedDbFileSystem.open(
      dbName: dbName,
      vfsName: '$dbName-wrong',
    );
    wrongSqlite.registerVirtualFileSystem(wrongFs, makeDefault: false);
    final wrongDb = wrongSqlite.open(
      '/$dbName.db',
      vfs: 'multipleciphers-$dbName-wrong',
    );
    wrongDb.execute("PRAGMA key = '${'0' * 64}';");
    expect(
      () => wrongDb.select('SELECT count(*) FROM sqlite_master;'),
      throwsException,
    );
    wrongDb.close();
    await wrongFs.close();

    // 4. Fresh backend & fresh WebKeyStore instance (simulating a full page reload):
    //    data survives close/reopen after flush!
    final secondBackend = WebOfflineStorageBackend(
      wasmUri: wasmUri,
      keyStore: WebKeyStore(dbName: 'mnscloud_conversations_keys_test'),
    );
    final reopened = await OfflineDatabase.open(
      userUuid: userUuid,
      environmentUuid: envUuid,
      backend: secondBackend,
    );
    expect(reopened.isEncrypted, isTrue);
    expect(reopened.readConversations().single.contactName, 'Cliente Confidencial');
    expect(reopened.readDraft('conv-2'), 'Outro rascunho persistido');
    expect(reopened.readOutbox(conversationUuid: 'conv-1').single.body, 'Mensagem na fila web');
    reopened.close();
    await secondBackend.closeFileSystem(dbName);
  });

  test('B1: only one owner of the database lock; release hands it over', () async {
    final name = 'lock-test-${DateTime.now().microsecondsSinceEpoch}';
    final first = await acquireExclusiveDbLock(name);
    expect(first, isNotNull);
    expect(await acquireExclusiveDbLock(name), isNull);
    expect(await acquireExclusiveDbLock('other-$name'), isNotNull);
    first!();
    await Future<void>.delayed(const Duration(milliseconds: 50));
    final again = await acquireExclusiveDbLock(name);
    expect(again, isNotNull);
    again!();
  });

  test('m6: absent key reads null; unreadable key throws and is never replaced', () async {
    final keyStore = WebKeyStore(dbName: 'mnscloud_conversations_keys_test');
    expect(await keyStore.readWrappedKey('db-a'), isNull);
    final hex = 'ab' * 32;
    await keyStore.writeWrappedKey('db-a', hex);
    expect(await keyStore.readWrappedKey('db-a'), hex);
    // A fresh store (page reload) reads it back through the persisted wrapping key.
    expect(
      await WebKeyStore(dbName: 'mnscloud_conversations_keys_test').readWrappedKey('db-a'),
      hex,
    );

    await _putEntry('mnscloud_conversations_keys_test', 'dbkey:db-a', 'garbage.notbase64');
    final fresh = WebKeyStore(dbName: 'mnscloud_conversations_keys_test');
    await expectLater(
      fresh.readWrappedKey('db-a'),
      throwsA(isA<OfflineKeyUnreadableException>()),
    );
    // Still unreadable on the next call: nothing was regenerated or cached as absent.
    await expectLater(
      fresh.readWrappedKey('db-a'),
      throwsA(isA<OfflineKeyUnreadableException>()),
    );
    await _deleteIndexedDb('mnscloud_conversations_keys_test');
  });


  test('M-d: the BroadcastChannel reaches the other tab, not the sender', () async {
    final name = 'chan-test-${DateTime.now().microsecondsSinceEpoch}';
    final a = openOwnerChannel(name)!;
    final b = openOwnerChannel(name)!;
    final got = <String>[];
    final self = <String>[];
    final sub = b.messages.listen(got.add);
    final subA = a.messages.listen(self.add);
    a.post('{"type":"ping"}');
    await Future<void>.delayed(const Duration(milliseconds: 200));
    expect(got, ['{"type":"ping"}']);
    expect(self, isEmpty);
    await sub.cancel();
    await subA.cancel();
    a.close();
    b.close();
  });


  test('session hint: sealed in IndexedDB, readable after reload, removable', () async {
    final store = WebKeyStore(dbName: 'mnscloud_conversations_keys_test');
    expect(await store.readSessionHint(), isNull);
    await store.writeSessionHint('{"userUuid":"user-xyz","environmentUuid":"e"}');
    expect(
      await WebKeyStore(dbName: 'mnscloud_conversations_keys_test').readSessionHint(),
      '{"userUuid":"user-xyz","environmentUuid":"e"}',
    );
    await store.deleteSessionHint();
    expect(await store.readSessionHint(), isNull);
    await _deleteIndexedDb('mnscloud_conversations_keys_test');
  });

}

Future<void> _deleteIndexedDb(String name) async {
  final factory = globalContext['indexedDB'] as JSObject;
  final req = factory.callMethod<JSObject>('deleteDatabase'.toJS, name.toJS);
  final completer = Completer<void>();
  req['onsuccess'] = ((JSAny _) {
    if (!completer.isCompleted) completer.complete();
  }).toJS;
  req['onerror'] = ((JSAny _) {
    if (!completer.isCompleted) completer.complete();
  }).toJS;
  req['onblocked'] = ((JSAny _) {
    if (!completer.isCompleted) completer.complete();
  }).toJS;
  await completer.future;
}

Future<List<Uint8List>> _readIndexedDbBlocks(String dbName) async {
  final factory = globalContext['indexedDB'] as JSObject;
  final openReq = factory.callMethod<JSObject>('open'.toJS, dbName.toJS);
  final db = await _idbRequest(openReq) as JSObject;
  try {
    final tx = db.callMethod<JSObject>(
      'transaction'.toJS,
      'blocks'.toJS,
      'readonly'.toJS,
    );
    final store = tx.callMethod<JSObject>('objectStore'.toJS, 'blocks'.toJS);
    final all = await _idbRequest(store.callMethod<JSObject>('getAll'.toJS));
    final list = (all as JSArray).toDart;
    final out = <Uint8List>[];
    for (final entry in list) {
      if (entry != null && entry.isA<JSArrayBuffer>()) {
        out.add((entry as JSArrayBuffer).toDart.asUint8List());
      }
    }
    return out;
  } finally {
    db.callMethod('close'.toJS);
  }
}

Future<JSAny?> _idbRequest(JSObject request) {
  final completer = Completer<JSAny?>();
  request['onsuccess'] = ((JSAny _) {
    if (!completer.isCompleted) completer.complete(request['result']);
  }).toJS;
  request['onerror'] = ((JSAny _) {
    if (!completer.isCompleted) {
      completer.completeError(StateError('IndexedDB request failed'));
    }
  }).toJS;
  return completer.future;
}

Future<void> _putEntry(String dbName, String key, String value) async {
  final factory = globalContext['indexedDB'] as JSObject;
  final db = await _idbRequest(factory.callMethod<JSObject>('open'.toJS, dbName.toJS)) as JSObject;
  try {
    final tx = db.callMethod<JSObject>('transaction'.toJS, 'entries'.toJS, 'readwrite'.toJS);
    final store = tx.callMethod<JSObject>('objectStore'.toJS, 'entries'.toJS);
    await _idbRequest(store.callMethod<JSObject>('put'.toJS, value.toJS, key.toJS));
  } finally {
    db.callMethod('close'.toJS);
  }
}
