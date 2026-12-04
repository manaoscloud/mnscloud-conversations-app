import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mnscloud_conversations_app/l10n/app_localizations.dart';
import 'package:mnscloud_conversations_app/src/auth/session.dart';
import 'package:mnscloud_conversations_app/src/conversations/conversations_api.dart';
import 'package:mnscloud_conversations_app/src/conversations/inbox_controller.dart';
import 'package:mnscloud_conversations_app/src/conversations/inbox_page.dart';

import 'fake_backend.dart';

const testUser = SessionUser(
  uuid: 'user-1',
  email: 'ana@example.com',
  firstName: 'Ana',
  lastName: 'Lima',
);

/// Backend with a small inbox: two conversations and one message thread.
FakeBackend inboxBackend({
  List<Object?>? mine,
  List<Object?>? queue,
  List<Object?>? all,
}) {
  final backend = FakeBackend();
  final first = conversationJson('c1', assignedTo: 'user-1', unread: 2);
  final second = conversationJson(
    'c2',
    name: 'João Alves',
    kind: 'telegram',
    lastMessage: 'Quero cancelar',
  );
  backend.on('GET', 'conversations', (request) {
    final assigned = request.uri.queryParameters['assigned'];
    final items = switch (assigned) {
      'me' => mine ?? [first],
      'unassigned' => queue ?? [second],
      _ => all ?? [first, second],
    };
    return FakeBackend.jsonResponse(listBody(items));
  });
  backend.json('GET', 'conversations/accounts', listBody([]));
  backend.json('GET', 'conversations/quick-replies', listBody([]));
  backend.json('GET', 'conversations/members', listBody([]));
  backend.json('GET', 'support/teams', listBody([]));
  backend.json('GET', 'conversations/unread-summary', {
    'data': {'assignedUnread': 2, 'unassignedOpen': 1, 'assignedOpen': 1},
  });
  backend.json('GET', 'conversations/c1/messages', listBody([
    messageJson('m2', 'Pode me ajudar?', sentAt: '2026-12-04T15:05:00Z'),
    messageJson('m1', 'Olá', sentAt: '2026-12-04T15:00:00Z'),
  ], extra: {'nextBefore': null}));
  backend.json('GET', 'conversations/c2/messages', listBody([
    messageJson('m3', 'Quero cancelar'),
  ]));
  backend.json('POST', 'conversations/c1/read', {'status': 'success'});
  backend.json('POST', 'conversations/c2/read', {'status': 'success'});
  return backend;
}

InboxController controllerFor(FakeBackend backend, {String? company}) {
  return InboxController(
    api: ConversationsApi(backend.api()),
    me: testUser,
    company: company ?? 'Empresa Teste',
    realtime: false,
  );
}

/// Pumps the inbox at [size] (logical pixels) in Portuguese, inside a Scaffold.
Future<void> pumpInbox(
  WidgetTester tester,
  InboxController controller, {
  Size size = const Size(1280, 800),
  Locale locale = const Locale('pt'),
  void Function(String path)? openInApp,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      locale: locale,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: InboxPage(controller: controller, openInApp: openInApp),
      ),
    ),
  );
  await tester.pumpAndSettle();
}
