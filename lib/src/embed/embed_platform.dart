// Browser plumbing of the embed bridge. Native and test builds have no transport (inert bridge).
export 'embed_platform_stub.dart'
    if (dart.library.js_interop) 'embed_platform_web.dart';
