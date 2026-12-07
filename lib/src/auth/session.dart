import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show Locale;

import '../core/api_client.dart';
import '../core/browser.dart' as browser;
import '../core/ids.dart';
import '../app/app_locale.dart';
import '../notifications/deep_link.dart';
import '../offline/db_lock.dart';
import '../offline/offline_database.dart';
import '../offline/offline_database_name.dart';
import '../offline/offline_storage.dart';
import 'session_hint.dart';

/// Key of the App's own selected environment: read as the first default, never written here.
const appEnvironmentKey = 'mc_current_env';

/// Key of this client's choice, per user (only the environment UUID is stored).
String environmentKeyFor(String userUuid) =>
    'mnscloud_conversations_env:${userUuid.toLowerCase()}';

class SessionUser {
  const SessionUser({
    required this.uuid,
    required this.email,
    required this.firstName,
    required this.lastName,
  });

  final String uuid;
  final String email;
  final String firstName;
  final String lastName;

  String get displayName {
    final name = '$firstName $lastName'.trim();
    return name.isEmpty ? email : name;
  }

  String get initials {
    final parts = displayName.split(RegExp(r'\s+')).where((p) => p.isNotEmpty);
    final letters = parts.take(2).map((p) => p[0].toUpperCase()).join();
    return letters.isEmpty ? '?' : letters;
  }

  /// `user/profile` answer: `{ data: { UserUUID, Email, FirstName, LastName } }`.
  static SessionUser? fromProfile(dynamic body) {
    final data = body is Map ? body['data'] : null;
    if (data is! Map) return null;
    final uuid = data['UserUUID']?.toString();
    if (uuid == null || uuid.isEmpty) return null;
    return SessionUser(
      uuid: uuid,
      email: data['Email']?.toString() ?? '',
      firstName: data['FirstName']?.toString() ?? '',
      lastName: data['LastName']?.toString() ?? '',
    );
  }
}

class EnvironmentAccess {
  const EnvironmentAccess({
    required this.uuid,
    required this.name,
    this.isDefault = false,
    this.taxId,
  });

  final String uuid;
  final String name;
  final bool isDefault;
  final String? taxId;

  /// `user/access` answer: `{ data: { access: [{ EnvironmentUUID, EnvironmentName, ... }] } }`.
  static List<EnvironmentAccess> listFrom(dynamic body) {
    final data = body is Map ? body['data'] : null;
    final access = data is Map ? data['access'] : null;
    if (access is! List) return const [];
    final result = <EnvironmentAccess>[];
    for (final item in access) {
      if (item is! Map) continue;
      final uuid = normalizeUuid(item['EnvironmentUUID']?.toString());
      if (uuid == null) continue;
      result.add(
        EnvironmentAccess(
          uuid: uuid,
          name: item['EnvironmentName']?.toString() ?? '',
          isDefault: (num.tryParse('${item['IsDefault'] ?? 0}') ?? 0) == 1,
          taxId: item['TaxIdDisplay']?.toString(),
        ),
      );
    }
    return result;
  }
}

/// Which environment opens first: the one a notification asked for (when the user has access),
/// then the one chosen here for this user, then the App's, then the default of the user, then the
/// first.
EnvironmentAccess? pickEnvironment(
  List<EnvironmentAccess> access, {
  String? requested,
  String? remembered,
  String? appChoice,
}) {
  EnvironmentAccess? byUuid(String? uuid) {
    final normalized = normalizeUuid(uuid);
    if (normalized == null) return null;
    for (final item in access) {
      if (item.uuid == normalized) return item;
    }
    return null;
  }

  return byUuid(requested) ??
      byUuid(remembered) ??
      byUuid(appChoice) ??
      access.where((item) => item.isDefault).firstOrNull ??
      access.firstOrNull;
}

enum SessionStatus { loading, ready, signedOut, failed }

/// Session of the App cookie: who is signed in and which environment is selected.
///
/// When the session check cannot reach the server it retries by itself (the browser `online`
/// event, page visibility and a backed-off timer: 15 s, 30 s, 60 s, ...). If a last-session hint
/// exists whose encrypted database and unexpired local grant are present, it boots an *offline
/// session* ([offlineBoot]) so the inbox shows the cache and the queue; the next successful check
/// either continues seamlessly (same user) or sends the browser to the sign-in (other user, 401),
/// never wiping the database.
class SessionController extends ChangeNotifier {
  SessionController(
    this.api, {
    DeepLink? deepLink,
    OfflineStorageBackend? offlineBackend,
    Future<void Function()?> Function(String dbName)? acquireDbLock,
    void Function() Function(void Function(bool online))? listenOnline,
    void Function() Function(void Function(bool visible))? listenVisibility,
    DateTime Function()? now,
    this.retryBase = const Duration(seconds: 15),
    this.retryMax = const Duration(seconds: 60),
  }) : _deepLink = deepLink,
       _backend = offlineBackend,
       _acquireDbLock = acquireDbLock ?? acquireExclusiveDbLock,
       _listenOnline = listenOnline ?? browser.listenOnline,
       _listenVisibility = listenVisibility ?? browser.listenVisibility,
       _now = now ?? (() => DateTime.now().toUtc()) {
    // A 401 sends the user to sign-in and back to the notification target.
    api.returnPath = deepLink?.path;
    // Any 401 ends the hint: the session it described is gone.
    api.onUnauthorized = _dropHint;
  }

  /// SHA-256 (hex) of the current CSRF cookie, or `''` when there is none.
  String _csrfHash() {
    final token = api.csrfToken;
    if (token == null || token.isEmpty) return '';
    return sha256.convert(utf8.encode(token)).toString();
  }

  Future<void> _dropHint() async {
    try {
      await _storage.deleteSessionHint().timeout(const Duration(seconds: 1));
    } catch (_) {}
  }

  final ApiClient api;
  final Duration retryBase;
  final Duration retryMax;
  DeepLink? _deepLink;
  final OfflineStorageBackend? _backend;
  final Future<void Function()?> Function(String dbName) _acquireDbLock;
  final void Function() Function(void Function(bool online)) _listenOnline;
  final void Function() Function(void Function(bool visible)) _listenVisibility;
  final DateTime Function() _now;

  SessionStatus _status = SessionStatus.loading;
  SessionUser? _user;
  List<EnvironmentAccess> _environments = const [];
  EnvironmentAccess? _environment;
  bool _offlineBoot = false;
  bool _starting = false;
  bool _disposed = false;
  Timer? _retryTimer;
  int _retryAttempt = 0;
  void Function()? _stopOnline;
  void Function()? _stopVisibility;

  OfflineStorageBackend get _storage =>
      _backend ?? (_defaultBackend ??= defaultOfflineStorageBackend());
  static OfflineStorageBackend? _defaultBackend;

  SessionStatus get status => _status;
  SessionUser? get user => _user;
  List<EnvironmentAccess> get environments => _environments;
  EnvironmentAccess? get environment => _environment;

  /// True while the session was rebuilt from the last-session hint (the server was unreachable):
  /// the profile is partial and every online-only feature stays disabled.
  bool get offlineBoot => _offlineBoot;

  /// The notification target still waiting to be opened (null once taken or when it names an
  /// environment the user cannot access).
  DeepLink? get deepLink => _deepLink;

  /// Hands the notification target over exactly once; a later 401 returns to the client root.
  DeepLink? takeDeepLink() {
    final link = _deepLink;
    _deepLink = null;
    api.returnPath = null;
    return link;
  }

  /// True when the user can choose between environments.
  bool get canSwitchEnvironment => _environments.length > 1;

  /// Checks the session with the App's own endpoint (`user/profile`), then loads the
  /// environments (`user/access`). A 401 sends the browser to the App sign-in.
  Future<void> start() async {
    if (_starting || _disposed) return;
    _starting = true;
    // An offline session stays on screen while the check is retried.
    if (!_offlineBoot) {
      _status = SessionStatus.loading;
      notifyListeners();
    }
    try {
      final profile = await api.get('user/profile');
      final user = SessionUser.fromProfile(profile);
      if (user == null) throw const ApiException(0, code: 'PROFILE_INVALID');
      final access = EnvironmentAccess.listFrom(await api.get('user/access'));
      if (_offlineBoot && _user != null && _user!.uuid != user.uuid) {
        // Another user signed in meanwhile: close without wiping, show the normal sign-in.
        _offlineBoot = false;
        _user = null;
        _environment = null;
        _status = SessionStatus.signedOut;
        _disarmRetry();
        api.goToSignIn();
        notifyListeners();
        return;
      }
      _user = user;
      _environments = access;
      final requested = _deepLink?.environmentUuid;
      if (requested != null && !access.any((e) => e.uuid == requested)) {
        // A conversation of an environment this user cannot reach is never opened.
        takeDeepLink();
      }
      _environment = pickEnvironment(
        access,
        requested: requested,
        remembered: browser.readLocal(environmentKeyFor(user.uuid)),
        appChoice: browser.readLocal(appEnvironmentKey),
      );
      api.environmentUuid = _environment?.uuid;
      _offlineBoot = false;
      _status = SessionStatus.ready;
      _disarmRetry();
      await _writeHint();
    } on ApiException catch (error) {
      if (error.isUnauthorized) {
        _offlineBoot = false;
        _status = SessionStatus.signedOut;
        _disarmRetry();
        await _dropHint();
      } else if (_offlineBoot && error.status == 403) {
        // No longer allowed: end the offline session (database closed, never wiped).
        _offlineBoot = false;
        _user = null;
        _environment = null;
        _status = SessionStatus.signedOut;
        _disarmRetry();
        await _dropHint();
        api.goToSignIn();
      } else if (error.isNetwork || error.isUnavailable || _offlineBoot) {
        // While offline-booted a 5xx/408/429 (or anything but 401/403) keeps the offline shell.
        if (!_offlineBoot && await _bootOffline()) {
          _status = SessionStatus.ready;
        } else if (!_offlineBoot) {
          _status = SessionStatus.failed;
        }
        _armRetry();
      } else {
        _status = SessionStatus.failed;
      }
    } finally {
      _starting = false;
    }
    notifyListeners();
  }

  // ---- Automatic retry ----------------------------------------------------------------------

  void _armRetry() {
    if (_disposed) return;
    _stopOnline ??= _listenOnline((online) {
      if (online) unawaited(_retryNow());
    });
    _stopVisibility ??= _listenVisibility((visible) {
      if (visible) unawaited(_retryNow());
    });
    _retryTimer?.cancel();
    final factor = 1 << (_retryAttempt > 4 ? 4 : _retryAttempt);
    var delay = retryBase * factor;
    if (delay > retryMax) delay = retryMax;
    _retryAttempt++;
    _retryTimer = Timer(delay, () => unawaited(_retryNow()));
  }

  void _disarmRetry() {
    _releaseBootLock();
    _retryTimer?.cancel();
    _retryTimer = null;
    _retryAttempt = 0;
    _stopOnline?.call();
    _stopOnline = null;
    _stopVisibility?.call();
    _stopVisibility = null;
  }

  Future<void> _retryNow() async {
    if (_disposed || _starting) return;
    if (_status != SessionStatus.failed && !_offlineBoot) return;
    await start();
  }

  // ---- Offline boot from the last-session hint ----------------------------------------------

  Future<void> _writeHint() async {
    final user = _user;
    final env = _environment;
    if (user == null || env == null) return;
    try {
      await _storage.writeSessionHint(
        SessionHint(
          userUuid: user.uuid,
          environmentUuid: env.uuid,
          displayName: user.displayName,
          environmentName: env.name,
          locale: appLocale.value?.languageCode ?? browser.language(),
          csrfHash: _csrfHash(),
        ).toJsonString(),
      );
    } catch (_) {
      // Best effort: without a hint a reload offline shows the error screen.
    }
  }

  /// Rebuilds a minimal session from the hint when its database and an unexpired local grant
  /// exist. Opening the database follows the Web Lock ownership rules: no lock, no offline boot.
  Future<bool> _bootOffline() async {
    try {
      final hint = SessionHint.parse(await _storage.readSessionHint());
      if (hint == null) return false;
      // The hint is honoured only in the browser session that wrote it: the CSRF cookie must
      // exist now and hash to the stored value (a new sign-in or a sign-out changes it).
      final current = _csrfHash();
      if (current.isEmpty || hint.csrfHash.isEmpty || current != hint.csrfHash) {
        return false;
      }
      final dbName = offlineDatabaseName(hint.userUuid, hint.environmentUuid);
      final release = await _acquireDbLock(dbName);
      if (release == null) return false;
      var keep = false;
      try {
        final db = await OfflineDatabase.open(
          userUuid: hint.userUuid,
          environmentUuid: hint.environmentUuid,
          backend: _storage,
        );
        try {
          final grant = db.readMeta().grant;
          if (grant == null || !grant.isActive || grant.isExpiredAt(_now())) {
            return false;
          }
        } finally {
          db.close();
        }
        // The lock is NOT released here: releasing is asynchronous in the browser, so the shell
        // controller's own (non-waiting) request right after would be refused and the offline
        // inbox would run without its database. It is handed over through [takeBootLock].
        keep = true;
        _bootLock = (dbName: dbName, release: release);
      } finally {
        if (!keep) release();
      }
      final envUuid = normalizeUuid(hint.environmentUuid) ?? hint.environmentUuid;
      _user = SessionUser(
        uuid: hint.userUuid,
        email: '',
        firstName: hint.displayName,
        lastName: '',
      );
      _environment = EnvironmentAccess(
        uuid: envUuid,
        name: hint.environmentName,
        isDefault: true,
      );
      _environments = [_environment!];
      api.environmentUuid = envUuid;
      if (appLocale.value == null &&
          supportedLanguageCodes.contains(hint.locale)) {
        appLocale.value = Locale(hint.locale);
      }
      _offlineBoot = true;
      return true;
    } catch (_) {
      _releaseBootLock();
      return false;
    }
  }

  ({String dbName, void Function() release})? _bootLock;

  /// Hands the database lock taken by the offline boot over to the shell's offline controller
  /// (once, for the same database). Without a taker the lock is released when the offline boot
  /// ends.
  void Function()? takeBootLock(String dbName) {
    final held = _bootLock;
    if (held == null || held.dbName != dbName) return null;
    _bootLock = null;
    return held.release;
  }

  void _releaseBootLock() {
    final held = _bootLock;
    _bootLock = null;
    held?.release();
  }

  void selectEnvironment(EnvironmentAccess environment) {
    final user = _user;
    if (user == null || environment.uuid == _environment?.uuid) return;
    browser.writeLocal(environmentKeyFor(user.uuid), environment.uuid);
    _environment = environment;
    api.environmentUuid = environment.uuid;
    if (!_offlineBoot) unawaited(_writeHint());
    notifyListeners();
  }

  Future<void> signOut() async {
    try {
      await _storage.deleteSessionHint();
    } catch (_) {}
    await api.signOut();
  }

  @override
  void dispose() {
    _disposed = true;
    _disarmRetry();
    super.dispose();
  }
}
