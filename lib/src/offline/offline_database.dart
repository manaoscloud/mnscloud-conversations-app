import 'dart:convert';

import 'package:sqlite3/common.dart';

import '../conversations/models.dart';
import 'offline_database_name.dart';
import 'offline_models.dart';
import 'offline_storage.dart';

final RegExp _hexKeyPattern = RegExp(r'^[0-9a-f]{64}$');

/// Encrypted local SQLite database for one `(userUuid, environmentUuid)` pair.
///
/// - Uses `PRAGMA key` with a 32-byte random key stored wrapped via [OfflineStorageBackend].
/// - If the stored key cannot open the file, deletes the database and starts empty.
/// - Disables WAL (`PRAGMA journal_mode = DELETE`) and flushes after every write transaction
///   (`await backend.flush(dbName)`), so IndexedDB persists every commit immediately.
/// - Stores only tenant-authorized conversation snapshots, messages, drafts, outbox items and
///   offline grant/policy metadata — never tokens, cookies or session secrets.
class OfflineDatabase {
  OfflineDatabase._({
    required this.dbName,
    required this.backend,
    required this._db,
  });

  static const currentSchemaVersion = 1;

  static const _metaGrantKey = 'grant_json';
  static const _metaPolicyKey = 'policy_json';
  static const _metaSyncedAtKey = 'synced_at';

  final String dbName;
  final OfflineStorageBackend backend;
  final CommonDatabase _db;
  bool _closed = false;

  bool get isClosed => _closed;

  /// True when the underlying SQLite build supports SQLite3MultipleCiphers (`PRAGMA cipher`).
  bool get isEncrypted {
    if (_closed) return false;
    try {
      return _db.select('PRAGMA cipher').isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  /// Opens (or creates) the encrypted database for `(userUuid, environmentUuid)`.
  static Future<OfflineDatabase> open({
    required String userUuid,
    required String environmentUuid,
    required OfflineStorageBackend backend,
  }) async {
    final dbName = offlineDatabaseName(userUuid, environmentUuid);
    var key = await backend.readKey(dbName);
    if (key == null || !_hexKeyPattern.hasMatch(key)) {
      key = generateRandomHex(32);
      await backend.writeKey(dbName, key);
    }

    CommonDatabase db;
    try {
      db = await _openAndKey(backend, dbName, key);
    } on _KeyRejectedException {
      // The file opened but rejects the key (key reset or corrupted file): delete and start
      // fresh with the current key. A failure of `backend.open` or any other storage error is
      // NOT this case: it propagates and the data stays untouched.
      await backend.delete(dbName);
      db = await _openAndKey(backend, dbName, key);
    }

    final instance = OfflineDatabase._(dbName: dbName, backend: backend, db: db);
    await instance._migrate();
    return instance;
  }

  static Future<CommonDatabase> _openAndKey(
    OfflineStorageBackend backend,
    String dbName,
    String keyHex,
  ) async {
    if (!_hexKeyPattern.hasMatch(keyHex)) {
      throw ArgumentError('Invalid offline database key format');
    }
    final db = await backend.open(dbName);
    try {
      if (backend.supportsEncryption) {
        db.execute("PRAGMA key = '$keyHex';");
      }
      // Triggers page decryption; fails immediately when the key is wrong.
      db.select('SELECT count(*) FROM sqlite_master;');
      db.execute('PRAGMA journal_mode = DELETE;');
      db.execute('PRAGMA foreign_keys = ON;');
      return db;
    } catch (_) {
      try {
        db.close();
      } catch (_) {}
      throw const _KeyRejectedException();
    }
  }

  Future<void> _migrate() async {
    final versionRows = _db.select('PRAGMA user_version;');
    final version = versionRows.isEmpty
        ? 0
        : (versionRows.first.values.first as int? ?? 0);
    if (version >= currentSchemaVersion) return;

    await _write((db) {
      if (version < 1) {
        db.execute('''
          CREATE TABLE IF NOT EXISTS meta (
            key TEXT PRIMARY KEY,
            value TEXT NOT NULL
          );
          CREATE TABLE IF NOT EXISTS conversations (
            uuid TEXT PRIMARY KEY,
            row_json TEXT NOT NULL,
            last_message_at TEXT,
            synced_at TEXT NOT NULL
          );
          CREATE INDEX IF NOT EXISTS idx_conversations_order
            ON conversations (last_message_at DESC, synced_at DESC);
          CREATE TABLE IF NOT EXISTS messages (
            uuid TEXT PRIMARY KEY,
            conversation_uuid TEXT NOT NULL,
            client_message_id TEXT,
            row_json TEXT NOT NULL,
            sent_at TEXT,
            seq INTEGER NOT NULL
          );
          CREATE INDEX IF NOT EXISTS idx_messages_conversation
            ON messages (conversation_uuid, sent_at ASC, seq ASC);
          CREATE TABLE IF NOT EXISTS drafts (
            conversation_uuid TEXT PRIMARY KEY,
            body TEXT NOT NULL,
            updated_at TEXT NOT NULL
          );
          CREATE TABLE IF NOT EXISTS outbox (
            client_message_id TEXT PRIMARY KEY,
            conversation_uuid TEXT NOT NULL,
            kind TEXT NOT NULL,
            body TEXT NOT NULL,
            queued_at TEXT NOT NULL,
            grant_uuid TEXT NOT NULL,
            state TEXT NOT NULL,
            attempts INTEGER NOT NULL DEFAULT 0,
            next_attempt_at TEXT,
            last_code TEXT,
            last_message TEXT
          );
          CREATE INDEX IF NOT EXISTS idx_outbox_conversation
            ON outbox (conversation_uuid, queued_at ASC);
          CREATE INDEX IF NOT EXISTS idx_outbox_state
            ON outbox (state, next_attempt_at ASC);
        ''');
        db.execute('PRAGMA user_version = $currentSchemaVersion;');
      }
    });
  }

  /// Runs [action] inside an immediate transaction and flushes the VFS to IndexedDB.
  Future<T> _write<T>(T Function(CommonDatabase db) action) async {
    if (_closed) {
      throw StateError('OfflineDatabase($dbName) is closed');
    }
    // The transaction itself runs to completion in one synchronous turn (so two writes can never
    // interleave); only the IndexedDB flushes are chained, one at a time and in order, and the
    // caller (the "Na fila" bubble, the draft) is released only after its own commit is durable.
    _db.execute('BEGIN IMMEDIATE;');
    try {
      final result = action(_db);
      _db.execute('COMMIT;');
      await _flushInOrder();
      return result;
    } catch (_) {
      try {
        _db.execute('ROLLBACK;');
      } catch (_) {}
      rethrow;
    }
  }

  Future<void> _flushTail = Future<void>.value();

  /// Flushes to IndexedDB after every earlier flush finished: the web file system returns an
  /// already running flush for a new request, which would not cover the commit just made.
  Future<void> _flushInOrder() {
    final next = _flushTail.then((_) => backend.flush(dbName));
    _flushTail = next.then((_) {}, onError: (_) {});
    return next;
  }

  // ---- Metadata (grant, policy, syncedAt) ---------------------------------------------------

  OfflineMeta readMeta() {
    if (_closed) return const OfflineMeta();
    final map = <String, String>{};
    for (final row in _db.select('SELECT key, value FROM meta')) {
      map[row['key'] as String] = row['value'] as String;
    }
    OfflineGrant? grant;
    final grantRaw = map[_metaGrantKey];
    if (grantRaw != null) {
      try {
        final decoded = jsonDecode(grantRaw);
        if (decoded is Map) grant = OfflineGrant.fromJson(decoded);
      } catch (_) {}
    }
    OfflinePolicy? policy;
    final policyRaw = map[_metaPolicyKey];
    if (policyRaw != null) {
      try {
        final decoded = jsonDecode(policyRaw);
        if (decoded is Map) policy = OfflinePolicy.fromJson(decoded);
      } catch (_) {}
    }
    final syncedRaw = map[_metaSyncedAtKey];
    final syncedAt = syncedRaw == null
        ? null
        : DateTime.tryParse(syncedRaw)?.toUtc();
    return OfflineMeta(grant: grant, policy: policy, syncedAt: syncedAt);
  }

  Future<void> saveGrantAndPolicy(
    OfflineGrant grant,
    OfflinePolicy policy,
  ) => _write((db) {
    db.execute(
      'INSERT OR REPLACE INTO meta (key, value) VALUES (?, ?)',
      [_metaGrantKey, jsonEncode(grant.toJson())],
    );
    db.execute(
      'INSERT OR REPLACE INTO meta (key, value) VALUES (?, ?)',
      [_metaPolicyKey, jsonEncode(policy.toJson())],
    );
  });

  Future<void> savePolicy(OfflinePolicy policy) => _write((db) {
    db.execute(
      'INSERT OR REPLACE INTO meta (key, value) VALUES (?, ?)',
      [_metaPolicyKey, jsonEncode(policy.toJson())],
    );
  });

  Future<void> saveSyncedAt(DateTime syncedAt) => _write((db) {
    db.execute(
      'INSERT OR REPLACE INTO meta (key, value) VALUES (?, ?)',
      [_metaSyncedAtKey, syncedAt.toUtc().toIso8601String()],
    );
  });

  Future<void> clearGrant() => _write((db) {
    db.execute('DELETE FROM meta WHERE key = ?', [_metaGrantKey]);
  });

  // ---- Conversations cache ------------------------------------------------------------------

  /// Stores [rawRows] (API conversation row maps) and enforces [maxConversations] (evicting the
  /// oldest conversations and their cached messages; drafts and outbox items are never touched).
  Future<void> upsertConversations(
    List<Map<String, Object?>> rawRows, {
    required DateTime syncedAt,
    required int maxConversations,
  }) => _write((db) {
    final syncedIso = syncedAt.toUtc().toIso8601String();
    final stmt = db.prepare(
      'INSERT OR REPLACE INTO conversations '
      '(uuid, row_json, last_message_at, synced_at) VALUES (?, ?, ?, ?)',
    );
    try {
      for (final row in rawRows) {
        final uuid = row['CnvUUID']?.toString();
        if (uuid == null || uuid.isEmpty) continue;
        final lastAtRaw = row['CnvLastMessageAt']?.toString();
        final lastAt = lastAtRaw == null
            ? null
            : DateTime.tryParse(lastAtRaw)?.toUtc().toIso8601String();
        stmt.execute([uuid, jsonEncode(row), lastAt, syncedIso]);
      }
    } finally {
      stmt.close();
    }
    db.execute(
      'INSERT OR REPLACE INTO meta (key, value) VALUES (?, ?)',
      [_metaSyncedAtKey, syncedIso],
    );
    if (maxConversations > 0) {
      final evicted = db.select(
        '''
        SELECT uuid FROM conversations
        ORDER BY COALESCE(last_message_at, '') DESC, synced_at DESC, uuid ASC
        LIMIT -1 OFFSET ?
        ''',
        [maxConversations],
      );
      for (final row in evicted) {
        final uuid = row['uuid'] as String;
        db.execute('DELETE FROM conversations WHERE uuid = ?', [uuid]);
        db.execute('DELETE FROM messages WHERE conversation_uuid = ?', [uuid]);
      }
    }
  });

  /// A fresh unfiltered first page arrived: keeps only [keepUuids] (and [protectUuid], the open
  /// conversation), removing every other cached conversation row with its cached messages.
  /// Drafts and outbox items are never touched.
  Future<void> retainConversations(
    Set<String> keepUuids, {
    String? protectUuid,
  }) => _write((db) {
    final rows = db.select('SELECT uuid FROM conversations');
    for (final row in rows) {
      final uuid = row['uuid'] as String;
      if (keepUuids.contains(uuid) || uuid == protectUuid) continue;
      db.execute('DELETE FROM conversations WHERE uuid = ?', [uuid]);
      db.execute('DELETE FROM messages WHERE conversation_uuid = ?', [uuid]);
    }
  });

  /// The server answered 403/404 for [uuid]: it is gone or no longer visible, so its cached row,
  /// messages and draft are removed.
  Future<void> removeConversation(String uuid) => _write((db) {
    db.execute('DELETE FROM conversations WHERE uuid = ?', [uuid]);
    db.execute('DELETE FROM messages WHERE conversation_uuid = ?', [uuid]);
    db.execute('DELETE FROM drafts WHERE conversation_uuid = ?', [uuid]);
  });

  OutboxItem? readOutboxItem(String clientMessageId) {
    if (_closed) return null;
    final rows = _db.select(
      'SELECT * FROM outbox WHERE client_message_id = ?',
      [clientMessageId],
    );
    return rows.isEmpty ? null : _outboxFromRow(rows.first);
  }

  List<ConversationItem> readConversations() {
    if (_closed) return const [];
    final rows = _db.select(
      '''
      SELECT row_json FROM conversations
      ORDER BY COALESCE(last_message_at, '') DESC, synced_at DESC, uuid ASC
      ''',
    );
    final result = <ConversationItem>[];
    for (final row in rows) {
      try {
        final decoded = jsonDecode(row['row_json'] as String);
        final item = ConversationItem.fromJson(decoded);
        if (item != null) result.add(item);
      } catch (_) {
        // Ignore corrupt row.
      }
    }
    return result;
  }

  ConversationItem? readConversation(String uuid) {
    if (_closed) return null;
    final rows = _db.select(
      'SELECT row_json FROM conversations WHERE uuid = ?',
      [uuid],
    );
    if (rows.isEmpty) return null;
    try {
      return ConversationItem.fromJson(
        jsonDecode(rows.first['row_json'] as String),
      );
    } catch (_) {
      return null;
    }
  }

  // ---- Messages cache -----------------------------------------------------------------------

  /// Stores [rawRows] (oldest-first API message row maps) for [conversationUuid] and retains only
  /// the newest [maxMessages] messages for that conversation.
  Future<void> upsertMessages(
    String conversationUuid,
    List<Map<String, Object?>> rawRows, {
    required int maxMessages,
  }) => _write((db) {
    final stmt = db.prepare(
      'INSERT OR REPLACE INTO messages '
      '(uuid, conversation_uuid, client_message_id, row_json, sent_at, seq) '
      'VALUES (?, ?, ?, ?, ?, ?)',
    );
    try {
      for (var i = 0; i < rawRows.length; i++) {
        final row = rawRows[i];
        final uuid = row['CnmUUID']?.toString();
        if (uuid == null || uuid.isEmpty) continue;
        final sentAtRaw = row['CnmSentAt']?.toString();
        final sentAt = sentAtRaw == null
            ? null
            : DateTime.tryParse(sentAtRaw)?.toUtc().toIso8601String();
        final clientId =
            row['CnmClientMessageId']?.toString() ??
            row['clientMessageId']?.toString();
        stmt.execute([
          uuid,
          conversationUuid,
          (clientId != null && clientId.isNotEmpty) ? clientId : null,
          jsonEncode(row),
          sentAt,
          i,
        ]);
      }
    } finally {
      stmt.close();
    }
    if (maxMessages > 0) {
      db.execute(
        '''
        DELETE FROM messages
        WHERE conversation_uuid = ?
          AND uuid NOT IN (
            SELECT uuid FROM messages
            WHERE conversation_uuid = ?
            ORDER BY COALESCE(sent_at, '') DESC, seq DESC, uuid DESC
            LIMIT ?
          )
        ''',
        [conversationUuid, conversationUuid, maxMessages],
      );
    }
  });

  List<MessageItem> readMessages(String conversationUuid) {
    if (_closed) return const [];
    final rows = _db.select(
      '''
      SELECT row_json FROM messages
      WHERE conversation_uuid = ?
      ORDER BY COALESCE(sent_at, '') ASC, seq ASC, uuid ASC
      ''',
      [conversationUuid],
    );
    final result = <MessageItem>[];
    for (final row in rows) {
      try {
        final item = MessageItem.fromJson(
          jsonDecode(row['row_json'] as String),
        );
        if (item != null) result.add(item);
      } catch (_) {}
    }
    return result;
  }

  // ---- Drafts -------------------------------------------------------------------------------

  String? readDraft(String conversationUuid) {
    if (_closed) return null;
    final rows = _db.select(
      'SELECT body FROM drafts WHERE conversation_uuid = ?',
      [conversationUuid],
    );
    if (rows.isEmpty) return null;
    return rows.first['body'] as String;
  }

  List<DraftEntry> allDrafts() {
    if (_closed) return const [];
    return [
      for (final row in _db.select(
        'SELECT conversation_uuid, body, updated_at FROM drafts ORDER BY updated_at DESC',
      ))
        DraftEntry(
          conversationUuid: row['conversation_uuid'] as String,
          body: row['body'] as String,
          updatedAt:
              DateTime.tryParse(row['updated_at'] as String)?.toUtc() ??
              DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
        ),
    ];
  }

  Future<void> saveDraft(
    String conversationUuid,
    String body, {
    DateTime? now,
  }) => _write((db) {
    if (body.trim().isEmpty) {
      db.execute('DELETE FROM drafts WHERE conversation_uuid = ?', [
        conversationUuid,
      ]);
      return;
    }
    // A text that is already in the outbox was sent: it never comes back as a draft (a late
    // debounce or an echo of the text field would otherwise resurrect it).
    final queued = db.select(
      'SELECT 1 FROM outbox WHERE conversation_uuid = ? AND body = ? '
      "AND state IN ('queued', 'sending', 'failed') LIMIT 1",
      [conversationUuid, body],
    );
    if (queued.isNotEmpty) return;
    db.execute(
      'INSERT OR REPLACE INTO drafts (conversation_uuid, body, updated_at) '
      'VALUES (?, ?, ?)',
      [
        conversationUuid,
        body,
        (now ?? DateTime.now()).toUtc().toIso8601String(),
      ],
    );
  });

  Future<void> deleteDraft(String conversationUuid) => _write((db) {
    db.execute('DELETE FROM drafts WHERE conversation_uuid = ?', [
      conversationUuid,
    ]);
  });

  // ---- Outbox -------------------------------------------------------------------------------

  /// Items committed in memory whose IndexedDB flush has not finished: a reload now would lose
  /// them, so they are neither shown ("Na fila") nor counted as queued until durable.
  final Set<String> _notDurable = <String>{};

  /// Atomically inserts [item] into `outbox` and removes any draft of `item.conversationUuid` in
  /// a single SQLite transaction. Throws [OutboxFullException] if pending items already reached
  /// [outboxMax]. Returns only after the commit is flushed to IndexedDB.
  Future<void> enqueueOutboxAndClearDraft(
    OutboxItem item, {
    required int outboxMax,
  }) async {
    final existed = readOutboxItem(item.clientMessageId) != null;
    _notDurable.add(item.clientMessageId);
    try {
      await _enqueueNow(item, outboxMax: outboxMax);
    } on Object {
      // Not durable (or refused): it must not stay visible in memory either (an item that was
      // already there before this call is left alone).
      try {
        if (!_closed && !existed) {
          _db.execute('DELETE FROM outbox WHERE client_message_id = ?', [
            item.clientMessageId,
          ]);
        }
      } catch (_) {}
      rethrow;
    } finally {
      _notDurable.remove(item.clientMessageId);
    }
  }

  Future<void> _enqueueNow(
    OutboxItem item, {
    required int outboxMax,
  }) => _write((db) {
    final countRow = db.select(
      "SELECT count(*) AS total FROM outbox WHERE state IN ('queued', 'sending', 'failed')",
    );
    final pending = (countRow.first['total'] as int?) ?? 0;
    if (pending >= outboxMax) {
      throw OutboxFullException(outboxMax);
    }
    db.execute(
      '''
      INSERT INTO outbox (
        client_message_id, conversation_uuid, kind, body, queued_at,
        grant_uuid, state, attempts, next_attempt_at, last_code, last_message
      ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
      ''',
      [
        item.clientMessageId,
        item.conversationUuid,
        item.kind,
        item.body,
        item.queuedAt.toUtc().toIso8601String(),
        item.grantUuid,
        item.state.name,
        item.attempts,
        item.nextAttemptAt?.toUtc().toIso8601String(),
        item.lastCode,
        item.lastMessage,
      ],
    );
    db.execute('DELETE FROM drafts WHERE conversation_uuid = ?', [
      item.conversationUuid,
    ]);
  });

  /// Replaces a rejected reply with a new internal note item in one transaction.
  Future<void> convertRejectedToNote({
    required String rejectedClientMessageId,
    required OutboxItem noteItem,
    required int outboxMax,
  }) => _write((db) {
    final countRow = db.select(
      "SELECT count(*) AS total FROM outbox WHERE state IN ('queued', 'sending', 'failed')",
    );
    final pending = (countRow.first['total'] as int?) ?? 0;
    if (pending >= outboxMax) {
      throw OutboxFullException(outboxMax);
    }
    db.execute('DELETE FROM outbox WHERE client_message_id = ?', [
      rejectedClientMessageId,
    ]);
    db.execute(
      '''
      INSERT INTO outbox (
        client_message_id, conversation_uuid, kind, body, queued_at,
        grant_uuid, state, attempts, next_attempt_at, last_code, last_message
      ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
      ''',
      [
        noteItem.clientMessageId,
        noteItem.conversationUuid,
        noteItem.kind,
        noteItem.body,
        noteItem.queuedAt.toUtc().toIso8601String(),
        noteItem.grantUuid,
        noteItem.state.name,
        noteItem.attempts,
        noteItem.nextAttemptAt?.toUtc().toIso8601String(),
        noteItem.lastCode,
        noteItem.lastMessage,
      ],
    );
  });

  List<OutboxItem> readOutbox({String? conversationUuid}) {
    if (_closed) return const [];
    final rows = conversationUuid == null
        ? _db.select('SELECT * FROM outbox ORDER BY queued_at ASC, rowid ASC')
        : _db.select(
            'SELECT * FROM outbox WHERE conversation_uuid = ? '
            'ORDER BY queued_at ASC, rowid ASC',
            [conversationUuid],
          );
    return [
      for (final row in rows)
        if (!_notDurable.contains(row['client_message_id'])) _outboxFromRow(row),
    ];
  }

  /// Items ready to be sent at [now]: `queued`, or `failed` whose backoff elapsed.
  List<OutboxItem> readDueOutbox(DateTime now) {
    if (_closed) return const [];
    final iso = now.toUtc().toIso8601String();
    final rows = _db.select(
      '''
      SELECT * FROM outbox
      WHERE state = 'queued'
         OR (state = 'failed' AND (next_attempt_at IS NULL OR next_attempt_at <= ?))
      ORDER BY queued_at ASC, rowid ASC
      ''',
      [iso],
    );
    return [
      for (final row in rows)
        if (!_notDurable.contains(row['client_message_id'])) _outboxFromRow(row),
    ];
  }

  int unsentOutboxCount() {
    if (_closed) return 0;
    final rows = _db.select(
      "SELECT count(*) AS total FROM outbox WHERE state IN ('queued', 'sending', 'failed')",
    );
    return (rows.first['total'] as int?) ?? 0;
  }

  Future<void> updateOutboxState(
    String clientMessageId, {
    required OutboxState state,
    int? attempts,
    DateTime? nextAttemptAt,
    bool clearNextAttempt = false,
    String? lastCode,
    String? lastMessage,
    bool clearLastError = false,
  }) => _write((db) {
    final existing = db.select(
      'SELECT attempts, next_attempt_at, last_code, last_message '
      'FROM outbox WHERE client_message_id = ?',
      [clientMessageId],
    );
    if (existing.isEmpty) return;
    final row = existing.first;
    final nextAttempts = attempts ?? (row['attempts'] as int? ?? 0);
    final nextAt = clearNextAttempt
        ? null
        : (nextAttemptAt?.toUtc().toIso8601String() ??
              row['next_attempt_at'] as String?);
    final code = clearLastError ? null : (lastCode ?? row['last_code'] as String?);
    final message = clearLastError
        ? null
        : (lastMessage ?? row['last_message'] as String?);
    db.execute(
      '''
      UPDATE outbox
      SET state = ?, attempts = ?, next_attempt_at = ?, last_code = ?, last_message = ?
      WHERE client_message_id = ?
      ''',
      [state.name, nextAttempts, nextAt, code, message, clientMessageId],
    );
  });

  /// Recovers any items left in `sending` from a killed/reloaded tab back to `queued`.
  Future<void> recoverSendingItems() => _write((db) {
    db.execute("UPDATE outbox SET state = 'queued' WHERE state = 'sending'");
  });

  /// Clears backoff timers on failed items when connectivity returns so flush retries promptly.
  Future<void> resetFailedBackoff() => _write((db) {
    db.execute(
      "UPDATE outbox SET next_attempt_at = NULL WHERE state = 'failed'",
    );
  });

  Future<void> deleteOutboxItem(String clientMessageId) => _write((db) {
    db.execute('DELETE FROM outbox WHERE client_message_id = ?', [
      clientMessageId,
    ]);
  });

  /// Removes `sent` outbox entries once the server thread shows them (matching `clientMessageId`).
  Future<void> pruneSentOutboxForConversation(
    String conversationUuid, {
    Set<String>? seenClientMessageIds,
  }) => _write((db) {
    if (seenClientMessageIds == null) {
      db.execute(
        "DELETE FROM outbox WHERE conversation_uuid = ? AND state = 'sent'",
        [conversationUuid],
      );
      return;
    }
    for (final id in seenClientMessageIds) {
      db.execute(
        'DELETE FROM outbox WHERE conversation_uuid = ? AND client_message_id = ? '
        "AND state IN ('sent', 'sending', 'queued')",
        [conversationUuid, id],
      );
    }
  });

  // ---- Revocation & Wipe --------------------------------------------------------------------

  /// Local grant was revoked: wipe cached conversations, messages and drafts; mark queued/sending/
  /// failed outbox items as `rejected` with [code] and keep them for display until dismissed.
  Future<void> applyGrantRevocation({
    String code = offlineGrantRevokedCode,
    String? onlyGrantUuid,
  }) => _write((db) {
    db.execute('DELETE FROM conversations');
    db.execute('DELETE FROM messages');
    db.execute('DELETE FROM drafts');
    db.execute('DELETE FROM meta WHERE key = ?', [_metaSyncedAtKey]);
    if (onlyGrantUuid != null && onlyGrantUuid.isNotEmpty) {
      db.execute(
        '''
        UPDATE outbox
        SET state = 'rejected', next_attempt_at = NULL, last_code = ?, last_message = NULL
        WHERE grant_uuid = ? AND state IN ('queued', 'sending', 'failed')
        ''',
        [code, onlyGrantUuid],
      );
    } else {
      db.execute(
        '''
        UPDATE outbox
        SET state = 'rejected', next_attempt_at = NULL, last_code = ?, last_message = NULL
        WHERE state IN ('queued', 'sending', 'failed')
        ''',
        [code],
      );
    }
  });

  /// Wipes every table of this database (used when offline is disabled by admin).
  Future<void> wipeContents() => _write((db) {
    db.execute('DELETE FROM meta');
    db.execute('DELETE FROM conversations');
    db.execute('DELETE FROM messages');
    db.execute('DELETE FROM drafts');
    db.execute('DELETE FROM outbox');
  });

  /// Closes the database, deletes its backing file and optionally removes its wrapped key (used
  /// on sign-out).
  Future<void> wipeAndClose({bool deleteKey = true}) async {
    if (!_closed) {
      try {
        await wipeContents();
      } catch (_) {}
      close();
    }
    await backend.delete(dbName);
    if (deleteKey) {
      await backend.deleteKey(dbName);
    }
  }

  void close() {
    if (_closed) return;
    _closed = true;
    try {
      _db.close();
    } catch (_) {}
  }

  static OutboxItem _outboxFromRow(Row row) {
    final nextRaw = row['next_attempt_at'] as String?;
    return OutboxItem(
      clientMessageId: row['client_message_id'] as String,
      conversationUuid: row['conversation_uuid'] as String,
      kind: row['kind'] as String,
      body: row['body'] as String,
      queuedAt:
          DateTime.tryParse(row['queued_at'] as String)?.toUtc() ??
          DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
      grantUuid: row['grant_uuid'] as String,
      state: parseOutboxState(row['state'] as String?),
      attempts: (row['attempts'] as int?) ?? 0,
      nextAttemptAt: nextRaw == null ? null : DateTime.tryParse(nextRaw)?.toUtc(),
      lastCode: row['last_code'] as String?,
      lastMessage: row['last_message'] as String?,
    );
  }
}

/// The database file opened but the key did not decrypt it.
class _KeyRejectedException implements Exception {
  const _KeyRejectedException();
}
