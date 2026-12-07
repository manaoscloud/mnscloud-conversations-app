/// Native/test fallback: no cross-tab contention, ownership is always granted.
///
/// Returns the release callback, or `null` when another context already owns [dbName].
Future<void Function()?> acquireExclusiveDbLock(String dbName) async => () {};
