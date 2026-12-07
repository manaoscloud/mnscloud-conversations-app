/// The wrapped database key exists (or storage was expected to answer) but could not be read:
/// an IndexedDB error or a decrypt failure. The offline database must NOT be recreated with a new
/// key in that case (it would destroy cached data and queued messages); the page runs online-only.
class OfflineKeyUnreadableException implements Exception {
  const OfflineKeyUnreadableException([this.reason = 'unreadable']);

  final String reason;

  @override
  String toString() => 'OfflineKeyUnreadableException($reason)';
}
