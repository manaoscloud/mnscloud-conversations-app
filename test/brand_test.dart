import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mnscloud_conversations_app/main.dart';
import 'package:mnscloud_conversations_app/src/auth/session.dart';
import 'package:mnscloud_conversations_app/src/brand/brand.dart';
import 'package:mnscloud_conversations_app/src/version/app_update_controller.dart';

import 'support/fake_backend.dart';

void main() {
  tearDown(() => appBrand.value = null);

  test('the brand comes from the App theme context of the host', () async {
    late Uri asked;
    final client = MockClient((request) async {
      asked = request.url;
      return http.Response(
        jsonEncode({
          'data': {
            'context': {
              'PageTitle': 'Loja Centro Atendimento',
              'LogoUrl': 'https://cdn.example.com/logo.png',
              'FaviconUrl': 'http://insecure.example/favicon.png',
              'PrimaryColor': '#7c3aed',
            },
          },
        }),
        200,
      );
    });
    await loadAppBrand(client: client);
    expect(asked.path, endsWith('/public/theme/context'));
    expect(asked.queryParameters['app'], 'app');
    final brand = appBrand.value!;
    expect(brand.title, 'Loja Centro Atendimento');
    expect(brand.logoUrl, 'https://cdn.example.com/logo.png');
    expect(brand.faviconUrl, isNull);
    expect(brand.primaryColor, const Color(0xFF7C3AED));
  });

  test('no theme or a failing API keeps the MNSCloud defaults', () async {
    await loadAppBrand(
      client: MockClient((_) async => http.Response('{"data":{"context":null}}', 200)),
    );
    expect(appBrand.value, isNull);
    await loadAppBrand(client: MockClient((_) async => http.Response('oops', 500)));
    expect(appBrand.value, isNull);
  });

  test('only same-origin theme assets and https images are accepted', () {
    expect(Brand.safeImageUrl('/api/v1/public/theme/assets/${'a' * 32}'), isNotNull);
    expect(Brand.safeImageUrl('https://cdn.example.com/x.png'), isNotNull);
    expect(Brand.safeImageUrl('http://cdn.example.com/x.png'), isNull);
    expect(Brand.safeImageUrl('javascript:alert(1)'), isNull);
    expect(Brand.parseHexColor('#12'), isNull);
  });

  testWidgets('title and header follow the brand', (tester) async {
    final backend = FakeBackend()
      ..json('GET', 'user/profile', {
        'data': {'UserUUID': 'u1', 'FirstName': 'Ana', 'LastName': 'Lima', 'Email': 'a@b.c'},
      })
      ..json('GET', 'user/access', {
        'data': {
          'access': [
            {'EnvironmentUUID': 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', 'EnvironmentName': 'Alfa'},
          ],
        },
      })
      ..json('GET', 'conversations', listBody([]))
      ..json('GET', 'conversations/accounts', listBody([]))
      ..json('GET', 'conversations/quick-replies', listBody([]))
      ..json('GET', 'conversations/unread-summary', {'data': {}});
    final updates = AppUpdateController(
      reader: () async => null,
      runningVersion: '0.1.0',
      web: true,
    );
    await tester.pumpWidget(
      ConversationsApp(
        session: SessionController(backend.api()),
        updates: updates,
        loadBrand: false,
        realtime: false,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('MNSCloud Atendimento'), findsOneWidget);

    appBrand.value = const Brand(title: 'Loja Centro Atendimento');
    await tester.pumpAndSettle();
    expect(find.text('Loja Centro Atendimento'), findsOneWidget);
    expect(tester.widget<MaterialApp>(find.byType(MaterialApp)).onGenerateTitle, isNotNull);

    await tester.pumpWidget(const SizedBox());
    updates.dispose();
  });
}
