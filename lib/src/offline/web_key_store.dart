import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:typed_data';

import 'offline_database_name.dart';

/// IndexedDB-backed key store for the web offline database (pattern of PhoneWeb `WebCipher`).
///
/// - The wrapping key is a **non-extractable** WebCrypto AES-GCM-256 key kept in IndexedDB
///   (`mnscloud_conversations_keys` / `keys`).
/// - Each per-(user, environment) 32-byte database key is stored in the `entries` store of the
///   same IndexedDB database wrapped with AES-GCM as `<base64url(iv)>.<base64url(ciphertext)>`.
/// - The 32-hex device install id lives in the same `entries` store (never in `localStorage`).
///
/// Security boundary: this protects database keys and pages against disk copies and casual
/// IndexedDB inspection; it does **not** defend against XSS executing in the page (the edge CSP
/// is the XSS defense).
class WebKeyStore {
  WebKeyStore({this.dbName = defaultDbName});

  static const defaultDbName = 'mnscloud_conversations_keys';
  static const _keysStore = 'keys';
  static const _entriesStore = 'entries';
  static const _wrappingKeyId = 'wrapping-key.v1';
  static const _deviceIdKey = 'device-install-id';

  static final WebKeyStore instance = WebKeyStore();

  final String dbName;

  Future<JSObject?>? _existingKey;
  Future<JSObject?>? _creatingKey;

  Future<String?> readWrappedKey(String databaseName) async {
    try {
      final sealed = await _readEntry('dbkey:$databaseName');
      if (sealed == null) return null;
      return await _decrypt(sealed);
    } catch (_) {
      return null;
    }
  }

  Future<void> writeWrappedKey(String databaseName, String keyHex) async {
    final sealed = await _encrypt(keyHex);
    if (sealed == null) {
      throw StateError('WebCrypto or IndexedDB unavailable for offline key');
    }
    await _putEntry('dbkey:$databaseName', sealed);
  }

  Future<void> deleteWrappedKey(String databaseName) async {
    try {
      await _deleteEntry('dbkey:$databaseName');
    } catch (_) {
      // Best-effort cleanup.
    }
  }

  /// 32 lowercase hex device install id stored in the same IndexedDB store as wrapped keys.
  /// Uses `add` first so two tabs opening simultaneously settle on one id.
  Future<String> getOrCreateDeviceId() async {
    final existing = await _readEntry(_deviceIdKey);
    if (existing != null && RegExp(r'^[0-9a-f]{32}$').hasMatch(existing)) {
      return existing;
    }
    final fresh = generateRandomHex(16);
    try {
      final db = await _openDb();
      if (db == null) return fresh;
      await _request(
        _objectStore(
          db,
          _entriesStore,
          'readwrite',
        ).callMethod<JSObject>('add'.toJS, fresh.toJS, _deviceIdKey.toJS),
      );
      return fresh;
    } catch (_) {
      // Another tab wrote its id first, or storage is read-only.
      return await _readEntry(_deviceIdKey) ?? fresh;
    }
  }

  Future<String?> _encrypt(String plain) async {
    final key = await _wrappingKey(create: true);
    if (key == null) return null;
    final iv = _randomBytes(12);
    final encrypted = await _subtle('encrypt', [
      _gcm(iv),
      key,
      Uint8List.fromList(utf8.encode(plain)).toJS,
    ]);
    final cipher = (encrypted as JSArrayBuffer).toDart.asUint8List();
    return '${base64Url.encode(iv)}.${base64Url.encode(cipher)}';
  }

  Future<String?> _decrypt(String sealed) async {
    final parts = sealed.split('.');
    if (parts.length != 2) return null;
    try {
      final key = await _wrappingKey(create: false);
      if (key == null) return null;
      final plain = await _subtle('decrypt', [
        _gcm(base64Url.decode(parts[0])),
        key,
        base64Url.decode(parts[1]).toJS,
      ]);
      return utf8.decode((plain as JSArrayBuffer).toDart.asUint8List());
    } catch (_) {
      return null;
    }
  }

  Future<JSObject?> _wrappingKey({required bool create}) async {
    final existing = await (_existingKey ??= _loadWrappingKey());
    if (existing != null || !create) return existing;
    JSObject? key;
    try {
      key = await (_creatingKey ??= _createWrappingKey());
    } catch (_) {
      _creatingKey = null;
      rethrow;
    }
    if (key == null) {
      _creatingKey = null;
    } else {
      _existingKey = Future.value(key);
    }
    return key;
  }

  Future<JSObject?> _loadWrappingKey() async {
    try {
      final db = await _openDb();
      if (db == null) return null;
      final found = await _request(
        _objectStore(
          db,
          _keysStore,
          'readonly',
        ).callMethod<JSObject>('get'.toJS, _wrappingKeyId.toJS),
      );
      return found != null && found.isA<JSObject>() ? found as JSObject : null;
    } catch (_) {
      return null;
    }
  }

  Future<JSObject?> _createWrappingKey() async {
    final db = await _openDb();
    if (db == null) return null;
    final algorithm = JSObject();
    algorithm['name'] = 'AES-GCM'.toJS;
    algorithm['length'] = 256.toJS;
    final key =
        await _subtle('generateKey', [
              algorithm,
              false.toJS, // non-extractable
              <JSString>['encrypt'.toJS, 'decrypt'.toJS].toJS,
            ])
            as JSObject;
    try {
      await _request(
        _objectStore(
          db,
          _keysStore,
          'readwrite',
        ).callMethod<JSObject>('add'.toJS, key, _wrappingKeyId.toJS),
      );
      return key;
    } catch (_) {
      // Another tab stored its wrapping key first.
      return _loadWrappingKey();
    }
  }

  Future<String?> _readEntry(String key) async {
    try {
      final db = await _openDb();
      if (db == null) return null;
      final found = await _request(
        _objectStore(
          db,
          _entriesStore,
          'readonly',
        ).callMethod<JSObject>('get'.toJS, key.toJS),
      );
      if (found != null && found.isA<JSString>()) {
        return (found as JSString).toDart;
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  Future<void> _putEntry(String key, String value) async {
    final db = await _openDb();
    if (db == null) {
      throw StateError('IndexedDB unavailable');
    }
    await _request(
      _objectStore(
        db,
        _entriesStore,
        'readwrite',
      ).callMethod<JSObject>('put'.toJS, value.toJS, key.toJS),
    );
  }

  Future<void> _deleteEntry(String key) async {
    final db = await _openDb();
    if (db == null) return;
    await _request(
      _objectStore(
        db,
        _entriesStore,
        'readwrite',
      ).callMethod<JSObject>('delete'.toJS, key.toJS),
    );
  }

  JSObject _gcm(List<int> iv) {
    final params = JSObject();
    params['name'] = 'AES-GCM'.toJS;
    params['iv'] = Uint8List.fromList(iv).toJS;
    return params;
  }

  Uint8List _randomBytes(int length) {
    final bytes = Uint8List(length);
    final array = bytes.toJS;
    (globalContext['crypto'] as JSObject).callMethod(
      'getRandomValues'.toJS,
      array,
    );
    return array.toDart;
  }

  Future<JSAny?> _subtle(String method, List<JSAny?> args) {
    final subtle = (globalContext['crypto'] as JSObject)['subtle'] as JSObject;
    return (subtle.callMethodVarArgs<JSPromise<JSAny?>>(
      method.toJS,
      args,
    )).toDart;
  }

  JSObject _objectStore(JSObject db, String storeName, String mode) {
    final tx = db.callMethod<JSObject>(
      'transaction'.toJS,
      storeName.toJS,
      mode.toJS,
    );
    return tx.callMethod<JSObject>('objectStore'.toJS, storeName.toJS);
  }

  Future<JSObject?> _openDb() async {
    try {
      final factory = globalContext['indexedDB'];
      if (factory == null || !factory.isA<JSObject>()) return null;
      final request = (factory as JSObject).callMethod<JSObject>(
        'open'.toJS,
        dbName.toJS,
        1.toJS,
      );
      request['onupgradeneeded'] = ((JSAny _) {
        final db = request['result'] as JSObject;
        final names = db['objectStoreNames'] as JSObject;
        if (!(names.callMethod<JSBoolean>('contains'.toJS, _keysStore.toJS))
            .toDart) {
          db.callMethod('createObjectStore'.toJS, _keysStore.toJS);
        }
        if (!(names.callMethod<JSBoolean>('contains'.toJS, _entriesStore.toJS))
            .toDart) {
          db.callMethod('createObjectStore'.toJS, _entriesStore.toJS);
        }
      }).toJS;
      final db = await _request(request);
      return db != null && db.isA<JSObject>() ? db as JSObject : null;
    } catch (_) {
      return null;
    }
  }

  Future<JSAny?> _request(JSObject request) {
    final completer = Completer<JSAny?>();
    request['onsuccess'] = ((JSAny _) {
      if (!completer.isCompleted) completer.complete(request['result']);
    }).toJS;
    request['onerror'] = ((JSAny event) {
      if (event.isA<JSObject>()) {
        (event as JSObject).callMethod('preventDefault'.toJS);
      }
      if (!completer.isCompleted) {
        completer.completeError(StateError('IndexedDB request failed'));
      }
    }).toJS;
    return completer.future;
  }
}
