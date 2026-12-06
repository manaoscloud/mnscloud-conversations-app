import 'package:sqlite3/common.dart';

import 'offline_storage.dart';

OfflineStorageBackend createOfflineStorageBackend() =>
    throw UnsupportedError('Offline SQLite storage is not supported on this platform.');

/// Placeholder only for conditional export symmetry (never instantiated on web).
abstract class NativeOfflineStoragePlaceholder implements OfflineStorageBackend {
  @override
  Future<CommonDatabase> open(String dbName);
}
