// Browser services (cookie, local storage, navigation, visibility, app badge). Native and test
// builds use the in-memory stub in browser_stub.dart.
export 'browser_stub.dart' if (dart.library.js_interop) 'browser_web.dart';
