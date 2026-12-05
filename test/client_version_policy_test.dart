import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mnscloud_conversations_app/src/version/app_build_info.dart';
import 'package:mnscloud_conversations_app/src/version/app_update_controller.dart';
import 'package:mnscloud_conversations_app/src/version/client_identity.dart';
import 'package:mnscloud_conversations_app/src/version/client_policy.dart';
import 'package:mnscloud_conversations_app/src/version/runtime_version.dart';

void main() {
  test('the client identity headers use the conversations-app policy name', () {
    final headers = clientHeaders(platform: 'web');
    expect(headers['X-Mns-Client'], 'conversations-app/${normalizeVersion(appBuildInfo.version)}');
    expect(headers['X-Mns-Client-Platform'], 'web');
    expect(clientPolicyApp, 'conversations-app');
    expect(appBuildInfo.product, 'mnscloud-conversations-app');
  });

  test('the build info is the version of the repository', () {
    expect(appBuildInfo.version, '0.1.0');
  });

  test('the minimum of the platform comes from the public client policy', () async {
    late Uri asked;
    final client = MockClient((request) async {
      asked = request.url;
      return http.Response(
        jsonEncode({
          'data': {
            'app': 'conversations-app',
            'latest': {'web': '0.2.0', 'android': '0.2.0'},
            'minimum': {'web': '0.1.0', 'android': '0.2.0'},
          },
        }),
        200,
      );
    });
    final minimum = await fetchClientMinimum(
      platform: 'android',
      client: client,
      baseUrl: 'https://api.example.com/api/v1',
    );
    expect(asked.path, '/api/v1/public/clients/conversations-app/policy');
    expect(minimum, '0.2.0');
  });

  test('the policy fails open: errors, other apps and a relative base read as no minimum', () async {
    expect(
      await fetchClientMinimum(
        platform: 'android',
        client: MockClient((_) async => http.Response('x', 500)),
        baseUrl: 'https://api.example.com/api/v1',
      ),
      isNull,
    );
    expect(
      await fetchClientMinimum(
        platform: 'android',
        client: MockClient(
          (_) async => http.Response(
            jsonEncode({
              'data': {
                'app': 'pulse',
                'minimum': {'android': '9.9.9'},
              },
            }),
            200,
          ),
        ),
        baseUrl: 'https://api.example.com/api/v1',
      ),
      isNull,
    );
    // The same-origin web base has no host: nothing to read.
    expect(await fetchClientMinimum(platform: 'web'), isNull);
  });

  test('an installed app below its minimum shows a critical notice', () async {
    final update = AppUpdateController(
      minimumReader: () async => '0.2.0',
      runningVersion: '0.1.0',
      web: false,
      clientPlatform: 'android',
      rejection: ValueNotifier<bool>(false),
    );
    await update.checkPolicy();
    expect(update.critical, isTrue);
    expect(update.noticeVisible, isTrue);
    update.dispose();
  });

  test('a 426 answer makes the running version critical', () {
    final rejection = ValueNotifier<bool>(false);
    final update = AppUpdateController(
      minimumReader: () async => null,
      runningVersion: '0.1.0',
      web: false,
      clientPlatform: 'android',
      rejection: rejection,
    );
    expect(update.critical, isFalse);
    update.markUnsupported();
    expect(update.critical, isTrue);
    update.dispose();
  });

  test('semantic versions compare numerically', () {
    expect(compareSemver('0.1.0', '0.2.0'), lessThan(0));
    expect(compareSemver('0.10.0', '0.9.0'), greaterThan(0));
    expect(compareSemver('1.0.0', '1.0.0'), 0);
  });
}
