import 'dart:io';

import 'package:sqlite3/common.dart';
import 'package:sqlite3/sqlite3.dart';

import 'offline_database_name.dart';
import 'offline_storage.dart';

/// In-memory SQLite backend for unit/widget tests and non-web placeholder until native secure
/// storage (C8-C10) plugs into [OfflineStorageBackend].
class MemoryOfflineStorageBackend implements OfflineStorageBackend {
  MemoryOfflineStorageBackend({this._deviceId, this._openFactory});

  final CommonDatabase Function(String dbName)? _openFactory;
  final Map<String, String> _keys = <String, String>{};
  final List<String> flushed = <String>[];
  final List<String> deleted = <String>[];
  String? _deviceId;

  bool hasKey(String dbName) => _keys.containsKey(dbName);

  @override
  bool get supportsEncryption => false;

  @override
  Future<CommonDatabase> open(String dbName) async {
    final factory = _openFactory;
    if (factory != null) return factory(dbName);
    return sqlite3.openInMemory();
  }

  @override
  Future<void> flush(String dbName) async {
    flushed.add(dbName);
  }

  @override
  Future<void> delete(String dbName) async {
    deleted.add(dbName);
  }

  @override
  Future<String?> readKey(String dbName) async => _keys[dbName];

  @override
  Future<void> writeKey(String dbName, String keyHex) async {
    _keys[dbName] = keyHex;
  }

  @override
  Future<void> deleteKey(String dbName) async {
    _keys.remove(dbName);
  }

  @override
  Future<String> getOrCreateDeviceId() async =>
      _deviceId ??= generateRandomHex(16);

  String? _hint;

  @override
  Future<String?> readSessionHint() async => _hint;

  @override
  Future<void> writeSessionHint(String json) async {
    _hint = json;
  }

  @override
  Future<void> deleteSessionHint() async {
    _hint = null;
  }
}

/// File-backed `sqlite3mc` backend under [directory], useful for VM persistence/encryption tests
/// and as the base for native targets (C8-C10) once paired with OS secure storage.
class FileOfflineStorageBackend implements OfflineStorageBackend {
  FileOfflineStorageBackend(this.directory, {this._deviceId});

  final Directory directory;
  final Map<String, String> _keys = <String, String>{};
  final List<String> flushed = <String>[];
  final List<String> deleted = <String>[];
  String? _deviceId;

  File fileFor(String dbName) => File('${directory.path}/$dbName.db');
  bool hasKey(String dbName) => _keys.containsKey(dbName);

  @override
  bool get supportsEncryption => true;

  @override
  Future<CommonDatabase> open(String dbName) async {
    if (!directory.existsSync()) directory.createSync(recursive: true);
    return sqlite3.open(fileFor(dbName).path);
  }

  @override
  Future<void> flush(String dbName) async {
    flushed.add(dbName);
  }

  @override
  Future<void> delete(String dbName) async {
    deleted.add(dbName);
    final base = fileFor(dbName).path;
    for (final path in [base, '$base-journal', '$base-wal', '$base-shm']) {
      final f = File(path);
      if (f.existsSync()) {
        try {
          f.deleteSync();
        } catch (_) {
          // Best-effort cleanup.
        }
      }
    }
  }

  @override
  Future<String?> readKey(String dbName) async => _keys[dbName];

  @override
  Future<void> writeKey(String dbName, String keyHex) async {
    _keys[dbName] = keyHex;
  }

  @override
  Future<void> deleteKey(String dbName) async {
    _keys.remove(dbName);
  }

  @override
  Future<String> getOrCreateDeviceId() async =>
      _deviceId ??= generateRandomHex(16);

  String? _hint;

  @override
  Future<String?> readSessionHint() async => _hint;

  @override
  Future<void> writeSessionHint(String json) async {
    _hint = json;
  }

  @override
  Future<void> deleteSessionHint() async {
    _hint = null;
  }
}

OfflineStorageBackend createOfflineStorageBackend() =>
    MemoryOfflineStorageBackend();
