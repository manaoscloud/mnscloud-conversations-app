// Cross-tab single-writer lock for outbox flushing (`navigator.locks` on web, in-page mutex
// fallback elsewhere).
export 'outbox_lock_stub.dart' if (dart.library.js_interop) 'outbox_lock_web.dart';
