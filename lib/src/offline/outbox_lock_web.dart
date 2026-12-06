import 'dart:async';
import 'dart:js_interop';

import 'package:web/web.dart' as web;

import 'outbox_lock_stub.dart' as local;

/// Runs [task] while holding the `mnscloud-conversations-outbox-<dbName>` Web Lock so only one
/// tab flushes the outbox at a time. Falls back to an in-page queue when Web Locks is absent.
Future<T> withOutboxLock<T>(String dbName, Future<T> Function() task) {
  final completer = Completer<T>();
  final lockName = 'mnscloud-conversations-outbox-$dbName';
  try {
    web.window.navigator.locks
        .request(
          lockName,
          ((web.Lock? _) => (() async {
            try {
              completer.complete(await task());
            } catch (error, stack) {
              completer.completeError(error, stack);
            }
          })().toJS).toJS,
        )
        .toDart
        .ignore();
  } catch (_) {
    return local.withOutboxLock(dbName, task);
  }
  return completer.future;
}

/// Tests only.
void resetOutboxLocks() => local.resetOutboxLocks();
