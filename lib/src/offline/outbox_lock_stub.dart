import 'dart:async';

final Map<String, Future<void>> _tails = <String, Future<void>>{};

/// Serializes [task] per [dbName] in-process (fallback for native, tests and browsers without
/// Web Locks).
Future<T> withOutboxLock<T>(String dbName, Future<T> Function() task) async {
  final key = 'mnscloud-conversations-outbox-$dbName';
  final previous = _tails[key] ?? Future<void>.value();
  final gate = Completer<void>();
  _tails[key] = gate.future;
  try {
    await previous;
    return await task();
  } finally {
    gate.complete();
    if (identical(_tails[key], gate.future)) {
      _tails.remove(key);
    }
  }
}

/// Tests only.
void resetOutboxLocks() => _tails.clear();
