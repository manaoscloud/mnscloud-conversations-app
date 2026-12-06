import 'dart:async';
import 'dart:js_interop';

import 'package:web/web.dart' as web;

/// Requests the exclusive Web Lock `mnscloud-conversations-db-<dbName>` without waiting
/// (`ifAvailable`) and holds it with a never-resolving promise until the returned callback runs
/// (or the page goes away). Returns `null` when another tab or window owns it. Browsers without
/// Web Locks keep the previous single-tab behaviour (granted).
Future<void Function()?> acquireExclusiveDbLock(String dbName) {
  final granted = Completer<void Function()?>();
  final held = Completer<void>();
  try {
    final options = web.LockOptions(mode: 'exclusive', ifAvailable: true);
    web.window.navigator.locks
        .request(
          'mnscloud-conversations-db-$dbName',
          options,
          ((web.Lock? lock) {
            if (lock == null) {
              if (!granted.isCompleted) granted.complete(null);
              return Future<void>.value().toJS;
            }
            if (!granted.isCompleted) {
              granted.complete(() {
                if (!held.isCompleted) held.complete();
              });
            }
            return held.future.toJS;
          }).toJS,
        )
        .toDart
        .then<void>((_) {}, onError: (_) {
          if (!granted.isCompleted) granted.complete(() {});
        });
  } catch (_) {
    if (!granted.isCompleted) granted.complete(() {});
  }
  return granted.future;
}
