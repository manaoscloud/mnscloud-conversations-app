import 'package:sqlite3/common.dart';

import 'offline_storage_stub.dart'
    if (dart.library.ffi) 'offline_storage_io.dart'
    if (dart.library.js_interop) 'offline_storage_web.dart' as platform;

/// Platform abstraction for the encrypted offline SQLite database and its key store.
///
/// Web uses `sqlite3mc.wasm` over `IndexedDbFileSystem` (`multipleciphers-<vfs>`) and a
/// non-extractable WebCrypto AES-GCM wrapping key in IndexedDB. Native targets (C8-C10) can plug
/// platform secure storage (Keychain / Keystore / DPAPI / libsecret) and native file paths behind
/// this same interface.
abstract interface class OfflineStorageBackend {
  /// Whether this backend opens persistent files that support `PRAGMA key` (`sqlite3mc` refuses
  /// `PRAGMA key` on `:memory:` databases).
  bool get supportsEncryption;

  Future<CommonDatabase> open(String dbName);
  Future<void> flush(String dbName);
  Future<void> delete(String dbName);

  Future<String?> readKey(String dbName);
  Future<void> writeKey(String dbName, String keyHex);
  Future<void> deleteKey(String dbName);

  /// 32 lowercase hex device install id stored alongside wrapped keys (never `localStorage`).
  Future<String> getOrCreateDeviceId();

  /// Minimal last-session hint (JSON, see `SessionHint`) stored beside the wrapped key.
  Future<String?> readSessionHint();
  Future<void> writeSessionHint(String json);
  Future<void> deleteSessionHint();
}

/// Default backend for the running platform.
OfflineStorageBackend defaultOfflineStorageBackend() =>
    platform.createOfflineStorageBackend();
