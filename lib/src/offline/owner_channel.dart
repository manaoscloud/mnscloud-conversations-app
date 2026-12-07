// Same-origin messaging between tabs of one offline database (`BroadcastChannel` on web).
// The tab owning the database lock answers sign-out requests of tabs that do not own it.
export 'owner_channel_stub.dart' if (dart.library.js_interop) 'owner_channel_web.dart';
