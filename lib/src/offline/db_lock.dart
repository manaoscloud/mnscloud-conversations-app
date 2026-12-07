// Cross-tab exclusive ownership of one offline database (`navigator.locks` on web).
//
// sqlite3's `IndexedDbFileSystem` keeps a per-page in-memory copy of the file, so two tabs on the
// same database would overwrite each other. Only the tab holding this lock opens the database;
// the others run online-only.
export 'db_lock_stub.dart' if (dart.library.js_interop) 'db_lock_web.dart';
