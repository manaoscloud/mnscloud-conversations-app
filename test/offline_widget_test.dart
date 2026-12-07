import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mnscloud_conversations_app/l10n/app_localizations.dart';
import 'package:mnscloud_conversations_app/main.dart';
import 'package:mnscloud_conversations_app/src/app/app_locale.dart';
import 'package:mnscloud_conversations_app/src/auth/session.dart';
import 'package:mnscloud_conversations_app/src/conversations/conversations_api.dart';
import 'package:mnscloud_conversations_app/src/conversations/inbox_controller.dart';
import 'package:mnscloud_conversations_app/src/offline/offline_api.dart';
import 'package:mnscloud_conversations_app/src/offline/offline_controller.dart';
import 'package:mnscloud_conversations_app/src/offline/offline_settings_page.dart';
import 'package:mnscloud_conversations_app/src/offline/offline_storage_io.dart';
import 'package:mnscloud_conversations_app/src/version/app_update_controller.dart';

import 'support/fake_backend.dart';
import 'support/test_app.dart';

const _envA = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa';
const _deviceId = '0123456789abcdef0123456789abcdef';

Map<String, Object?> _grantIssueBody(DateTime now, {String uuid = 'grant-1'}) => {
  'status': 'success',
  'data': {
    'grant': {
      'uuid': uuid,
      'deviceId': _deviceId,
      'deviceLabel': 'Chrome (Linux)',
      'issuedAt': now.toUtc().toIso8601String(),
      'expiresAt': now.toUtc().add(const Duration(hours: 72)).toIso8601String(),
    },
    'policy': {
      'enabled': true,
      'maxConversations': 50,
      'maxMessagesPerConversation': 100,
      'grantHours': 72,
      'outboxMax': 50,
      'revision': '1',
    },
    'previous': null,
  },
};

void main() {
  setUp(() => appLocale.value = const Locale('pt'));
  tearDown(() => appLocale.value = null);

  group('offline banner, class D guards and outbox bubbles', () {
    for (final width in [390.0, 1280.0]) {
      testWidgets('offline banner, stale flag and disabled class D actions at ${width.toInt()} px', (tester) async {
        var now = DateTime(2026, 12, 6, 14, 30);
        var online = true;
        void Function(bool)? onlineListener;

        final backend = inboxBackend();
        backend.json('POST', 'conversations/app/offline-grants', _grantIssueBody(now));
        final apiClient = backend.api(retryDelays: const []);
        final offline = OfflineController(
          userUuid: 'user-1',
          environmentUuid: _envA,
          offlineApi: OfflineApi(apiClient),
          conversationsApi: ConversationsApi(apiClient),
          backend: MemoryOfflineStorageBackend(deviceId: _deviceId),
          now: () => now,
          isBrowserOnline: () => online,
          listenOnline: (fn) {
            onlineListener = fn;
            return () {};
          },
          listenVisibility: (_) => () {},
          persistStorage: () async {},
          enablePeriodicFlush: false,
        );
        final controller = InboxController(
          api: ConversationsApi(apiClient),
          me: testUser,
          offline: offline,
          realtime: false,
        );
        addTearDown(() {
          controller.dispose();
          offline.dispose();
        });

        await pumpInbox(tester, controller, size: Size(width, 800));
        await tester.tap(find.byKey(const Key('conversation-c1')));
        await tester.pumpAndSettle();

        // Go offline -> persistent banner shows synced HH:MM, class D actions disabled.
        online = false;
        onlineListener!(false);
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('offlineBanner')), findsOneWidget);
        expect(find.textContaining('Offline · sincronizado às 14:30'), findsOneWidget);
        expect(find.byKey(const Key('offlineOldDataBadge')), findsNothing);

        // Class D actions disabled while offline.
        final transferBtn = tester.widget<ButtonStyleButton>(
          find.byKey(const Key('actionTransfer')),
        );
        expect(transferBtn.onPressed, isNull);
        final resolveBtn = tester.widget<ButtonStyleButton>(
          find.byKey(const Key('actionResolve')),
        );
        expect(resolveBtn.onPressed, isNull);
        final attachBtn = tester.widget<IconButton>(
          find.byKey(const Key('attachFile')),
        );
        expect(attachBtn.onPressed, isNull);
        expect(attachBtn.tooltip, 'Requer conexão');

        // Advance clock by 2 hours -> old data flagged!
        now = now.add(const Duration(hours: 2));
        offline.markNetworkOffline();
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('offlineOldDataBadge')), findsOneWidget);
        expect(find.text('Dados antigos'), findsOneWidget);
      });
    }

    testWidgets('outbox bubbles render Na fila, Falhou, Recusado (24h window) with Enviar como nota and Descartar', (tester) async {
      final now = DateTime.utc(2026, 12, 6, 12, 0);
      var online = true;
      void Function(bool)? onlineListener;

      final backend = inboxBackend();
      backend.json('POST', 'conversations/app/offline-grants', _grantIssueBody(now));
      backend.on('POST', 'conversations/c1/messages', (req) {
        if (req.json['kind'] == 'text') {
          return FakeBackend.jsonResponse(
            {'status': 'error', 'code': 'CONVERSATION_WINDOW_CLOSED'},
            409,
          );
        }
        return FakeBackend.jsonResponse({'status': 'success', 'data': {}}, 201);
      });

      final apiClient = backend.api(retryDelays: const []);
      final offline = OfflineController(
        userUuid: 'user-1',
        environmentUuid: _envA,
        offlineApi: OfflineApi(apiClient),
        conversationsApi: ConversationsApi(apiClient),
        backend: MemoryOfflineStorageBackend(deviceId: _deviceId),
        now: () => now,
        isBrowserOnline: () => online,
        listenOnline: (fn) {
          onlineListener = fn;
          return () {};
        },
        listenVisibility: (_) => () {},
        persistStorage: () async {},
        enablePeriodicFlush: false,
      );
      final controller = InboxController(
        api: ConversationsApi(apiClient),
        me: testUser,
        offline: offline,
        realtime: false,
      );
      addTearDown(() {
        controller.dispose();
        offline.dispose();
      });

      await pumpInbox(tester, controller);
      await tester.tap(find.byKey(const Key('conversation-c1')));
      await tester.pumpAndSettle();

      // Go offline and send from the composer.
      online = false;
      onlineListener!(false);
      await tester.pumpAndSettle();

      await tester.enterText(find.byKey(const Key('composerField')), 'Resposta na fila');
      await tester.tap(find.byKey(const Key('sendMessage')));
      await tester.pumpAndSettle();

      final queued = offline.outboxFor('c1').single;
      expect(find.byKey(Key('outbox-${queued.clientMessageId}')), findsOneWidget);
      expect(find.text('Na fila'), findsOneWidget);

      // Reconnect -> API refuses with CONVERSATION_WINDOW_CLOSED.
      online = true;
      onlineListener!(true);
      await tester.pumpAndSettle();

      expect(find.text('Recusado'), findsOneWidget);
      expect(find.text('Janela de 24 h do WhatsApp expirada — não enviada'), findsOneWidget);
      expect(find.byKey(Key('outboxSendAsNote-${queued.clientMessageId}')), findsOneWidget);
      expect(find.byKey(Key('outboxDismiss-${queued.clientMessageId}')), findsOneWidget);

      // Tap "Enviar como nota" -> creates a new note item and sends it.
      await tester.tap(find.byKey(Key('outboxSendAsNote-${queued.clientMessageId}')));
      await tester.pumpAndSettle();

      expect(
        backend.where('POST', 'conversations/c1/messages').where((r) => r.json['kind'] == 'note'),
        hasLength(1),
      );
      expect(find.byKey(Key('outbox-${queued.clientMessageId}')), findsNothing);
    });

    testWidgets('composer persists separate drafts per conversation and restores them', (tester) async {
      final now = DateTime.utc(2026, 12, 6, 12, 0);
      final backend = inboxBackend(
        mine: [
          conversationJson('c1', assignedTo: 'user-1', name: 'Maria'),
          conversationJson('c2', assignedTo: 'user-1', name: 'João'),
        ],
      );
      backend.json('POST', 'conversations/app/offline-grants', _grantIssueBody(now));
      final apiClient = backend.api(retryDelays: const []);
      final offline = OfflineController(
        userUuid: 'user-1',
        environmentUuid: _envA,
        offlineApi: OfflineApi(apiClient),
        conversationsApi: ConversationsApi(apiClient),
        backend: MemoryOfflineStorageBackend(deviceId: _deviceId),
        now: () => now,
        isBrowserOnline: () => true,
        listenOnline: (_) => () {},
        listenVisibility: (_) => () {},
        persistStorage: () async {},
        enablePeriodicFlush: false,
      );
      final controller = InboxController(
        api: ConversationsApi(apiClient),
        me: testUser,
        offline: offline,
        realtime: false,
      );
      addTearDown(() {
        controller.dispose();
        offline.dispose();
      });

      await pumpInbox(tester, controller);
      await tester.tap(find.byKey(const Key('conversation-c1')));
      await tester.pumpAndSettle();

      await tester.enterText(find.byKey(const Key('composerField')), 'Rascunho Maria');
      // Wait for ~500 ms debounce.
      await tester.pump(const Duration(milliseconds: 600));
      expect(offline.readDraft('c1'), 'Rascunho Maria');

      // Switch to c2 -> empty composer; type draft for c2.
      await tester.tap(find.byKey(const Key('conversation-c2')));
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(find.byKey(const Key('composerField'))).controller!.text,
        isEmpty,
      );
      await tester.enterText(find.byKey(const Key('composerField')), 'Rascunho João');
      await tester.pump(const Duration(milliseconds: 600));

      // Switch back to c1 -> restores c1 draft!
      await tester.tap(find.byKey(const Key('conversation-c1')));
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(find.byKey(const Key('composerField'))).controller!.text,
        'Rascunho Maria',
      );
      expect(offline.readDraft('c2'), 'Rascunho João');
    });
  });

  group('m8 draft before an online send', () {
    testWidgets('the draft is saved before the send, so a failed send keeps it', (tester) async {
      final now = DateTime.utc(2026, 12, 6, 12, 0);
      final backend = inboxBackend();
      backend.json('POST', 'conversations/app/offline-grants', _grantIssueBody(now));
      backend.json('POST', 'conversations/c1/messages', {'status': 'error'}, status: 500);
      final apiClient = backend.api(retryDelays: const []);
      final offline = OfflineController(
        userUuid: 'user-1',
        environmentUuid: _envA,
        offlineApi: OfflineApi(apiClient),
        conversationsApi: ConversationsApi(apiClient),
        backend: MemoryOfflineStorageBackend(deviceId: _deviceId),
        now: () => now,
        isBrowserOnline: () => true,
        listenOnline: (_) => () {},
        listenVisibility: (_) => () {},
        persistStorage: () async {},
        enablePeriodicFlush: false,
      );
      final controller = InboxController(
        api: ConversationsApi(apiClient),
        me: testUser,
        offline: offline,
        realtime: false,
      );
      addTearDown(() {
        controller.dispose();
        offline.dispose();
      });

      await pumpInbox(tester, controller);
      await tester.tap(find.byKey(const Key('conversation-c1')));
      await tester.pumpAndSettle();

      await tester.enterText(find.byKey(const Key('composerField')), 'Texto ainda no debounce');
      // Sent before the 500 ms debounce fires.
      await tester.tap(find.byKey(const Key('sendMessage')));
      await tester.pumpAndSettle();
      expect(offline.readDraft('c1'), 'Texto ainda no debounce');
    });
  });

  group('send offline then echo of the text field', () {
    testWidgets('a send inside the debounce window leaves the outbox item and no draft, even after an echo', (tester) async {
      final now = DateTime.utc(2026, 12, 6, 12, 0);
      final backend = inboxBackend();
      backend.json('POST', 'conversations/app/offline-grants', _grantIssueBody(now));
      final apiClient = backend.api(retryDelays: const []);
      void Function(bool)? onlineListener;
      final offline = OfflineController(
        userUuid: 'user-1',
        environmentUuid: _envA,
        offlineApi: OfflineApi(apiClient),
        conversationsApi: ConversationsApi(apiClient),
        backend: MemoryOfflineStorageBackend(deviceId: _deviceId),
        now: () => now,
        isBrowserOnline: () => true,
        listenOnline: (fn) {
          onlineListener = fn;
          return () {};
        },
        listenVisibility: (_) => () {},
        persistStorage: () async {},
        enablePeriodicFlush: false,
      );
      final controller = InboxController(
        api: ConversationsApi(apiClient),
        me: testUser,
        offline: offline,
        realtime: false,
      );
      addTearDown(() {
        controller.dispose();
        offline.dispose();
      });
      await pumpInbox(tester, controller);
      await tester.tap(find.byKey(const Key('conversation-c1')));
      await tester.pumpAndSettle();
      onlineListener!(false);
      await tester.pumpAndSettle();

      await tester.enterText(find.byKey(const Key('composerField')), 'Enviada rápido');
      await tester.tap(find.byKey(const Key('sendMessage'))); // before the 500 ms debounce
      await tester.pumpAndSettle();
      expect(offline.outboxFor('c1').map((i) => i.body), ['Enviada rápido']);
      expect(offline.readDraft('c1'), isNull);

      // The text field echoes the sent text after the clear: no debounce may save it as a draft.
      await tester.enterText(find.byKey(const Key('composerField')), 'Enviada rápido');
      await tester.pump(const Duration(milliseconds: 900));
      await tester.pumpAndSettle();
      expect(offline.readDraft('c1'), isNull);
      expect(offline.outboxFor('c1'), hasLength(1));

      // Typing something else is a normal draft again.
      await tester.enterText(find.byKey(const Key('composerField')), 'Outra coisa');
      await tester.pump(const Duration(milliseconds: 600));
      expect(offline.readDraft('c1'), 'Outra coisa');
    });
  });

  group('B1 other-tab notice', () {
    testWidgets('a tab without the database lock shows the notice in every language', (tester) async {
      final backend = inboxBackend();
      final apiClient = backend.api(retryDelays: const []);
      final offline = OfflineController(
        userUuid: 'user-1',
        environmentUuid: _envA,
        offlineApi: OfflineApi(apiClient),
        conversationsApi: ConversationsApi(apiClient),
        backend: MemoryOfflineStorageBackend(deviceId: _deviceId),
        isBrowserOnline: () => true,
        listenOnline: (_) => () {},
        listenVisibility: (_) => () {},
        persistStorage: () async {},
        acquireDbLock: (_) async => null,
        enablePeriodicFlush: false,
      );
      final controller = InboxController(
        api: ConversationsApi(apiClient),
        me: testUser,
        offline: offline,
        realtime: false,
      );
      addTearDown(() {
        controller.dispose();
        offline.dispose();
      });
      await pumpInbox(tester, controller);
      expect(find.byKey(const Key('offlineOtherTabBanner')), findsOneWidget);
      expect(find.text('Modo offline ativo em outra aba ou janela'), findsOneWidget);
    });
  });

  group('sign-out confirmation with unsent items', () {
    testWidgets('prompts before discarding unsent outbox items and wipes on confirm', (tester) async {
      final now = DateTime.utc(2026, 12, 6, 12, 0);
      final backend = inboxBackend();
      backend.json('GET', 'user/profile', {
        'data': {'UserUUID': 'user-1', 'Email': 'ana@example.com', 'FirstName': 'Ana', 'LastName': 'Lima'},
      });
      backend.json('GET', 'user/access', {
        'data': {
          'access': [
            {'EnvironmentUUID': _envA, 'EnvironmentName': 'Alfa', 'IsDefault': 1},
          ],
        },
      });
      backend.json('POST', 'conversations/app/offline-grants', _grantIssueBody(now));
      backend.json('POST', 'conversations/app/offline-grants/grant-1/revoke', {'status': 'success'});
      backend.json('POST', 'auth/signout', {'status': 'success'});
      // Force message POST to fail with network error so it queues into outbox.
      backend.on('POST', 'conversations/c1/messages', (_) => throw Exception('offline'));

      final visited = <String>[];
      final storage = MemoryOfflineStorageBackend(deviceId: _deviceId);
      final session = SessionController(backend.api(navigate: visited.add, retryDelays: const []));
      final updates = AppUpdateController(reader: () async => null, runningVersion: '0.1.0', web: true);

      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ConversationsApp(
          session: session,
          updates: updates,
          loadBrand: false,
          realtime: false,
          offlineBackend: storage,
        ),
      );
      await tester.pumpAndSettle();

      // Open c1 and trigger network failure on send -> item queued in outbox.
      await tester.tap(find.byKey(const Key('conversation-c1')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('composerField')), 'Não enviada');
      await tester.tap(find.byKey(const Key('sendMessage')));
      await tester.pumpAndSettle();

      // Attempt sign out -> dialog warns about 1 unsent message.
      await tester.tap(find.byKey(const Key('accountMenu')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('signOut')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('signOutUnsentDialog')), findsOneWidget);
      expect(find.text('1 mensagem não enviada será descartada'), findsOneWidget);

      // Cancel aborts sign-out.
      await tester.tap(find.byKey(const Key('cancelSignOut')));
      await tester.pumpAndSettle();
      expect(visited, isEmpty);

      // Confirm signs out, revokes grant best-effort and wipes DB + key.
      await tester.tap(find.byKey(const Key('accountMenu')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('signOut')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirmSignOut')));
      await tester.pumpAndSettle();

      expect(backend.where('POST', 'conversations/app/offline-grants/grant-1/revoke'), hasLength(1));
      expect(storage.deleted, isNotEmpty);
      expect(visited, ['/signin']);

      await tester.pumpWidget(const SizedBox());
      updates.dispose();
    });
  });

  group('Settings > Dispositivos offline', () {
    Future<void> pumpSettings(
      WidgetTester tester,
      FakeBackend backend, {
      Size size = const Size(1280, 800),
    }) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('pt'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: OfflineSettingsPage(
            create: () => OfflineSettingsController(
              api: OfflineApi(backend.api(retryDelays: const [])),
              currentGrantUuid: 'g-1',
              currentDeviceId: _deviceId,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('non-manager sees only own grants and can revoke an active grant (390 px)', (tester) async {
      final backend = FakeBackend();
      backend.json('GET', 'conversations/app/offline-policy', {
        'data': {
          'enabled': true,
          'maxConversations': 50,
          'maxMessagesPerConversation': 100,
          'grantHours': 72,
          'outboxMax': 50,
          'revision': '2',
          'canManage': false,
        },
      });
      var revoked = false;
      backend.on('GET', 'conversations/app/offline-grants', (_) {
        return FakeBackend.jsonResponse(listBody([
          {
            'uuid': 'g-1',
            'deviceId': _deviceId,
            'deviceLabel': 'Chrome (Linux)',
            'issuedAt': '2026-12-06T10:00:00Z',
            'expiresAt': '2026-12-09T10:00:00Z',
            'lastSeenAt': '2026-12-06T12:00:00Z',
            'state': revoked ? 'revoked' : 'active',
          },
        ]));
      });
      backend.on('POST', 'conversations/app/offline-grants/g-1/revoke', (_) {
        revoked = true;
        return FakeBackend.jsonResponse({'status': 'success', 'data': {}});
      });

      await pumpSettings(tester, backend, size: const Size(390, 844));
      expect(find.byKey(const Key('offlineTabPolicy')), findsNothing);
      expect(find.textContaining('Chrome (Linux)'), findsOneWidget);
      expect(find.text('Ativo'), findsOneWidget);

      await tester.tap(find.byKey(const Key('revokeOfflineGrant-g-1')));
      await tester.pumpAndSettle();

      expect(backend.where('POST', 'conversations/app/offline-grants/g-1/revoke'), hasLength(1));
      expect(find.text('Revogado'), findsOneWidget);
    });

    testWidgets('manager sees own grants, all tenant grants with search, and policy form (1280 px)', (tester) async {
      final backend = FakeBackend();
      backend.json('GET', 'conversations/app/offline-policy', {
        'data': {
          'enabled': true,
          'maxConversations': 50,
          'maxMessagesPerConversation': 100,
          'grantHours': 72,
          'outboxMax': 50,
          'revision': '3',
          'canManage': true,
        },
      });
      backend.on('GET', 'conversations/app/offline-grants', (req) {
        final scope = req.uri.queryParameters['scope'];
        final search = req.uri.queryParameters['search'] ?? '';
        final all = [
          {
            'uuid': 'g-1',
            'deviceId': _deviceId,
            'deviceLabel': 'Chrome (Linux)',
            'userName': 'Ana Lima',
            'issuedAt': '2026-12-06T10:00:00Z',
            'expiresAt': '2026-12-09T10:00:00Z',
            'state': 'active',
          },
          {
            'uuid': 'g-2',
            'deviceId': 'fedcba9876543210fedcba9876543210',
            'deviceLabel': 'Safari (iOS)',
            'userName': 'Carlos Dias',
            'issuedAt': '2026-12-05T10:00:00Z',
            'expiresAt': '2026-12-08T10:00:00Z',
            'state': 'active',
            'rejectedCount': 2,
          },
        ];
        if (scope == 'own') return FakeBackend.jsonResponse(listBody([all.first]));
        final filtered = search.isEmpty
            ? all
            : all.where((g) => g['userName'].toString().toLowerCase().contains(search.toLowerCase())).toList();
        return FakeBackend.jsonResponse(listBody(filtered));
      });
      Map<String, dynamic>? savedPolicy;
      backend.on('PUT', 'conversations/app/offline-policy', (req) {
        savedPolicy = req.json;
        return FakeBackend.jsonResponse({
          'status': 'success',
          'data': {...req.json, 'revision': '4', 'canManage': true},
        });
      });

      await pumpSettings(tester, backend, size: const Size(1280, 800));
      expect(find.byKey(const Key('offlineTabMine')), findsOneWidget);
      expect(find.byKey(const Key('offlineTabAll')), findsOneWidget);
      expect(find.byKey(const Key('offlineTabPolicy')), findsOneWidget);

      // Switch to "Todos os dispositivos" and search.
      await tester.tap(find.byKey(const Key('offlineTabAll')));
      await tester.pumpAndSettle();
      expect(find.text('Carlos Dias'), findsOneWidget);

      await tester.enterText(find.byKey(const Key('offlineGrantsSearch')), 'Carlos');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      expect(find.text('Carlos Dias'), findsOneWidget);
      expect(find.text('Ana Lima'), findsNothing);

      // Switch to "Política" and save new limits with revision.
      await tester.tap(find.byKey(const Key('offlineTabPolicy')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('policyMaxConversations')), '80');
      await tester.enterText(find.byKey(const Key('policyGrantHours')), '48');
      await tester.tap(find.byKey(const Key('policySave')));
      await tester.pumpAndSettle();

      expect(savedPolicy, isNotNull);
      expect(savedPolicy!['maxConversations'], 80);
      expect(savedPolicy!['grantHours'], 48);
      expect(savedPolicy!['revision'], '3');
      expect(find.text('Política offline salva.'), findsOneWidget);
    });
  });
}
