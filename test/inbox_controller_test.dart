import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mnscloud_conversations_app/src/conversations/conversations_api.dart';
import 'package:mnscloud_conversations_app/src/conversations/inbox_controller.dart';
import 'package:mnscloud_conversations_app/src/conversations/models.dart';

import 'support/fake_backend.dart';
import 'support/test_app.dart';

Future<List<InboxEvent>> collect(InboxController controller, Future<void> Function() body) async {
  final events = <InboxEvent>[];
  final sub = controller.events.listen(events.add);
  await body();
  await pumpEventQueue();
  await sub.cancel();
  return events;
}

void main() {
  test('tabs ask the API for mine, the queue (open, unassigned) and all', () async {
    final backend = inboxBackend();
    final controller = controllerFor(backend);
    await controller.loadList();
    await controller.setTab(InboxTab.queue);
    await controller.setTab(InboxTab.all);
    final queries = backend.where('GET', 'conversations').map((r) => r.uri.queryParameters).toList();
    expect(queries[0]['assigned'], 'me');
    expect(queries[1]['assigned'], 'unassigned');
    expect(queries[1]['state'], 'open');
    expect(queries[2].containsKey('assigned'), isFalse);
    expect(queries[2].containsKey('state'), isFalse);
    expect(controller.conversations.map((c) => c.uuid), ['c1', 'c2']);
    controller.dispose();
  });

  test('search and account filter reach the query and the stale answer is dropped', () async {
    final backend = inboxBackend();
    final gate = Completer<void>();
    var calls = 0;
    backend.on('GET', 'conversations', (request) async {
      calls++;
      if (calls == 1) await gate.future; // slow first answer
      final search = request.uri.queryParameters['search'];
      return FakeBackend.jsonResponse(
        listBody([conversationJson(search == null ? 'old' : 'new')]),
      );
    });
    final controller = controllerFor(backend);
    final first = controller.loadList();
    await controller.setSearch('maria');
    await controller.setAccount('acc-1');
    gate.complete();
    await first;
    final last = backend.where('GET', 'conversations').last.uri.queryParameters;
    expect(last['search'], 'maria');
    expect(last['accountUUID'], 'acc-1');
    // Only the newest request replaces the list.
    expect(controller.conversations.map((c) => c.uuid), ['new']);
    controller.dispose();
  });

  test('opening a conversation loads the thread oldest first and marks it read', () async {
    final backend = inboxBackend();
    final controller = controllerFor(backend);
    await controller.loadList();
    await controller.select(controller.conversations.first);

    expect(controller.messages.map((m) => m.uuid), ['m1', 'm2']);
    expect(backend.where('POST', 'conversations/c1/read'), hasLength(1));
    expect(controller.selected!.unreadCount, 0);
    expect(controller.conversations.first.unreadCount, 0);
    controller.dispose();
  });

  test('older messages page back with nextBefore and keep the newest at the bottom', () async {
    final backend = inboxBackend();
    backend.on('GET', 'conversations/c1/messages', (request) {
      final before = request.uri.queryParameters['before'];
      if (before == null) {
        return FakeBackend.jsonResponse(listBody([
          messageJson('m4', 'quatro', sentAt: '2026-12-04T15:04:00Z'),
          messageJson('m3', 'três', sentAt: '2026-12-04T15:03:00Z'),
        ], extra: {'nextBefore': 'm3'}));
      }
      expect(before, 'm3');
      return FakeBackend.jsonResponse(listBody([
        messageJson('m2', 'dois', sentAt: '2026-12-04T15:02:00Z'),
        messageJson('m1', 'um', sentAt: '2026-12-04T15:01:00Z'),
      ], extra: {'nextBefore': null}));
    });
    final controller = controllerFor(backend);
    await controller.loadList();
    await controller.select(controller.conversations.first);
    expect(controller.messages.map((m) => m.uuid), ['m3', 'm4']);
    expect(controller.hasOlder, isTrue);

    await controller.loadOlder();
    expect(controller.messages.map((m) => m.uuid), ['m1', 'm2', 'm3', 'm4']);
    expect(controller.hasOlder, isFalse);
    controller.dispose();
  });

  test('a silent refresh keeps the older pages that were loaded', () {
    MessageItem message(String uuid, String at) => MessageItem(
      uuid: uuid,
      body: uuid,
      direction: MessageDirection.inbound,
      delivery: MessageDelivery.received,
      sentAt: DateTime.parse(at),
    );
    final existing = [message('m1', '2026-12-04T10:00:00Z'), message('m2', '2026-12-04T11:00:00Z'), message('m3', '2026-12-04T12:00:00Z')];
    final newest = [message('m3', '2026-12-04T12:00:00Z'), message('m4', '2026-12-04T13:00:00Z')];
    expect(
      InboxController.mergeNewest(existing, newest).map((m) => m.uuid),
      ['m1', 'm2', 'm3', 'm4'],
    );
  });

  test('a retry of the same draft reuses the clientMessageId; a new draft gets a new one', () async {
    final backend = inboxBackend();
    var attempts = 0;
    backend.on('POST', 'conversations/c1/messages', (request) {
      attempts++;
      if (attempts == 1) return FakeBackend.jsonResponse({'message': 'bad'}, 400);
      return FakeBackend.jsonResponse({'data': {}}, 201);
    });
    final controller = controllerFor(backend);
    await controller.loadList();
    await controller.select(controller.conversations.first);

    final events = await collect(controller, () async {
      expect(await controller.send('Olá, tudo bem?'), isFalse);
    });
    expect(events.map((e) => e.notice), [InboxNotice.sendFailed]);
    final firstId = controller.pendingClientMessageId;
    expect(firstId, isNotNull);

    expect(await controller.send('Olá, tudo bem?'), isTrue);
    final sent = backend.where('POST', 'conversations/c1/messages').toList();
    expect(sent, hasLength(2));
    expect(sent[0].json['clientMessageId'], firstId);
    expect(sent[1].json['clientMessageId'], firstId);
    expect(sent[1].json['kind'], 'text');
    expect(sent[1].json['body'], 'Olá, tudo bem?');
    expect(controller.pendingClientMessageId, isNull);

    // The next message is a different draft: another id.
    await controller.send('Outra mensagem');
    final next = backend.where('POST', 'conversations/c1/messages').last;
    expect(next.json['clientMessageId'], isNot(firstId));
    controller.dispose();
  });

  test('a closed 24 h window (409) switches the composer to internal notes', () async {
    final backend = inboxBackend();
    backend.json('POST', 'conversations/c1/messages', {
      'status': 'error',
      'code': windowClosedCode,
      'message': 'window closed',
    }, status: 409);
    final controller = controllerFor(backend);
    await controller.loadList();
    await controller.select(controller.conversations.first);
    expect(controller.replyKind, ReplyKind.reply);

    final events = await collect(controller, () async {
      expect(await controller.send('Posso ajudar?'), isFalse);
    });
    expect(events.single.notice, InboxNotice.windowClosed);
    expect(controller.replyKind, ReplyKind.note);

    backend.json('POST', 'conversations/c1/messages', {'data': {}}, status: 201);
    expect(await controller.send('Posso ajudar?'), isTrue);
    expect(backend.where('POST', 'conversations/c1/messages').last.json['kind'], 'note');
    controller.dispose();
  });

  test('a conversation whose window already ended opens in note mode', () async {
    final backend = inboxBackend(
      mine: [conversationJson('c1', assignedTo: 'user-1', windowEndsAt: '2020-01-01T00:00:00Z')],
    );
    final controller = controllerFor(backend);
    await controller.loadList();
    await controller.select(controller.conversations.first);
    expect(controller.replyKind, ReplyKind.note);
    controller.dispose();
  });

  test('take, resolve, reopen, snooze, priority and transfer send the seen revision', () async {
    final backend = inboxBackend();
    // Every accepted update bumps the revision, in the list and in the answer.
    var revision = 1;
    Map<String, Object?> current() => conversationJson(
      'c2',
      name: 'João Alves',
      kind: 'telegram',
      revision: revision,
    );
    backend.on('GET', 'conversations', (_) => FakeBackend.jsonResponse(listBody([current()])));
    backend.on('PUT', 'conversations/c2', (_) {
      revision++;
      return FakeBackend.jsonResponse({'data': current()});
    });
    final controller = controllerFor(backend);
    await controller.loadList();
    await controller.setTab(InboxTab.queue);
    await controller.select(controller.conversations.first);
    expect(controller.selected!.uuid, 'c2');

    await controller.take();
    var put = backend.where('PUT', 'conversations/c2').last.json;
    expect(put, {'CnvRevision': 1, 'AssignedUserUsrUUID': 'user-1', 'CnvState': 'open'});
    // The answer carries the new revision, used by the next action.
    expect(controller.selected!.revision, 2);

    await controller.resolve();
    put = backend.where('PUT', 'conversations/c2').last.json;
    expect(put, {'CnvRevision': 2, 'CnvState': 'resolved'});

    await controller.reopen();
    expect(backend.where('PUT', 'conversations/c2').last.json['CnvState'], 'open');

    final until = DateTime.utc(2026, 12, 5, 11);
    await controller.snooze(until);
    put = backend.where('PUT', 'conversations/c2').last.json;
    expect(put['CnvState'], 'snoozed');
    expect(put['CnvSnoozedUntil'], '2026-12-05T11:00:00.000Z');

    await controller.setPriority(ConversationPriority.urgent);
    expect(backend.where('PUT', 'conversations/c2').last.json['CnvPriority'], 'urgent');

    await controller.transfer(const Assignee(uuid: 'user-9', name: 'Bia'));
    expect(backend.where('PUT', 'conversations/c2').last.json['AssignedUserUsrUUID'], 'user-9');

    await controller.transfer(const Assignee(uuid: 'team-1', name: 'Suporte', isTeam: true));
    put = backend.where('PUT', 'conversations/c2').last.json;
    expect(put['SupportTeamStmUUID'], 'team-1');
    expect(put['AssignedUserUsrUUID'], isNull);
    expect(put.containsKey('AssignedUserUsrUUID'), isTrue);
    controller.dispose();
  });

  test('a 409 revision conflict reloads the conversation and tells the user', () async {
    final backend = inboxBackend();
    backend.json('PUT', 'conversations/c1', {
      'status': 'error',
      'code': 'CONVERSATION_CONFLICT',
    }, status: 409);
    final fresh = conversationJson('c1', assignedTo: 'user-2', revision: 5);
    backend.json('GET', 'conversations/c1', {'data': fresh});
    final controller = controllerFor(backend);
    await controller.loadList();
    await controller.select(controller.conversations.first);
    // From now on the server has the other attendant's change, in the list too.
    backend.on('GET', 'conversations', (_) => FakeBackend.jsonResponse(listBody([fresh])));
    final listCalls = backend.where('GET', 'conversations').length;

    final events = await collect(controller, () async {
      expect(await controller.resolve(), isFalse);
    });
    expect(events.map((e) => e.notice), [InboxNotice.conflict]);
    expect(controller.selected!.revision, 5);
    expect(backend.where('GET', 'conversations').length, greaterThan(listCalls));
    expect(backend.where('GET', 'conversations/c1/messages').length, greaterThan(1));
    controller.dispose();
  });

  test('other failures say the action failed', () async {
    final backend = inboxBackend();
    backend.on('PUT', 'conversations/c1', (_) => http.Response('{}', 400));
    final controller = controllerFor(backend);
    await controller.loadList();
    await controller.select(controller.conversations.first);
    final events = await collect(controller, () async {
      expect(await controller.take(), isFalse);
    });
    expect(events.single.notice, InboxNotice.actionFailed);
    controller.dispose();
  });

  test('a change of the open conversation reloads lists and thread; resync does too', () async {
    final backend = inboxBackend();
    final controller = controllerFor(backend);
    await controller.loadList();
    await controller.select(controller.conversations.first);
    backend.json('GET', 'conversations/c1', {'data': conversationJson('c1', assignedTo: 'user-1')});
    final lists = backend.where('GET', 'conversations').length;
    final threads = backend.where('GET', 'conversations/c1/messages').length;

    controller.handleChanges([const ConversationChange(conversationUuid: 'c1', kind: 'message')]);
    await pumpEventQueue();
    expect(backend.where('GET', 'conversations').length, greaterThan(lists));
    expect(backend.where('GET', 'conversations/c1/messages').length, greaterThan(threads));

    // A change of another conversation leaves the open thread alone.
    final threadsNow = backend.where('GET', 'conversations/c1/messages').length;
    controller.handleChanges([const ConversationChange(conversationUuid: 'c2', kind: 'message')]);
    await pumpEventQueue();
    expect(backend.where('GET', 'conversations/c1/messages').length, threadsNow);

    await controller.resync();
    expect(backend.where('GET', 'conversations/c1/messages').length, greaterThan(threadsNow));
    controller.dispose();
  });

  test('the unread summary feeds the tab counters', () async {
    final backend = inboxBackend();
    final controller = controllerFor(backend);
    await controller.refreshUnread();
    expect(controller.unread.assignedUnread, 2);
    expect(controller.unread.unassignedOpen, 1);
    controller.dispose();
  });
}
