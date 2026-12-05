import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mnscloud_conversations_app/l10n/app_localizations.dart';
import 'package:mnscloud_conversations_app/main.dart';
import 'package:mnscloud_conversations_app/src/app/app_shell.dart';
import 'package:mnscloud_conversations_app/src/app/app_locale.dart';
import 'package:mnscloud_conversations_app/src/auth/session.dart';
import 'package:mnscloud_conversations_app/src/conversations/conversations_api.dart';
import 'package:mnscloud_conversations_app/src/conversations/models.dart';
import 'package:mnscloud_conversations_app/src/conversations/presence_controller.dart';
import 'package:mnscloud_conversations_app/src/conversations/presence_widgets.dart';
import 'package:mnscloud_conversations_app/src/core/browser.dart' as browser;
import 'package:mnscloud_conversations_app/src/embed/embed_bridge.dart';
import 'package:mnscloud_conversations_app/src/version/app_update_controller.dart';

import 'embed_bridge_test.dart' show FakeTransport;
import 'support/fake_backend.dart';
import 'support/test_app.dart';

const phone = Size(390, 844);
const desktop = Size(1280, 800);

String inSeconds(int seconds) =>
    DateTime.now().toUtc().add(Duration(seconds: seconds)).toIso8601String();

FakeBackend presenceBackend({
  Map<String, Object?>? presence,
  List<Object?>? mine,
}) {
  final backend = inboxBackend(mine: mine);
  var current = presence ?? presenceJson();
  backend.on(
    'GET',
    'conversations/presence',
    (_) => FakeBackend.jsonResponse({'data': current}),
  );
  backend.on('PUT', 'conversations/presence', (request) {
    final body = request.json;
    current = presenceJson(
      status: body['status'] as String,
      mobileDuty: body['mobileDuty'] as bool,
      capacity: body['capacity'] as int,
      shiftEndsAt: body['shiftEndsAt'] as String?,
    );
    return FakeBackend.jsonResponse({'data': current});
  });
  backend.on(
    'POST',
    'conversations/presence/heartbeat',
    (_) => FakeBackend.jsonResponse({'data': current}),
  );
  backend.json('GET', 'conversations/presence/team', {
    'data': {
      'items': [
        {
          'AgentUserUUID': 'user-9',
          'Name': 'Bia Nunes',
          'CvpStatus': 'busy',
          'CvpCapacity': 5,
          'OpenAssigned': 2,
          'Eligible': false,
        },
      ],
    },
  });
  return backend;
}

Future<void> pumpScreen(
  WidgetTester tester,
  PresenceController controller,
  Size size,
) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      locale: const Locale('pt'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: PresenceScreen(controller: controller),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  group('models and helpers', () {
    test('AgentPresence reads the contract fields and clamps the capacity', () {
      final p = AgentPresence.fromJson({
        'CvpStatus': 'busy',
        'CvpMobileDuty': 1,
        'CvpCapacity': 99,
        'CvpShiftEndsAt': '2026-12-05T21:00:00Z',
        'OpenAssigned': 3,
        'Eligible': 0,
      });
      expect(p.status, PresenceStatus.busy);
      expect(p.mobileDuty, isTrue);
      expect(p.capacity, 50);
      expect(p.shiftEndsAt!.toUtc(), DateTime.utc(2026, 12, 5, 21));
      expect(p.openAssigned, 3);
      expect(p.eligible, isFalse);
      expect(AgentPresence.fromJson(null).status, PresenceStatus.offline);
    });

    test('ConversationItem reads OfferExpiresAt and AssigneePresence', () {
      final item = ConversationItem.fromJson(
        conversationJson(
          'c1',
          assignedTo: 'user-1',
          offerExpiresAt: '2026-12-05T10:00:00Z',
        )..['AssigneePresence'] = 'available',
      )!;
      expect(item.offerExpiresAt!.toUtc(), DateTime.utc(2026, 12, 5, 10));
      expect(item.assigneePresence, 'available');
      expect(item.copyWith(clearOffer: true).offerExpiresAt, isNull);
    });

    test('offerCountdown is m:ss and never negative', () {
      final now = DateTime.utc(2026, 12, 5, 10);
      expect(
        offerCountdown(now.add(const Duration(seconds: 105)), now),
        '1:45',
      );
      expect(offerCountdown(now.add(const Duration(seconds: 5)), now), '0:05');
      expect(
        offerCountdown(now.subtract(const Duration(seconds: 5)), now),
        '0:00',
      );
    });

    test('shiftEndFor picks the next occurrence of the local time', () {
      final now = DateTime(2026, 12, 5, 10, 30);
      expect(
        shiftEndFor(const TimeOfDay(hour: 18, minute: 0), now),
        DateTime(2026, 12, 5, 18),
      );
      expect(
        shiftEndFor(const TimeOfDay(hour: 8, minute: 0), now),
        DateTime(2026, 12, 6, 8),
      );
    });
  });

  group('API and controller', () {
    test(
      'setPresence sends the contract body with the shift end in UTC',
      () async {
        final backend = presenceBackend();
        final api = ConversationsApi(backend.api());
        await api.setPresence(
          status: PresenceStatus.away,
          mobileDuty: true,
          capacity: 7,
          shiftEndsAt: DateTime.utc(2026, 12, 5, 21, 30),
        );
        final body = backend.where('PUT', 'conversations/presence').single.json;
        expect(body, {
          'status': 'away',
          'mobileDuty': true,
          'capacity': 7,
          'shiftEndsAt': '2026-12-05T21:30:00.000Z',
        });
        await api.setPresence(
          status: PresenceStatus.offline,
          mobileDuty: false,
          capacity: 1,
        );
        expect(
          backend
              .where('PUT', 'conversations/presence')
              .last
              .json['shiftEndsAt'],
          isNull,
        );
      },
    );

    test('accept and team presence use their routes', () async {
      final backend = presenceBackend();
      backend.json('POST', 'conversations/c1/accept', {
        'data': conversationJson('c1', assignedTo: 'user-1'),
      });
      final api = ConversationsApi(backend.api());
      final item = await api.accept('c1');
      expect(item?.uuid, 'c1');
      final team = await api.teamPresence(accountUuid: 'acc-1');
      expect(team.single.name, 'Bia Nunes');
      expect(team.single.status, PresenceStatus.busy);
      expect(
        backend
            .where('GET', 'conversations/presence/team')
            .single
            .uri
            .queryParameters['accountUUID'],
        'acc-1',
      );
    });

    testWidgets('heartbeat every 60 s while visible, none while hidden', (
      tester,
    ) async {
      final backend = presenceBackend();
      final controller = PresenceController(
        api: ConversationsApi(backend.api()),
      );
      await controller.start();
      expect(backend.where('GET', 'conversations/presence'), hasLength(1));
      int beats() =>
          backend.where('POST', 'conversations/presence/heartbeat').length;

      await tester.pump(const Duration(seconds: 59));
      expect(beats(), 0);
      await tester.pump(const Duration(seconds: 1));
      expect(beats(), 1);
      await tester.pump(const Duration(seconds: 60));
      expect(beats(), 2);

      controller.visibilityChanged(false);
      await tester.pump(const Duration(seconds: 180));
      expect(beats(), 2);

      controller.visibilityChanged(true);
      await tester.pump();
      expect(beats(), 3);
      await tester.pump(const Duration(seconds: 60));
      expect(beats(), 4);
      controller.dispose();
    });

    test('a past shift end is never sent again (null instead)', () async {
      final now = DateTime.utc(2026, 12, 5, 12);
      final backend = presenceBackend(
        presence: presenceJson(shiftEndsAt: '2026-12-04T21:00:00Z'),
      );
      final controller = PresenceController(
        api: ConversationsApi(backend.api()),
        now: () => now,
      );
      addTearDown(controller.dispose);
      await controller.load();
      await controller.save(status: PresenceStatus.busy);
      expect(
        backend.where('PUT', 'conversations/presence').last.json['shiftEndsAt'],
        isNull,
      );
      await controller.save(shiftEndsAt: DateTime.utc(2026, 12, 5, 18));
      expect(
        backend.where('PUT', 'conversations/presence').last.json['shiftEndsAt'],
        '2026-12-05T18:00:00.000Z',
      );
    });

    testWidgets('the status screen shows no end time for a past shift', (
      tester,
    ) async {
      final backend = presenceBackend(
        presence: presenceJson(shiftEndsAt: '2026-12-04T21:00:00Z'),
      );
      final controller = PresenceController(
        api: ConversationsApi(backend.api()),
      );
      addTearDown(controller.dispose);
      await controller.load();
      await pumpScreen(tester, controller, desktop);
      expect(find.text('Sem horário de término'), findsOneWidget);
      expect(find.byKey(const Key('shiftClear')), findsNothing);
    });

    test('a failed save is reported and keeps the previous presence', () async {
      final backend = presenceBackend();
      backend.json('PUT', 'conversations/presence', {
        'code': 'CONVERSATION_PRESENCE_CAPACITY_INVALID',
      }, status: 400);
      final controller = PresenceController(
        api: ConversationsApi(backend.api()),
      );
      addTearDown(controller.dispose);
      await controller.load();
      expect(await controller.save(capacity: 8), isFalse);
      expect(controller.failed, isTrue);
      expect(controller.presence.capacity, 5);
    });
  });

  for (final size in [phone, desktop]) {
    group('status screen at ${size.width.toInt()} px', () {
      testWidgets('status, mobile duty, capacity and shift save through PUT', (
        tester,
      ) async {
        final backend = presenceBackend();
        final controller = PresenceController(
          api: ConversationsApi(backend.api()),
        );
        addTearDown(controller.dispose);
        await controller.load();
        await pumpScreen(tester, controller, size);

        expect(find.text('Status e preferências'), findsOneWidget);
        expect(find.text('Plantão no celular'), findsOneWidget);
        expect(find.textContaining('app fechado'), findsOneWidget);
        expect(
          tester.widget<Text>(find.byKey(const Key('capacityValue'))).data,
          '5',
        );
        expect(find.text('Sem horário de término'), findsOneWidget);

        await tester.tap(find.byKey(const Key('presence-status-busy')));
        await tester.pumpAndSettle();
        expect(
          backend.where('PUT', 'conversations/presence').last.json['status'],
          'busy',
        );

        await tester.tap(find.byKey(const Key('mobileDutyToggle')));
        await tester.pumpAndSettle();
        expect(
          backend
              .where('PUT', 'conversations/presence')
              .last
              .json['mobileDuty'],
          true,
        );

        await tester.tap(find.byKey(const Key('capacityPlus')));
        await tester.pumpAndSettle();
        expect(
          backend.where('PUT', 'conversations/presence').last.json['capacity'],
          6,
        );
        expect(
          tester.widget<Text>(find.byKey(const Key('capacityValue'))).data,
          '6',
        );

        await tester.tap(find.byKey(const Key('shiftPick')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('OK'));
        await tester.pumpAndSettle();
        final shift =
            backend
                    .where('PUT', 'conversations/presence')
                    .last
                    .json['shiftEndsAt']
                as String;
        expect(shift.endsWith('Z'), isTrue);
        final local = DateTime.parse(shift).toLocal();
        expect([local.hour, local.minute], [18, 0]);
        expect(find.byKey(const Key('shiftClear')), findsOneWidget);

        await tester.tap(find.byKey(const Key('shiftClear')));
        await tester.pumpAndSettle();
        expect(
          backend
              .where('PUT', 'conversations/presence')
              .last
              .json['shiftEndsAt'],
          isNull,
        );
        expect(tester.takeException(), isNull);
      });

      testWidgets('the capacity stepper stops at 1 and 50', (tester) async {
        final backend = presenceBackend(presence: presenceJson(capacity: 1));
        final controller = PresenceController(
          api: ConversationsApi(backend.api()),
        );
        addTearDown(controller.dispose);
        await controller.load();
        await pumpScreen(tester, controller, size);
        expect(
          tester
              .widget<IconButton>(find.byKey(const Key('capacityMinus')))
              .onPressed,
          isNull,
        );

        await controller.save(capacity: 50);
        await tester.pumpAndSettle();
        expect(
          tester
              .widget<IconButton>(find.byKey(const Key('capacityPlus')))
              .onPressed,
          isNull,
        );
      });
    });
  }

  group('offers and transfer', () {
    testWidgets(
      '1280 px: the tile and the thread header show the countdown and Aceitar',
      (tester) async {
        final offered = conversationJson(
          'c1',
          assignedTo: 'user-1',
          offerExpiresAt: inSeconds(105),
        );
        final backend = presenceBackend(mine: [offered]);
        backend.json('GET', 'conversations/c1', {'data': offered});
        var accepted = false;
        backend.on('POST', 'conversations/c1/accept', (_) {
          accepted = true;
          return FakeBackend.jsonResponse({
            'data': conversationJson('c1', assignedTo: 'user-1'),
          });
        });
        backend.on('GET', 'conversations', (request) {
          final assigned = request.uri.queryParameters['assigned'];
          final items = assigned == 'me'
              ? [
                  accepted
                      ? conversationJson('c1', assignedTo: 'user-1')
                      : offered,
                ]
              : [];
          return FakeBackend.jsonResponse(listBody(items));
        });
        final controller = controllerFor(backend);
        addTearDown(controller.dispose);
        await pumpInbox(tester, controller);

        expect(find.textContaining('Aguardando aceite · 1:4'), findsOneWidget);
        await tester.tap(find.byKey(const Key('conversation-c1')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('threadOffer')), findsOneWidget);
        expect(find.textContaining('Aguardando aceite'), findsNWidgets(2));

        await tester.tap(find.byKey(const Key('offerAccept-c1')).last);
        await tester.pumpAndSettle();
        expect(backend.where('POST', 'conversations/c1/accept'), hasLength(1));
        expect(find.textContaining('Aguardando aceite'), findsNothing);
        expect(find.text('Conversa aceita.'), findsOneWidget);
      },
    );

    testWidgets('390 px: the offer fits the tile and the thread header', (
      tester,
    ) async {
      final offered = conversationJson(
        'c1',
        assignedTo: 'user-1',
        offerExpiresAt: inSeconds(100),
      );
      final backend = presenceBackend(mine: [offered]);
      backend.json('GET', 'conversations/c1', {'data': offered});
      final controller = controllerFor(backend);
      addTearDown(controller.dispose);
      await pumpInbox(tester, controller, size: phone);
      expect(find.byKey(const Key('offerAccept-c1')), findsOneWidget);
      await tester.tap(find.byKey(const Key('conversation-c1')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('threadOffer')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'an expired offer hides Aceitar, says so and refreshes again after the sweep',
      (tester) async {
        var clock = DateTime.now();
        final expires = clock.add(const Duration(seconds: 3));
        final offered = conversationJson(
          'c1',
          assignedTo: 'user-1',
          offerExpiresAt: expires.toUtc().toIso8601String(),
        );
        final backend = presenceBackend(mine: [offered]);
        final controller = controllerFor(backend);
        addTearDown(controller.dispose);
        final item = ConversationItem.fromJson(offered)!;
        Future<void> pumpBanner(ConversationItem value) => tester.pumpWidget(
          MaterialApp(
            locale: const Locale('pt'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              body: OfferBanner(
                conversation: value,
                controller: controller,
                now: () => clock,
              ),
            ),
          ),
        );
        await pumpBanner(item);
        int lists() => backend.where('GET', 'conversations').length;
        final base = lists();
        expect(find.byKey(const Key('offerAccept-c1')), findsOneWidget);

        clock = expires.add(const Duration(seconds: 1));
        await tester.pump(const Duration(seconds: 1));
        await tester.pump();
        expect(find.byKey(const Key('offerAccept-c1')), findsNothing);
        expect(find.text('Oferta expirada'), findsOneWidget);
        expect(lists(), base + 1);

        clock = clock.add(const Duration(seconds: 10));
        await tester.pump(const Duration(seconds: 10));
        expect(lists(), base + 1);
        clock = clock.add(const Duration(seconds: 11));
        await tester.pump(const Duration(seconds: 11));
        await tester.pump();
        expect(lists(), base + 2);

        // The same State reused for a new offer starts over.
        final fresh = clock.add(const Duration(seconds: 100));
        await pumpBanner(
          ConversationItem.fromJson(
            conversationJson(
              'c1',
              assignedTo: 'user-1',
              offerExpiresAt: fresh.toUtc().toIso8601String(),
            ),
          )!,
        );
        expect(find.byKey(const Key('offerAccept-c1')), findsOneWidget);
        clock = fresh.add(const Duration(seconds: 1));
        await tester.pump(const Duration(seconds: 1));
        await tester.pump();
        expect(lists(), base + 3);
      },
    );

    testWidgets('an offer that is not mine shows nothing', (tester) async {
      final other = conversationJson(
        'c1',
        assignedTo: 'user-9',
        offerExpiresAt: inSeconds(100),
      );
      final backend = presenceBackend(mine: [other]);
      final controller = controllerFor(backend);
      addTearDown(controller.dispose);
      await pumpInbox(tester, controller);
      expect(find.byKey(const Key('offerAccept-c1')), findsNothing);
    });

    testWidgets('a 409 on accept explains that the offer is gone', (
      tester,
    ) async {
      final mine = conversationJson(
        'c1',
        assignedTo: 'user-1',
        offerExpiresAt: inSeconds(100),
      );
      final backend2 = presenceBackend(mine: [mine]);
      backend2.json('POST', 'conversations/c1/accept', {
        'code': 'CONVERSATION_OFFER_NOT_YOURS',
      }, status: 409);
      final controller2 = controllerFor(backend2);
      addTearDown(controller2.dispose);
      await pumpInbox(tester, controller2);
      await tester.tap(find.byKey(const Key('offerAccept-c1')));
      await tester.pumpAndSettle();
      expect(find.text('Esta oferta não é mais sua.'), findsOneWidget);
    });

    testWidgets('transfer dialog shows the presence dot of each member', (
      tester,
    ) async {
      final backend = presenceBackend();
      backend.json(
        'GET',
        'conversations/members',
        listBody([
          {'UsrUUID': 'user-9', 'UsrName': 'Bia Nunes'},
        ]),
      );
      final controller = controllerFor(backend);
      addTearDown(controller.dispose);
      await pumpInbox(tester, controller);
      await tester.tap(find.byKey(const Key('conversation-c1')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('actionTransfer')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('presence-user-9')), findsOneWidget);
      expect(
        tester
            .widget<PresenceDot>(find.byKey(const Key('presence-user-9')))
            .status,
        PresenceStatus.busy,
      );
    });
  });

  group('header chip', () {
    Future<AppUpdateController> pumpApp(
      WidgetTester tester,
      FakeBackend backend,
      Size size,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final session = SessionController(backend.api());
      final updates = AppUpdateController(
        reader: () async => null,
        runningVersion: '0.1.0',
        web: true,
      );
      await tester.pumpWidget(
        ConversationsApp(
          session: session,
          updates: updates,
          loadBrand: false,
          realtime: false,
        ),
      );
      await tester.pumpAndSettle();
      return updates;
    }

    FakeBackend shellBackend() {
      final backend = presenceBackend(presence: presenceJson(status: 'busy'));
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
            {
              'EnvironmentUUID': 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa',
              'EnvironmentName': 'Alfa',
            },
          ],
        },
      });
      return backend;
    }

    setUp(() {
      appLocale.value = const Locale('pt');
      browser.writeLocal(environmentKeyFor('user-1'), null);
    });
    tearDown(() => appLocale.value = null);

    testWidgets(
      '1280 px: the chip shows the status and opens the status screen',
      (tester) async {
        final backend = shellBackend();
        final updates = await pumpApp(tester, backend, desktop);
        expect(
          tester.widget<Text>(find.byKey(const Key('presenceChipLabel'))).data,
          'Ocupado',
        );
        await tester.tap(find.byKey(const Key('presenceChip')));
        await tester.pumpAndSettle();
        expect(find.text('Status e preferências'), findsOneWidget);
        await tester.tap(find.byKey(const Key('presence-status-available')));
        await tester.pumpAndSettle();
        await tester.tap(find.byType(BackButton));
        await tester.pumpAndSettle();
        expect(
          tester.widget<Text>(find.byKey(const Key('presenceChipLabel'))).data,
          'Disponível',
        );
        await tester.pumpWidget(const SizedBox());
        updates.dispose();
      },
    );

    testWidgets(
      '390 px: the chip is a dot with a tooltip and the header does not overflow',
      (tester) async {
        final backend = shellBackend();
        final updates = await pumpApp(tester, backend, phone);
        expect(find.byKey(const Key('presenceChipLabel')), findsNothing);
        expect(find.byTooltip('Status: Ocupado'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
        updates.dispose();
      },
    );

    testWidgets('embed mode shows the same chip', (tester) async {
      final backend = shellBackend();
      tester.view.physicalSize = const Size(400, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final session = SessionController(backend.api());
      await session.start();
      final bridge = EmbedBridge(
        transport: FakeTransport(),
        mode: EmbedMode.app,
      );
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('pt'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: AppShell(session: session, realtime: false, embed: bridge),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('presenceChip')), findsOneWidget);
      await tester.tap(find.byKey(const Key('presenceChip')));
      await tester.pumpAndSettle();
      expect(find.text('Status e preferências'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });
  });
}
