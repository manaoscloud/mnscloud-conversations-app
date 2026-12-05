import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mnscloud_conversations_app/src/app/app_shell.dart';
import 'package:mnscloud_conversations_app/src/auth/session.dart';
import 'package:mnscloud_conversations_app/src/core/api_client.dart';
import 'package:mnscloud_conversations_app/src/core/browser.dart' as browser;
import 'package:mnscloud_conversations_app/src/notifications/deep_link.dart';
import 'package:mnscloud_conversations_app/src/notifications/notifications_api.dart';
import 'package:mnscloud_conversations_app/src/notifications/notifications_controller.dart';
import 'package:mnscloud_conversations_app/src/notifications/notifications_page.dart';
import 'package:mnscloud_conversations_app/src/notifications/push_platform.dart';
import 'package:mnscloud_conversations_app/src/pwa/pwa.dart';

import 'embed_widget_test.dart' show envA, envB, host, shellBackend, sizeTo;
import 'support/fake_backend.dart';

const convUuid = 'cccccccc-cccc-cccc-cccc-cccccccccccc';
const deviceUuid = 'dddddddd-dddd-dddd-dddd-dddddddddddd';
const otherDeviceUuid = 'eeeeeeee-eeee-eeee-eeee-eeeeeeeeeeee';

const subscriptionJson =
    '{"endpoint":"https://fcm.googleapis.com/fcm/send/abc","expirationTime":null,'
    '"keys":{"p256dh":"BP-key","auth":"auth-secret"}}';

const chromeWindows =
    'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) '
    'Chrome/120.0.0.0 Safari/537.36';

class FakePush implements PushPlatform {
  FakePush({
    this.permissionState = 'default',
    this.install = PwaInstallState.unavailable,
    this.subscription,
    this.grantOnSubscribe = true,
  });

  String permissionState;
  PwaInstallState install;
  String? subscription;
  bool grantOnSubscribe;
  final List<String> subscribeKeys = [];
  int unsubscribed = 0;

  @override
  String permission() => permissionState;

  @override
  PwaInstallState installState() => install;

  @override
  Future<String?> subscribe(String publicKey) async {
    subscribeKeys.add(publicKey);
    if (!grantOnSubscribe) {
      permissionState = 'denied';
      return null;
    }
    permissionState = 'granted';
    subscription = subscriptionJson;
    return subscription;
  }

  @override
  Future<String?> current() async => subscription;

  @override
  Future<void> unsubscribe() async {
    unsubscribed++;
    subscription = null;
  }

  @override
  String userAgent() => chromeWindows;
}

Map<String, Object?> deviceJson(String uuid, {String label = 'Chrome · Windows'}) => {
  'uuid': uuid,
  'label': label,
  'platform': 'windows',
  'lastSeen': '2026-12-04T15:30:00Z',
  'created': '2026-12-01T10:00:00Z',
  'revoked': null,
};

FakeBackend notificationsBackend({
  List<Map<String, Object?>>? devices,
  Map<String, Object?>? preferences,
}) {
  final backend = FakeBackend();
  final list = devices ?? [];
  backend.json('GET', 'notifications/web-push/public-key', {
    'data': {'publicKey': 'vapid-public-key'},
  });
  backend.on('POST', 'notifications/devices', (request) {
    if (!list.any((d) => d['uuid'] == deviceUuid)) list.add(deviceJson(deviceUuid));
    return FakeBackend.jsonResponse({
      'data': {'uuid': deviceUuid},
    });
  });
  backend.on(
    'GET',
    'notifications/devices',
    (_) => FakeBackend.jsonResponse({
      'data': {'items': list},
    }),
  );
  backend.on('DELETE', 'notifications/devices/$deviceUuid', (_) {
    list.removeWhere((d) => d['uuid'] == deviceUuid);
    return FakeBackend.jsonResponse({'status': 'success'});
  });
  backend.on('DELETE', 'notifications/devices/$otherDeviceUuid', (_) {
    list.removeWhere((d) => d['uuid'] == otherDeviceUuid);
    return FakeBackend.jsonResponse({'status': 'success'});
  });
  var stored = preferences ?? <String, Object?>{};
  backend.on(
    'GET',
    'notifications/preferences',
    (_) => FakeBackend.jsonResponse({'data': stored}),
  );
  backend.on('PUT', 'notifications/preferences', (request) {
    stored = request.json;
    return FakeBackend.jsonResponse({'data': stored});
  });
  return backend;
}

NotificationsController controllerOver(
  FakeBackend backend,
  FakePush push, {
  String locale = 'pt',
}) => NotificationsController(
  api: NotificationsApi(backend.api()),
  push: push,
  locale: locale,
);

void main() {
  setUp(() {
    browser.writeLocal(appEnvironmentKey, null);
    browser.writeLocal(environmentKeyFor('user-1'), null);
  });

  group('NotificationsApi', () {
    test('public key, register body and CSRF', () async {
      final backend = notificationsBackend();
      final api = NotificationsApi(backend.api());
      expect(await api.publicKey(), 'vapid-public-key');

      final uuid = await api.registerDevice(
        const DeviceRegistration(
          platform: 'windows',
          endpoint: 'https://fcm.googleapis.com/fcm/send/abc',
          p256dh: 'BP-key',
          auth: 'auth-secret',
          label: 'Chrome · Windows',
          locale: 'pt-BR',
        ),
      );
      expect(uuid, deviceUuid);
      final request = backend.where('POST', 'notifications/devices').single;
      expect(request.headers['X-CSRF-Token'], 'csrf-token-1');
      expect(request.json, {
        'app': 'conversations-app',
        'platform': 'windows',
        'transport': 'webpush',
        'subscription': {
          'endpoint': 'https://fcm.googleapis.com/fcm/send/abc',
          'keys': {'p256dh': 'BP-key', 'auth': 'auth-secret'},
        },
        'label': 'Chrome · Windows',
        'locale': 'pt-BR',
      });
    });

    test('devices list skips revoked ones; revoke is a DELETE by uuid', () async {
      final backend = notificationsBackend(
        devices: [
          deviceJson(deviceUuid),
          {...deviceJson(otherDeviceUuid), 'revoked': '2026-12-03T10:00:00Z'},
        ],
      );
      final api = NotificationsApi(backend.api());
      final devices = await api.devices();
      expect(devices.map((d) => d.uuid), [deviceUuid]);
      expect(devices.single.label, 'Chrome · Windows');
      expect(devices.single.lastSeenAt, isNotNull);

      await api.revokeDevice(deviceUuid);
      final request = backend.where('DELETE', 'notifications/devices/$deviceUuid').single;
      expect(request.headers['X-CSRF-Token'], 'csrf-token-1');
    });

    test('preferences: defaults, parse and the PUT body', () async {
      final backend = notificationsBackend();
      final api = NotificationsApi(backend.api());
      var preferences = await api.preferences();
      expect(preferences.assigned, isTrue);
      expect(preferences.teamQueue, isFalse);
      expect(preferences.quietEnabled, isFalse);
      expect(preferences.timeZone, 'America/Manaus');

      preferences = preferences.copyWith(
        teamQueue: true,
        quietStart: const QuietTime(22, 0),
        quietEnd: const QuietTime(7, 30),
      );
      final saved = await api.savePreferences(preferences);
      final put = backend.where('PUT', 'notifications/preferences').single;
      expect(put.uri.queryParameters['app'], 'conversations-app');
      expect(put.json, {
        'UnpAssigned': 1,
        'UnpMentions': 1,
        'UnpTransfers': 1,
        'UnpTeamQueue': 1,
        'UnpQuietStart': '22:00',
        'UnpQuietEnd': '07:30',
        'UnpTimeZone': 'America/Manaus',
      });
      expect(saved, preferences);
    });

    test('quiet hours off send null bounds; seconds are accepted', () {
      expect(
        const NotificationPreferences().toJson()['quietStart'],
        isNull,
      );
      expect(QuietTime.parse('22:00:00'), const QuietTime(22, 0));
      expect(QuietTime.parse('25:00'), isNull);
      expect(QuietTime.parse(null), isNull);
    });

    test('errors reach the caller', () async {
      final backend = FakeBackend()
        ..json('GET', 'notifications/preferences', {'message': 'no'}, status: 403);
      final api = NotificationsApi(backend.api());
      expect(
        api.preferences(),
        throwsA(isA<ApiException>().having((e) => e.status, 'status', 403)),
      );
    });
  });

  group('device description', () {
    test('platform and label from the user agent', () {
      expect(describeDevice(chromeWindows), (
        platform: 'windows',
        label: 'Chrome · Windows',
      ));
      expect(
        describeDevice(
          'Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 '
          '(KHTML, like Gecko) Version/17.0 Mobile/15E148 Safari/604.1',
        ),
        (platform: 'ios', label: 'Safari · iOS'),
      );
      expect(
        describeDevice('Mozilla/5.0 (Linux; Android 14) Chrome/120.0 Mobile Safari/537.36'),
        (platform: 'android', label: 'Chrome · Android'),
      );
      expect(
        describeDevice('Mozilla/5.0 (Windows NT 10.0) Chrome/120.0 Safari/537.36 Edg/120.0'),
        (platform: 'windows', label: 'Edge · Windows'),
      );
      expect(describeDevice(''), (platform: 'web', label: 'Web'));
    });

    test('registration needs an https endpoint and both keys', () {
      expect(
        registrationFrom(subscriptionJson, userAgent: chromeWindows, locale: 'es-ES')?.locale,
        'es-ES',
      );
      expect(
        registrationFrom(
          jsonEncode({
            'endpoint': 'http://fcm.googleapis.com/x',
            'keys': {'p256dh': 'a', 'auth': 'b'},
          }),
          userAgent: '',
          locale: 'pt',
        ),
        isNull,
      );
      expect(
        registrationFrom(
          jsonEncode({
            'endpoint': 'https://fcm.googleapis.com/x',
            'keys': {'p256dh': 'a'},
          }),
          userAgent: '',
          locale: 'pt',
        ),
        isNull,
      );
      expect(registrationFrom('not json', userAgent: '', locale: 'pt'), isNull);
    });
  });

  group('onboarding state machine', () {
    test('unsupported browser', () async {
      final controller = controllerOver(
        notificationsBackend(),
        FakePush(permissionState: 'unsupported'),
      );
      await controller.load();
      expect(controller.status, NotificationStatus.unsupported);
      expect(controller.preferences, isNotNull);
    });

    test('iOS outside the Home Screen app asks to install first', () async {
      final push = FakePush(
        permissionState: 'unsupported',
        install: PwaInstallState.ios,
      );
      final controller = controllerOver(notificationsBackend(), push);
      await controller.load();
      expect(controller.status, NotificationStatus.needsInstall);
      await controller.enable();
      expect(push.subscribeKeys, isEmpty);
    });

    test('blocked in the browser', () async {
      final push = FakePush(permissionState: 'denied');
      final controller = controllerOver(notificationsBackend(), push);
      await controller.load();
      expect(controller.status, NotificationStatus.denied);
      // The user fixed it in the browser settings: checking again moves on.
      push.permissionState = 'default';
      await controller.load();
      expect(controller.status, NotificationStatus.off);
    });

    test('enable: key, permission on the gesture, subscription, registration', () async {
      final backend = notificationsBackend();
      final push = FakePush();
      final controller = controllerOver(backend, push, locale: 'en');
      await controller.load();
      expect(controller.status, NotificationStatus.off);
      // The key was fetched ahead of the tap.
      expect(backend.where('GET', 'notifications/web-push/public-key'), hasLength(1));
      expect(backend.where('POST', 'notifications/devices'), isEmpty);

      await controller.enable();

      expect(controller.status, NotificationStatus.active);
      expect(push.subscribeKeys, ['vapid-public-key']);
      final body = backend.where('POST', 'notifications/devices').single.json;
      expect(body['transport'], 'webpush');
      expect(body['platform'], 'windows');
      expect(body['label'], 'Chrome · Windows');
      expect(body['locale'], 'en-US');
      expect(controller.currentDeviceUuid, deviceUuid);
      expect(controller.devices.map((d) => d.uuid), [deviceUuid]);
      // The key was not fetched twice.
      expect(backend.where('GET', 'notifications/web-push/public-key'), hasLength(1));
    });

    test('permission refused at the prompt ends blocked', () async {
      final backend = notificationsBackend();
      final push = FakePush(grantOnSubscribe: false);
      final controller = controllerOver(backend, push);
      await controller.load();
      await controller.enable();
      expect(controller.status, NotificationStatus.denied);
      expect(controller.problem, NotificationProblem.enableFailed);
      expect(backend.where('POST', 'notifications/devices'), isEmpty);
    });

    test('a failed registration keeps the shared browser subscription and can be retried', () async {
      final backend = notificationsBackend();
      backend.json('POST', 'notifications/devices', {'message': 'bad'}, status: 422);
      final push = FakePush();
      final controller = controllerOver(backend, push);
      await controller.load();
      await controller.enable();
      expect(controller.status, NotificationStatus.off);
      expect(controller.problem, NotificationProblem.enableFailed);
      expect(push.unsubscribed, 0);
    });

    test('an already allowed browser is registered again and shown as active', () async {
      final backend = notificationsBackend(devices: [deviceJson(deviceUuid)]);
      final push = FakePush(permissionState: 'granted', subscription: subscriptionJson);
      final controller = controllerOver(backend, push);
      await controller.load();
      expect(controller.status, NotificationStatus.active);
      expect(controller.currentDeviceUuid, deviceUuid);
      expect(backend.where('POST', 'notifications/devices'), hasLength(1));
    });

    test('allowed but unsubscribed browser shows off', () async {
      final push = FakePush(permissionState: 'granted');
      final controller = controllerOver(notificationsBackend(), push);
      await controller.load();
      expect(controller.status, NotificationStatus.off);
    });

    test('disable revokes this device and unsubscribes the browser', () async {
      final backend = notificationsBackend();
      final push = FakePush();
      final controller = controllerOver(backend, push);
      await controller.load();
      await controller.enable();
      await controller.disable();

      expect(controller.status, NotificationStatus.off);
      expect(backend.where('DELETE', 'notifications/devices/$deviceUuid'), hasLength(1));
      expect(push.unsubscribed, 1);
      expect(controller.devices, isEmpty);
      expect(controller.currentDeviceUuid, isNull);
    });

    test('disable keeps the shared subscription when other devices exist', () async {
      final backend = notificationsBackend(devices: [deviceJson(otherDeviceUuid)]);
      final push = FakePush();
      final controller = controllerOver(backend, push);
      await controller.load();
      await controller.enable();
      await controller.disable();
      expect(backend.where('DELETE', 'notifications/devices/$deviceUuid'), hasLength(1));
      expect(push.unsubscribed, 0);
      expect(controller.status, NotificationStatus.off);
    });

    test('errors never unsubscribe the browser (403, 409, 5xx, network)', () async {
      for (final status in [403, 409, 500, 0]) {
        final backend = notificationsBackend();
        if (status == 0) {
          backend.on('POST', 'notifications/devices', (_) => throw const ApiException(0));
        } else {
          backend.json('POST', 'notifications/devices', {
            'code': status == 403
                ? 'NOTIFICATION_DEVICE_REVOKED_BY_ADMIN'
                : status == 409
                ? 'NOTIFICATION_DEVICE_LIMIT'
                : 'X',
          }, status: status);
        }
        final push = FakePush();
        final controller = controllerOver(backend, push);
        await controller.load();
        await controller.enable();
        expect(push.unsubscribed, 0, reason: 'status $status');
        expect(
          controller.problem,
          switch (status) {
            403 => NotificationProblem.deviceRevokedByAdmin,
            409 => NotificationProblem.deviceLimit,
            _ => NotificationProblem.enableFailed,
          },
        );
      }
      // load() with an admin-revoked device keeps the subscription too.
      final backend = notificationsBackend()
        ..json('POST', 'notifications/devices', {
          'code': 'NOTIFICATION_DEVICE_REVOKED_BY_ADMIN',
        }, status: 403);
      final push = FakePush(permissionState: 'granted', subscription: subscriptionJson);
      final controller = controllerOver(backend, push);
      await controller.load();
      expect(controller.problem, NotificationProblem.deviceRevokedByAdmin);
      expect(push.unsubscribed, 0);
    });

    test('push locale mapping', () {
      expect(pushLocaleFor('pt'), 'pt-BR');
      expect(pushLocaleFor('en'), 'en-US');
      expect(pushLocaleFor('en-GB'), 'en-US');
      expect(pushLocaleFor('es_AR'), 'es-ES');
      expect(pushLocaleFor('fr'), 'pt-BR');
      expect(pushLocaleFor(''), 'pt-BR');
      expect(pushLocaleFor(null), 'pt-BR');
    });

    test('shared browser: silent refresh at start and revoke at sign-out', () async {
      final backend = notificationsBackend();
      final push = FakePush(permissionState: 'granted', subscription: subscriptionJson);
      final sync = BrowserDeviceSync(
        api: NotificationsApi(backend.api()),
        push: push,
        locale: 'es',
      );
      await sync.refresh();
      final post = backend.where('POST', 'notifications/devices').single.json;
      expect(post['locale'], 'es-ES');
      expect(sync.deviceUuid, deviceUuid);

      await sync.revokeForSignOut();
      expect(backend.where('DELETE', 'notifications/devices/$deviceUuid'), hasLength(1));
      expect(push.unsubscribed, 0);
    });

    test('shared browser: no permission or subscription does nothing; errors are swallowed', () async {
      final backend = notificationsBackend();
      final off = BrowserDeviceSync(
        api: NotificationsApi(backend.api()),
        push: FakePush(),
      );
      await off.refresh();
      await off.revokeForSignOut();
      expect(backend.requests.where((r) => r.route.startsWith('notifications/devices')), isEmpty);

      backend.json('DELETE', 'notifications/devices/$deviceUuid', {'m': 'x'}, status: 403);
      final sync = BrowserDeviceSync(
        api: NotificationsApi(backend.api()),
        push: FakePush(permissionState: 'granted', subscription: subscriptionJson),
      );
      await sync.revokeForSignOut();
      expect(backend.where('POST', 'notifications/devices'), hasLength(1));
      expect(backend.where('DELETE', 'notifications/devices/$deviceUuid'), hasLength(1));
    });

    testWidgets('app shell refreshes the registration at start and revokes it on sign-out', (
      tester,
    ) async {
      sizeTo(tester, const Size(400, 800));
      final backend = shellBackend();
      backend.json('POST', 'notifications/devices', {
        'data': {'uuid': deviceUuid},
      });
      backend.json('DELETE', 'notifications/devices/$deviceUuid', {'status': 'success'});
      backend.json('POST', 'auth/signout', {});
      final visited = <String>[];
      final session = SessionController(backend.api(navigate: visited.add));
      await session.start();
      final push = FakePush(permissionState: 'granted', subscription: subscriptionJson);
      await tester.pumpWidget(
        host(AppShell(session: session, realtime: false, push: push, onNotificationClick: (_) {})),
      );
      await tester.pumpAndSettle();
      expect(backend.where('POST', 'notifications/devices'), hasLength(1));

      await tester.tap(find.byKey(const Key('accountMenu')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('signOut')));
      await tester.pumpAndSettle();
      expect(backend.where('DELETE', 'notifications/devices/$deviceUuid'), hasLength(1));
      expect(backend.where('POST', 'auth/signout'), hasLength(1));
      expect(push.unsubscribed, 0);
      expect(visited, ['/signin']);
    });

    test('revoking another device keeps this one active', () async {
      final backend = notificationsBackend(
        devices: [deviceJson(otherDeviceUuid, label: 'Safari · iOS')],
      );
      final push = FakePush();
      final controller = controllerOver(backend, push);
      await controller.load();
      await controller.enable();
      expect(controller.devices, hasLength(2));

      await controller.revoke(
        controller.devices.firstWhere((d) => d.uuid == otherDeviceUuid),
      );
      expect(controller.devices.map((d) => d.uuid), [deviceUuid]);
      expect(controller.status, NotificationStatus.active);
      expect(push.unsubscribed, 0);
    });

    test('revoking this device from the list is the same as disabling', () async {
      final backend = notificationsBackend();
      final push = FakePush();
      final controller = controllerOver(backend, push);
      await controller.load();
      await controller.enable();
      await controller.revoke(controller.devices.single);
      expect(controller.status, NotificationStatus.off);
      expect(push.unsubscribed, 1);
    });

    test('a revoke that fails keeps the device and reports it', () async {
      final backend = notificationsBackend(devices: [deviceJson(otherDeviceUuid)]);
      backend.json(
        'DELETE',
        'notifications/devices/$otherDeviceUuid',
        {'message': 'boom'},
        status: 403,
      );
      final controller = controllerOver(backend, FakePush());
      await controller.load();
      await controller.revoke(controller.devices.single);
      expect(controller.devices, hasLength(1));
      expect(controller.problem, NotificationProblem.revokeFailed);
    });

    test('preferences are saved and reverted when the save fails', () async {
      final backend = notificationsBackend();
      final controller = controllerOver(backend, FakePush());
      await controller.load();
      await controller.updatePreferences((p) => p.copyWith(teamQueue: true));
      expect(controller.preferences!.teamQueue, isTrue);
      expect(backend.where('PUT', 'notifications/preferences'), hasLength(1));

      backend.json('PUT', 'notifications/preferences', {'message': 'x'}, status: 500);
      await controller.updatePreferences((p) => p.copyWith(assigned: false));
      expect(controller.preferences!.assigned, isTrue);
      expect(controller.problem, NotificationProblem.preferencesFailed);
    });

    test('an unchanged preference sends nothing', () async {
      final backend = notificationsBackend();
      final controller = controllerOver(backend, FakePush());
      await controller.load();
      await controller.updatePreferences((p) => p.copyWith(assigned: true));
      expect(backend.where('PUT', 'notifications/preferences'), isEmpty);
    });
  });

  group('deep link', () {
    test('parse relative and absolute click targets', () {
      const url =
          '/conversations-app/?conversation=$convUuid&environment=$envA';
      final link = DeepLink.parseUrl(url)!;
      expect(link.conversationUuid, convUuid);
      expect(link.environmentUuid, envA);
      expect(DeepLink.parseUrl('https://tenant.example.com$url'), link);
      expect(DeepLink.parseUrl('/conversations-app/?conversation=nope'), isNull);
      expect(DeepLink.parseUrl('/conversations-app/'), isNull);
      expect(
        DeepLink.parseUrl('/conversations-app/?conversation=${convUuid.toUpperCase()}')
            ?.conversationUuid,
        convUuid,
      );
    });

    test('the sign-in return path carries the link', () {
      const link = DeepLink(conversationUuid: convUuid, environmentUuid: envA);
      expect(
        link.path,
        '/conversations-app/?conversation=$convUuid&environment=$envA',
      );
      expect(const DeepLink(conversationUuid: convUuid).path, contains('conversation=$convUuid'));
    });

    test('a 401 goes to sign-in and back to the link', () async {
      final backend = FakeBackend()
        ..json('GET', 'user/profile', {'message': 'no'}, status: 401);
      final navigated = <String>[];
      const link = DeepLink(conversationUuid: convUuid, environmentUuid: envA);
      final session = SessionController(
        backend.api(navigate: navigated.add),
        deepLink: link,
      );
      await session.start();
      expect(session.status, SessionStatus.signedOut);
      expect(navigated, [
        '/signin?returnUrl=${Uri.encodeComponent(link.path)}',
      ]);
    });

    test('without a link a 401 returns to the client root', () async {
      final backend = FakeBackend()
        ..json('GET', 'user/profile', {'message': 'no'}, status: 401);
      final navigated = <String>[];
      await SessionController(backend.api(navigate: navigated.add)).start();
      expect(navigated, [signInUrl]);
    });

    test('the link picks its environment when the user has access', () async {
      final backend = shellBackend();
      final session = SessionController(
        backend.api(),
        deepLink: const DeepLink(conversationUuid: convUuid, environmentUuid: envA),
      );
      await session.start();
      expect(session.environment!.uuid, envA);
      expect(session.takeDeepLink()?.conversationUuid, convUuid);
      expect(session.takeDeepLink(), isNull);
    });

    test('a link to an environment the user cannot reach is dropped', () async {
      final backend = shellBackend();
      final session = SessionController(
        backend.api(),
        deepLink: const DeepLink(
          conversationUuid: convUuid,
          environmentUuid: 'ffffffff-ffff-ffff-ffff-ffffffffffff',
        ),
      );
      await session.start();
      expect(session.environment!.uuid, envB);
      expect(session.deepLink, isNull);
    });
  });

  group('shell', () {
    Future<SessionController> pumpShellWithLink(
      WidgetTester tester,
      FakeBackend backend, {
      DeepLink? link,
      void Function(void Function(String url))? onClick,
    }) async {
      sizeTo(tester, const Size(400, 800));
      final session = SessionController(backend.api(), deepLink: link);
      await session.start();
      await tester.pumpWidget(
        host(
          AppShell(
            session: session,
            realtime: false,
            onNotificationClick: onClick ?? (_) {},
          ),
        ),
      );
      await tester.pumpAndSettle();
      return session;
    }

    testWidgets('opening from a notification opens the conversation', (tester) async {
      final backend = shellBackend();
      await pumpShellWithLink(
        tester,
        backend,
        link: const DeepLink(conversationUuid: 'c2', environmentUuid: envA),
      );
      expect(backend.where('GET', 'conversations/c2'), isNotEmpty);
      expect(
        backend.where('GET', 'conversations/c2').last.headers['X-Environment-UUID'],
        envA,
      );
      expect(find.byKey(const Key('messageList')), findsOneWidget);
    });

    testWidgets('a click while open opens the conversation, switching environment', (
      tester,
    ) async {
      final backend = shellBackend();
      backend.json('GET', 'conversations/$convUuid', {
        'data': conversationJson(convUuid, name: 'João Alves'),
      });
      void Function(String url)? click;
      await pumpShellWithLink(tester, backend, onClick: (l) => click = l);

      // Same environment (Beta is the default): opens directly.
      click!('/conversations-app/?conversation=$convUuid&environment=$envB');
      await tester.pumpAndSettle();
      expect(backend.where('GET', 'conversations/$convUuid'), hasLength(1));

      // Another environment the user can reach: switches, then opens there.
      click!('/conversations-app/?conversation=$convUuid&environment=$envA');
      await tester.pumpAndSettle();
      final calls = backend.where('GET', 'conversations/$convUuid').toList();
      expect(calls, hasLength(2));
      expect(calls.last.headers['X-Environment-UUID'], envA);
    });

    testWidgets('a click for an unreachable environment or a bad target is ignored', (
      tester,
    ) async {
      final backend = shellBackend();
      void Function(String url)? click;
      await pumpShellWithLink(tester, backend, onClick: (l) => click = l);
      click!(
        '/conversations-app/?conversation=c2&environment=ffffffff-ffff-ffff-ffff-ffffffffffff',
      );
      click!('/conversations-app/');
      click!('https://evil.example.com/?x=1');
      await tester.pumpAndSettle();
      expect(backend.where('GET', 'conversations/c2'), isEmpty);
    });

    testWidgets('the account menu opens the alerts page', (tester) async {
      final backend = shellBackend();
      backend.json('GET', 'notifications/web-push/public-key', {
        'data': {'publicKey': 'k'},
      });
      backend.json('GET', 'notifications/devices', {
        'data': {'items': <Object?>[]},
      });
      backend.json('GET', 'notifications/preferences', {'data': <String, Object?>{}});
      await pumpShellWithLink(tester, backend);
      await tester.tap(find.byKey(const Key('accountMenu')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('alertsMenu')));
      await tester.pumpAndSettle();
      // The stub platform has no Web Push.
      expect(find.byKey(const Key('notificationsStatus')), findsOneWidget);
      expect(find.byKey(const Key('prefAssigned')), findsOneWidget);
    });
  });

  group('alerts page', () {
    Future<NotificationsController> pumpPage(
      WidgetTester tester,
      FakeBackend backend,
      FakePush push,
    ) async {
      sizeTo(tester, const Size(400, 900));
      late NotificationsController controller;
      await tester.pumpWidget(
        host(
          NotificationsPage(
            create: () => controller = controllerOver(backend, push),
          ),
        ),
      );
      await tester.pumpAndSettle();
      return controller;
    }

    testWidgets('enable, list the device, revoke it', (tester) async {
      final backend = notificationsBackend();
      final push = FakePush();
      final controller = await pumpPage(tester, backend, push);
      expect(find.byKey(const Key('notifEnable')), findsOneWidget);

      await tester.tap(find.byKey(const Key('notifEnable')));
      await tester.pumpAndSettle();
      expect(controller.status, NotificationStatus.active);
      expect(find.byKey(const Key('notifDisable')), findsOneWidget);
      expect(find.byKey(const Key('device-$deviceUuid')), findsOneWidget);

      await tester.tap(find.byKey(const Key('notifDisable')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('notifEnable')), findsOneWidget);
      expect(find.byKey(const Key('noDevices')), findsOneWidget);
    });

    testWidgets('denied shows how to re-enable and a recheck button', (tester) async {
      await pumpPage(
        tester,
        notificationsBackend(),
        FakePush(permissionState: 'denied'),
      );
      expect(find.byKey(const Key('notifRecheck')), findsOneWidget);
      expect(find.byKey(const Key('notifEnable')), findsNothing);
      expect(find.textContaining('bloqueadas'), findsOneWidget);
    });

    testWidgets('preferences: mentions is disabled, others save', (tester) async {
      final backend = notificationsBackend();
      await pumpPage(tester, backend, FakePush(permissionState: 'unsupported'));

      final mentions = tester.widget<SwitchListTile>(find.byKey(const Key('prefMentions')));
      expect(mentions.onChanged, isNull);
      expect(find.text('Em breve'), findsOneWidget);

      await tester.tap(find.byKey(const Key('prefTeamQueue')));
      await tester.pumpAndSettle();
      expect(backend.where('PUT', 'notifications/preferences').single.json['UnpTeamQueue'], 1);

      expect(find.byKey(const Key('quietStart')), findsNothing);
      await tester.tap(find.byKey(const Key('prefQuiet')));
      await tester.pumpAndSettle();
      final put = backend.where('PUT', 'notifications/preferences').last.json;
      expect(put['UnpQuietStart'], '22:00');
      expect(put['UnpQuietEnd'], '07:00');
      expect(find.byKey(const Key('quietStart')), findsOneWidget);
    });

    for (final scenario in [
      (403, 'NOTIFICATION_DEVICE_REVOKED_BY_ADMIN', 'desconectado pelo administrador'),
      (409, 'NOTIFICATION_DEVICE_LIMIT', 'Limite de aparelhos'),
    ]) {
      testWidgets('registration answered ${scenario.$1} shows its message, no retry', (
        tester,
      ) async {
        final backend = notificationsBackend();
        backend.json('POST', 'notifications/devices', {
          'status': 'error',
          'code': scenario.$2,
        }, status: scenario.$1);
        final push = FakePush();
        final controller = await pumpPage(tester, backend, push);
        await tester.tap(find.byKey(const Key('notifEnable')));
        await tester.pumpAndSettle();
        expect(backend.where('POST', 'notifications/devices'), hasLength(1));
        expect(controller.status, NotificationStatus.off);
        expect(push.unsubscribed, 0);
        expect(find.textContaining(scenario.$3), findsOneWidget);
      });
    }

    testWidgets('quiet hours time zone offers only the 16 Brazilian zones', (tester) async {
      final backend = notificationsBackend();
      await pumpPage(tester, backend, FakePush(permissionState: 'unsupported'));
      await tester.tap(find.byKey(const Key('prefQuiet')));
      await tester.pumpAndSettle();
      expect(find.text('America/Manaus'), findsOneWidget);
      await tester.ensureVisible(find.byKey(const Key('quietTimeZone')));
      await tester.tap(find.byKey(const Key('quietTimeZone')));
      await tester.pumpAndSettle();
      expect(find.text('America/New_York'), findsNothing);
      await tester.tap(find.text('America/Sao_Paulo').last);
      await tester.pumpAndSettle();
      expect(
        backend.where('PUT', 'notifications/preferences').last.json['UnpTimeZone'],
        'America/Sao_Paulo',
      );
      expect(notificationTimeZones, hasLength(16));
      expect(notificationTimeZones, isNot(contains('UTC')));
      expect(notificationTimeZones.every((z) => z.startsWith('America/')), isTrue);
      expect(defaultNotificationTimeZone, 'America/Manaus');
    });
  });
}
