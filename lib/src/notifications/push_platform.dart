import '../core/browser.dart' as browser;
import '../pwa/pwa.dart';

/// What the browser can do about Web Push (the runtime-kit PWA bridge `window.mnscloudPwa`),
/// replaceable in tests.
abstract class PushPlatform {
  /// unsupported | default | granted | denied.
  String permission();

  /// [PwaInstallState.ios] means iOS/iPadOS outside the Home Screen app: Web Push needs the
  /// installed app there.
  PwaInstallState installState();

  /// Asks permission (call it from a tap) and resolves the `PushSubscription` JSON, or null.
  Future<String?> subscribe(String publicKey);

  /// The `PushSubscription` JSON of this browser, or null.
  Future<String?> current();

  /// Unsubscribes this browser.
  Future<void> unsubscribe();

  /// `navigator.userAgent`, to name the device.
  String userAgent();
}

class BrowserPushPlatform implements PushPlatform {
  const BrowserPushPlatform();

  @override
  String permission() => pwaPushPermission();

  @override
  PwaInstallState installState() => pwaInstallState();

  @override
  Future<String?> subscribe(String publicKey) => pwaSubscribePush(publicKey);

  @override
  Future<String?> current() => pwaCurrentPush();

  @override
  Future<void> unsubscribe() async {
    await pwaUnsubscribePush();
  }

  @override
  String userAgent() => browser.userAgent();
}

/// Platform and label of a device from its user agent: `("windows", "Chrome · Windows")`. The
/// platform is one of web, android, ios, windows, macos, linux.
({String platform, String label}) describeDevice(String userAgent) {
  final ua = userAgent;
  final String? os;
  final String platform;
  if (RegExp(r'iPhone|iPad|iPod').hasMatch(ua)) {
    platform = 'ios';
    os = 'iOS';
  } else if (ua.contains('Android')) {
    platform = 'android';
    os = 'Android';
  } else if (ua.contains('Windows')) {
    platform = 'windows';
    os = 'Windows';
  } else if (ua.contains('Mac OS X') || ua.contains('Macintosh')) {
    platform = 'macos';
    os = 'macOS';
  } else if (ua.contains('Linux') || ua.contains('X11')) {
    platform = 'linux';
    os = 'Linux';
  } else {
    platform = 'web';
    os = null;
  }
  final String? browserName;
  if (ua.contains('Edg/') || ua.contains('EdgA/') || ua.contains('EdgiOS/')) {
    browserName = 'Edge';
  } else if (ua.contains('OPR/') || ua.contains('Opera')) {
    browserName = 'Opera';
  } else if (ua.contains('Firefox/') || ua.contains('FxiOS/')) {
    browserName = 'Firefox';
  } else if (ua.contains('Chrome/') || ua.contains('CriOS/')) {
    browserName = 'Chrome';
  } else if (ua.contains('Safari/')) {
    browserName = 'Safari';
  } else {
    browserName = null;
  }
  final parts = [?browserName, ?os];
  return (platform: platform, label: parts.isEmpty ? 'Web' : parts.join(' · '));
}
