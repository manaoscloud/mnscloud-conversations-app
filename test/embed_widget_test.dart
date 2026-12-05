import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mnscloud_conversations_app/l10n/app_localizations.dart';
import 'package:mnscloud_conversations_app/src/app/app_shell.dart';
import 'package:mnscloud_conversations_app/src/auth/session.dart';
import 'package:mnscloud_conversations_app/src/conversations/inbox_page.dart';
import 'package:mnscloud_conversations_app/src/core/browser.dart' as browser;
import 'package:mnscloud_conversations_app/src/embed/embed_bridge.dart';
import 'package:mnscloud_conversations_app/src/embed/embed_scope.dart';
import 'package:mnscloud_conversations_app/src/pwa/install_app_button.dart';

import 'embed_bridge_test.dart' show FakeTransport, command;
import 'support/fake_backend.dart';
import 'support/test_app.dart';

const narrow = Size(400, 800);
const envA = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa';
const envB = 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb';

FakeBackend shellBackend({List<Object?>? mine}) {
  final backend = inboxBackend(mine: mine);
  backend.json('GET', 'user/profile', {
    'data': {
      'UserUUID': 'user-1',
      'Email': 'ana@example.com',
      'FirstName': 'Ana',
      'LastName': 'Lima',
    },
  });
  backend.json('GET', 'user/access', {
    'data': {
      'access': [
        {'EnvironmentUUID': envA, 'EnvironmentName': 'Alfa', 'IsDefault': 0},
        {'EnvironmentUUID': envB, 'EnvironmentName': 'Beta', 'IsDefault': 1},
      ],
    },
  });
  backend.json('GET', 'conversations/c2', {'data': conversationJson('c2', name: 'João Alves')});
  return backend;
}

void sizeTo(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Widget host(Widget home) => MaterialApp(
  locale: const Locale('pt'),
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  home: home,
);

/// Pumps the whole shell (header + inbox) at 400 px with the given bridge.
Future<void> pumpShell(
  WidgetTester tester,
  FakeBackend backend,
  EmbedBridge? bridge,
) async {
  sizeTo(tester, narrow);
  browser.writeLocal(environmentKeyFor('user-1'), null);
  final session = SessionController(backend.api());
  await session.start();
  await tester.pumpWidget(
    host(AppShell(session: session, realtime: false, embed: bridge)),
  );
  await tester.pumpAndSettle();
}

EmbedBridge bridgeOn(FakeTransport transport, {EmbedMode mode = EmbedMode.app}) =>
    EmbedBridge(transport: transport, mode: mode);

Future<void> unmountShell(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
}

void main() {
  group('embed header (400 px)', () {
    testWidgets('embedded in the App: minimize is shown and sends minimize, no install prompt', (
      tester,
    ) async {
      final transport = FakeTransport();
      final bridge = bridgeOn(transport);
      await pumpShell(tester, shellBackend(), bridge);

      expect(find.byKey(const Key('minimizePanel')), findsOneWidget);
      expect(find.byType(InstallAppButton), findsNothing);
      // The ready event was sent once with the environment.
      final ready = transport.posted.where((m) => m['type'] == 'ready').toList();
      expect(ready, hasLength(1));
      expect((ready.single['payload']! as Map)['environmentUuid'], envB);

      await tester.tap(find.byKey(const Key('minimizePanel')));
      expect(transport.posted.last['type'], 'minimize');
      await unmountShell(tester);
      bridge.dispose();
    });

    testWidgets('pop-out has no minimize button and no install prompt', (tester) async {
      final transport = FakeTransport();
      final bridge = bridgeOn(transport, mode: EmbedMode.popout);
      await pumpShell(tester, shellBackend(), bridge);
      expect(find.byKey(const Key('minimizePanel')), findsNothing);
      expect(find.byType(InstallAppButton), findsNothing);
      await unmountShell(tester);
      bridge.dispose();
    });

    testWidgets('not embedded: no minimize, the install button is part of the header', (
      tester,
    ) async {
      await pumpShell(tester, shellBackend(), null);
      expect(find.byKey(const Key('minimizePanel')), findsNothing);
      expect(find.byType(InstallAppButton), findsOneWidget);
      await unmountShell(tester);
    });

    testWidgets('App commands reach the inbox controller', (tester) async {
      final transport = FakeTransport();
      final bridge = bridgeOn(transport);
      final backend = shellBackend();
      await pumpShell(tester, backend, bridge);

      transport.receive(command('open-conversation', {'conversationUuid': 'c2'}));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('messageList')), findsOneWidget);
      expect(backend.where('GET', 'conversations/c2'), isNotEmpty);

      // A message of a foreign origin changes nothing.
      final calls = backend.where('GET', 'conversations/c1').length;
      transport.receive(
        command('open-conversation', {'conversationUuid': 'c1'}),
        from: 'https://evil.example.com',
      );
      await tester.pumpAndSettle();
      expect(backend.where('GET', 'conversations/c1').length, calls);

      // environment: switches to an accessible environment.
      transport.receive(command('environment', {'environmentUuid': envA}));
      await tester.pumpAndSettle();
      expect(
        backend.where('GET', 'conversations').last.headers['X-Environment-UUID'],
        envA,
      );
      expect(
        transport.posted.where((m) => m['type'] == 'ready'),
        hasLength(1),
      );

      // focus does not throw with the composer closed or open.
      transport.receive(command('focus', {}));
      await tester.pumpAndSettle();
      await unmountShell(tester);
      bridge.dispose();
    });

    testWidgets('the unread summary is sent to the App', (tester) async {
      final transport = FakeTransport();
      final bridge = bridgeOn(transport);
      await pumpShell(tester, shellBackend(), bridge);
      final unread = transport.posted.where((m) => m['type'] == 'unread').toList();
      expect(unread, isNotEmpty);
      expect(unread.first['payload'], {
        'assignedUnread': 2,
        'unassignedOpen': 1,
        'assignedOpen': 1,
      });
      await unmountShell(tester);
      bridge.dispose();
    });
  });

  group('contact actions (400 px)', () {
    Future<FakeTransport> pumpInboxWith(
      WidgetTester tester,
      FakeBackend backend, {
      required bool embedded,
      void Function(String path)? openInApp,
    }) async {
      sizeTo(tester, narrow);
      final transport = FakeTransport();
      final bridge = embedded ? bridgeOn(transport) : null;
      final controller = controllerFor(backend);
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        host(
          EmbedScope(
            bridge: bridge,
            child: Scaffold(
              body: InboxPage(controller: controller, openInApp: openInApp),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('conversation-c1')));
      await tester.pumpAndSettle();
      return transport;
    }

    Object? withPhone(Map<String, Object?> json, String? phone) =>
        json..['ContactPhone'] = phone;

    testWidgets('the phone icon sends call with the contact phone', (tester) async {
      final transport = await pumpInboxWith(
        tester,
        inboxBackend(),
        embedded: true,
      );
      expect(find.byKey(const Key('callContact')), findsOneWidget);
      await tester.tap(find.byKey(const Key('callContact')));
      expect(transport.posted, hasLength(1));
      expect(transport.posted.single['type'], 'call');
      expect(transport.posted.single['payload'], {'number': '+5592988887777'});
    });

    testWidgets('no phone icon when not embedded', (tester) async {
      await pumpInboxWith(tester, inboxBackend(), embedded: false);
      expect(find.byKey(const Key('callContact')), findsNothing);
    });

    testWidgets('no phone icon when the contact has no phone', (tester) async {
      final backend = inboxBackend(
        mine: [
          withPhone(
            conversationJson('c1', assignedTo: 'user-1'),
            null,
          ),
        ],
      );
      await pumpInboxWith(tester, backend, embedded: true);
      expect(find.byKey(const Key('callContact')), findsNothing);
    });

    testWidgets('"Abrir no App" sends open-in-app and does not navigate', (tester) async {
      final opened = <String>[];
      final backend = inboxBackend(
        mine: [
          conversationJson(
            'c1',
            assignedTo: 'user-1',
            customerUuid: 'cust-1',
            customerName: 'Maria Cliente',
          ),
        ],
      );
      final transport = await pumpInboxWith(
        tester,
        backend,
        embedded: true,
        openInApp: opened.add,
      );
      await tester.tap(find.byKey(const Key('showContact')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('openInApp')));
      await tester.pump();
      expect(opened, isEmpty);
      expect(transport.posted, hasLength(1));
      expect(transport.posted.single['type'], 'open-in-app');
      expect(transport.posted.single['payload'], {
        'kind': 'customer',
        'uuid': 'cust-1',
      });
    });

    testWidgets('a CRM lead is opened through the bridge too', (tester) async {
      final lead = conversationJson('c1', assignedTo: 'user-1')
        ..['CrmLeadCleUUID'] = 'lead-1'
        ..['CrmLeadName'] = 'Lead Teste';
      final transport = await pumpInboxWith(
        tester,
        inboxBackend(mine: [lead]),
        embedded: true,
      );
      await tester.tap(find.byKey(const Key('showContact')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('openInApp')));
      await tester.pump();
      expect(transport.posted.single['payload'], {
        'kind': 'crm-lead',
        'uuid': 'lead-1',
      });
    });

    testWidgets('not embedded: "Abrir no App" still navigates', (tester) async {
      final opened = <String>[];
      final backend = inboxBackend(
        mine: [
          conversationJson(
            'c1',
            assignedTo: 'user-1',
            customerUuid: 'cust-1',
            customerName: 'Maria Cliente',
          ),
        ],
      );
      await pumpInboxWith(tester, backend, embedded: false, openInApp: opened.add);
      await tester.tap(find.byKey(const Key('showContact')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('openInApp')));
      expect(opened, ['/registry/customers?customer=cust-1']);
    });
  });
}
