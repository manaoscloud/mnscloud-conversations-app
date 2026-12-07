import 'package:sqlite3/wasm.dart';

import 'offline_storage.dart';
import 'web_key_store.dart';

/// Web backend backed by `sqlite3mc.wasm` + `IndexedDbFileSystem` (`multipleciphers-<vfs>`)
/// and [WebKeyStore] (AES-GCM key wrapped by a non-extractable WebCrypto key in IndexedDB).
///
/// Each [dbName] registers its `IndexedDbFileSystem` VFS at most once per page (or per instance in
/// tests) and opens `/<dbName>.db` with `vfs: 'multipleciphers-<dbName>'`.
class WebOfflineStorageBackend implements OfflineStorageBackend {
  WebOfflineStorageBackend({Uri? wasmUri, WebKeyStore? keyStore})
    : _wasmUri = wasmUri ?? Uri.base.resolve('sqlite3mc.wasm'),
      _keyStore = keyStore ?? WebKeyStore.instance;

  static final WebOfflineStorageBackend shared = WebOfflineStorageBackend();

  final Uri _wasmUri;
  final WebKeyStore _keyStore;

  Future<WasmSqlite3>? _sqlite;
  final Map<String, Future<IndexedDbFileSystem>> _fileSystems =
      <String, Future<IndexedDbFileSystem>>{};

  Future<WasmSqlite3> _loadSqlite() =>
      _sqlite ??= WasmSqlite3.loadFromUrl(_wasmUri);

  Future<(WasmSqlite3, IndexedDbFileSystem)> _vfsFor(String dbName) async {
    final sqlite = await _loadSqlite();
    final fs = await (_fileSystems[dbName] ??= () async {
      final opened = await IndexedDbFileSystem.open(
        dbName: dbName,
        vfsName: dbName,
        // Nothing reaches IndexedDB until `flush()`: the journal, the pages and the journal
        // delete of one commit then land in ONE IndexedDB transaction (all or nothing), so a
        // reload can never keep a half-written commit (a hot journal that rolls it back).
        writeAutomatically: false,
      );
      sqlite.registerVirtualFileSystem(opened, makeDefault: false);
      return opened;
    }());
    return (sqlite, fs);
  }

  static String _filePath(String dbName) => '/$dbName.db';

  @override
  bool get supportsEncryption => true;

  @override
  Future<CommonDatabase> open(String dbName) async {
    final (sqlite, _) = await _vfsFor(dbName);
    // Only the cipher wrapper encrypts: a plain VFS refuses `PRAGMA key`.
    return sqlite.open(_filePath(dbName), vfs: 'multipleciphers-$dbName');
  }

  @override
  Future<void> flush(String dbName) async {
    final future = _fileSystems[dbName];
    if (future == null) return;
    final fs = await future;
    await fs.flush();
  }

  @override
  Future<void> delete(String dbName) async {
    final (_, fs) = await _vfsFor(dbName);
    final path = _filePath(dbName);
    for (final file in [path, '$path-journal', '$path-wal', '$path-shm']) {
      try {
        fs.xDelete(file, 0);
      } catch (_) {
        // Already absent.
      }
    }
    await fs.flush();
  }

  /// Closes the underlying IndexedDB file system handle for [dbName] (used by Chrome tests to
  /// simulate a fresh page reload before opening a second backend instance).
  Future<void> closeFileSystem(String dbName) async {
    final future = _fileSystems.remove(dbName);
    if (future == null) return;
    final fs = await future;
    await fs.flush();
    await fs.close();
  }

  @override
  Future<String?> readKey(String dbName) => _keyStore.readWrappedKey(dbName);

  @override
  Future<void> writeKey(String dbName, String keyHex) =>
      _keyStore.writeWrappedKey(dbName, keyHex);

  @override
  Future<void> deleteKey(String dbName) => _keyStore.deleteWrappedKey(dbName);

  @override
  Future<String> getOrCreateDeviceId() => _keyStore.getOrCreateDeviceId();

  @override
  Future<String?> readSessionHint() => _keyStore.readSessionHint();

  @override
  Future<void> writeSessionHint(String json) => _keyStore.writeSessionHint(json);

  @override
  Future<void> deleteSessionHint() => _keyStore.deleteSessionHint();
}

OfflineStorageBackend createOfflineStorageBackend() =>
    WebOfflineStorageBackend.shared;
