import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../core/api_client.dart';
import '../pwa/pwa.dart';
import 'notifications_api.dart';
import 'push_platform.dart';

/// Where the notification onboarding of this browser stands.
enum NotificationStatus {
  /// Checking the browser and the server.
  loading,

  /// The browser has no Web Push (or this is not the web build).
  unsupported,

  /// iOS/iPadOS outside the Home Screen app: install it first (Web Push only works there).
  needsInstall,

  /// The user blocked notifications in the browser: they must re-enable them there.
  denied,

  /// Supported and allowed to ask; no subscription of this browser is registered.
  off,

  /// A tap is being processed (permission, subscription, registration).
  enabling,

  /// This browser is subscribed and registered for the selected environment.
  active,
}

/// What went wrong, for the UI to word (pt-BR, en, es).
enum NotificationProblem {
  loadFailed,
  enableFailed,
  disableFailed,
  revokeFailed,
  preferencesFailed,

  /// 403 `NOTIFICATION_DEVICE_REVOKED_BY_ADMIN`: an administrator disconnected this device. Not retried.
  deviceRevokedByAdmin,

  /// 409 `NOTIFICATION_DEVICE_LIMIT`: the user has the maximum number of devices.
  deviceLimit,
}

/// State machine of the notification onboarding, the devices list and the preferences.
///
/// Permission is requested only from [enable] (a user gesture). The platform public key is
/// fetched ahead of the tap, because Safari wants the permission prompt inside the gesture: no
/// network wait may sit between the tap and the prompt.
class NotificationsController extends ChangeNotifier {
  NotificationsController({
    required this.api,
    PushPlatform? push,
    this.locale = 'pt',
  }) : push = push ?? const BrowserPushPlatform();

  final NotificationsApi api;
  final PushPlatform push;

  /// Language of the generic notification texts (`pt`, `en`, `es`, or a browser tag); sent to the
  /// API as `pt-BR`, `en-US` or `es-ES`.
  final String locale;

  NotificationStatus _status = NotificationStatus.loading;
  NotificationProblem? _problem;
  List<NotificationDevice> _devices = const [];
  String? _currentDeviceUuid;
  NotificationPreferences? _preferences;
  String? _publicKey;
  bool _savingPreferences = false;
  bool _disposed = false;

  NotificationStatus get status => _status;
  NotificationProblem? get problem => _problem;
  List<NotificationDevice> get devices => _devices;

  /// The device of this browser, once registered in this session.
  String? get currentDeviceUuid => _currentDeviceUuid;

  /// Null until the preferences are loaded.
  NotificationPreferences? get preferences => _preferences;
  bool get savingPreferences => _savingPreferences;

  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  void _fail(NotificationProblem problem, [NotificationStatus? status]) {
    _problem = problem;
    if (status != null) _status = status;
    notifyListeners();
  }

  void clearProblem() {
    if (_problem == null) return;
    _problem = null;
    notifyListeners();
  }

  /// Reads the browser state and the server (devices, preferences). When the browser already
  /// allows notifications and holds a subscription, it is registered again: that refreshes the
  /// endpoint (browsers rotate it) and tells the list which device is this one.
  Future<void> load() async {
    _problem = null;
    _status = NotificationStatus.loading;
    notifyListeners();
    final state = _browserState();
    // Preferences and devices belong to the user, whatever this browser supports.
    await Future.wait([_loadPreferences(), _loadDevices()]);
    if (_disposed) return;
    if (state != null) {
      _status = state;
      notifyListeners();
      return;
    }
    final subscription = await push.current();
    if (_disposed) return;
    if (push.permission() == 'granted' && subscription != null) {
      try {
        await _register(subscription);
        await _loadDevices();
        _status = NotificationStatus.active;
        notifyListeners();
        return;
      } on ApiException catch (error) {
        if (error.isUnauthorized) return;
        final problem = _registrationProblem(error);
        _problem = problem == NotificationProblem.enableFailed
            ? NotificationProblem.loadFailed
            : problem;
        // The browser subscription is shared by every user registered on this browser: it is
        // never dropped because of an API error. An admin revoke only stops here.
      }
    }
    _status = NotificationStatus.off;
    notifyListeners();
    await _prefetchKey();
  }

  /// The status the browser alone decides, or null when the user may be asked.
  NotificationStatus? _browserState() {
    // iOS exposes no PushManager in a Safari tab: say "install first" before "unsupported".
    if (push.installState() == PwaInstallState.ios) {
      return NotificationStatus.needsInstall;
    }
    return switch (push.permission()) {
      'unsupported' => NotificationStatus.unsupported,
      'denied' => NotificationStatus.denied,
      _ => null,
    };
  }

  Future<void> _prefetchKey() async {
    if (_publicKey != null) return;
    try {
      _publicKey = await api.publicKey();
    } on ApiException {
      // enable() asks again.
    }
  }

  Future<void> _loadDevices() async {
    try {
      _devices = await api.devices();
    } on ApiException {
      _problem = NotificationProblem.loadFailed;
    }
  }

  Future<void> _loadPreferences() async {
    try {
      _preferences = await api.preferences();
    } on ApiException {
      _problem = NotificationProblem.loadFailed;
    }
  }

  /// "Ativar notificações": permission, subscription, registration. Call it from the tap.
  Future<void> enable() async {
    if (_status != NotificationStatus.off) return;
    _problem = null;
    _status = NotificationStatus.enabling;
    notifyListeners();
    // No awaited call before subscribe() when the key is already here: the user gesture is alive.
    var key = _publicKey;
    final subscribing = key == null ? null : push.subscribe(key);
    try {
      key ??= _publicKey = await api.publicKey();
      if (key == null || key.isEmpty) {
        return _fail(NotificationProblem.enableFailed, NotificationStatus.off);
      }
      final subscription = await (subscribing ?? push.subscribe(key));
      if (_disposed) return;
      if (subscription == null) {
        final denied = push.permission() == 'denied';
        return _fail(
          NotificationProblem.enableFailed,
          denied ? NotificationStatus.denied : NotificationStatus.off,
        );
      }
      await _register(subscription);
      await _loadDevices();
      _status = NotificationStatus.active;
      notifyListeners();
    } on ApiException catch (error) {
      if (error.isUnauthorized) return;
      // The browser subscription is shared by every user of this browser: keep it, the user
      // can retry.
      _fail(_registrationProblem(error), NotificationStatus.off);
    }
  }

  static NotificationProblem _registrationProblem(ApiException error) {
    if (error.code == 'NOTIFICATION_DEVICE_REVOKED_BY_ADMIN') {
      return NotificationProblem.deviceRevokedByAdmin;
    }
    if (error.code == 'NOTIFICATION_DEVICE_LIMIT') {
      return NotificationProblem.deviceLimit;
    }
    return NotificationProblem.enableFailed;
  }

  Future<void> _register(String subscriptionJson) async {
    final registration = registrationFrom(
      subscriptionJson,
      userAgent: push.userAgent(),
      locale: pushLocaleFor(locale),
    );
    if (registration == null) {
      throw const ApiException(0, code: 'SUBSCRIPTION_INVALID');
    }
    _currentDeviceUuid = await api.registerDevice(registration);
  }

  /// "Desativar neste aparelho": revokes this browser's device. The browser is unsubscribed only
  /// when this was the only registration known; otherwise the subscription stays (it is shared).
  Future<void> disable() async {
    if (_status != NotificationStatus.active) return;
    _problem = null;
    final uuid = _currentDeviceUuid;
    try {
      if (uuid != null) await api.revokeDevice(uuid);
    } on ApiException catch (error) {
      // A device already gone on the server is what we want.
      if (error.status != 404) {
        if (error.isUnauthorized) return;
        return _fail(NotificationProblem.disableFailed);
      }
    }
    final onlyRegistration = !_devices.any((device) => device.uuid != uuid);
    if (onlyRegistration) await push.unsubscribe();
    _currentDeviceUuid = null;
    _status = NotificationStatus.off;
    await _loadDevices();
    notifyListeners();
    unawaited(_prefetchKey());
  }

  /// Revokes another (or this) device of the list.
  Future<void> revoke(NotificationDevice device) async {
    if (device.uuid == _currentDeviceUuid) return disable();
    _problem = null;
    try {
      await api.revokeDevice(device.uuid);
    } on ApiException catch (error) {
      if (error.status != 404) {
        if (error.isUnauthorized) return;
        return _fail(NotificationProblem.revokeFailed);
      }
    }
    _devices = [
      for (final item in _devices)
        if (item.uuid != device.uuid) item,
    ];
    notifyListeners();
  }

  /// Applies [update] to the preferences and saves; the previous values return when it fails.
  Future<void> updatePreferences(
    NotificationPreferences Function(NotificationPreferences current) update,
  ) async {
    final current = _preferences;
    if (current == null || _savingPreferences) return;
    final next = update(current);
    if (next == current) return;
    _problem = null;
    _preferences = next;
    _savingPreferences = true;
    notifyListeners();
    try {
      _preferences = await api.savePreferences(next);
    } on ApiException catch (error) {
      _preferences = current;
      if (!error.isUnauthorized) _problem = NotificationProblem.preferencesFailed;
    }
    _savingPreferences = false;
    notifyListeners();
  }
}

/// A [DeviceRegistration] from the `PushSubscription` JSON (`endpoint`, `keys.p256dh`,
/// `keys.auth`); null when it is incomplete. Only https endpoints are accepted.
DeviceRegistration? registrationFrom(
  String subscriptionJson, {
  required String userAgent,
  required String locale,
}) {
  try {
    final decoded = jsonDecode(subscriptionJson);
    if (decoded is! Map) return null;
    final endpoint = decoded['endpoint'];
    final keys = decoded['keys'];
    if (endpoint is! String || keys is! Map) return null;
    final p256dh = keys['p256dh'];
    final auth = keys['auth'];
    if (p256dh is! String || auth is! String) return null;
    if (!endpoint.startsWith('https://') || p256dh.isEmpty || auth.isEmpty) {
      return null;
    }
    final device = describeDevice(userAgent);
    return DeviceRegistration(
      platform: device.platform,
      endpoint: endpoint,
      p256dh: p256dh,
      auth: auth,
      label: device.label,
      locale: locale,
    );
  } on FormatException {
    return null;
  }
}

/// Keeps this browser's registration in step with the signed-in user on a shared browser: a silent
/// refresh at app start (a new user on the same browser takes the endpoint over at once) and the
/// revoke of this browser's device at sign-out. It never asks permission and never unsubscribes.
class BrowserDeviceSync {
  BrowserDeviceSync({required this.api, PushPlatform? push, this.locale = 'pt'})
    : push = push ?? const BrowserPushPlatform();

  final NotificationsApi api;
  final PushPlatform push;

  /// UI language or browser tag, mapped by [pushLocaleFor].
  final String locale;

  String? _deviceUuid;

  /// The device uuid last answered by the API for this browser's subscription.
  String? get deviceUuid => _deviceUuid;

  Future<String?> _register() async {
    if (push.permission() != 'granted') return null;
    final subscription = await push.current();
    if (subscription == null) return null;
    final registration = registrationFrom(
      subscription,
      userAgent: push.userAgent(),
      locale: pushLocaleFor(locale),
    );
    if (registration == null) return null;
    return _deviceUuid = await api.registerDevice(registration);
  }

  /// Registers the current subscription again when permission is granted; errors are ignored.
  Future<void> refresh() async {
    try {
      await _register();
    } on ApiException {
      // Silent: the notifications page shows the state and the problem.
    }
  }

  /// Revokes this browser's device of the current user (the one of the current subscription).
  /// Never throws: leaving must not wait on it. The browser subscription is kept.
  Future<void> revokeForSignOut() async {
    try {
      if (push.permission() != 'granted' || await push.current() == null) return;
      final uuid = _deviceUuid ?? await _register();
      if (uuid != null) await api.revokeDevice(uuid);
    } on ApiException {
      // Already gone, revoked by an administrator or offline: sign-out goes on.
    }
  }
}
