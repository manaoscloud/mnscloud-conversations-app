import 'package:flutter_test/flutter_test.dart';
import 'package:mnscloud_conversations_app/src/conversations/action_dialogs.dart';
import 'package:mnscloud_conversations_app/src/conversations/conversations_api.dart';
import 'package:mnscloud_conversations_app/src/conversations/inbox_page.dart';
import 'package:mnscloud_conversations_app/src/conversations/models.dart';
import 'package:mnscloud_conversations_app/src/conversations/presentation.dart';

import 'support/fake_backend.dart';

void main() {
  test('the personal unread count wins over the team counter', () {
    final json = conversationJson('c1', unread: 3)..['CnvUnreadCount'] = 9;
    expect(ConversationItem.fromJson(json)!.unreadCount, 3);
    final noPersonal = conversationJson('c1')
      ..remove('MyUnreadCount')
      ..['CnvUnreadCount'] = 4;
    expect(ConversationItem.fromJson(noPersonal)!.unreadCount, 4);
  });

  test('channel kinds group like the App inbox', () {
    expect(channelGroupOf('whatsapp-cloud'), ChannelGroup.whatsapp);
    expect(channelGroupOf('whatsapp-twilio'), ChannelGroup.whatsapp);
    expect(channelGroupOf('webchat'), ChannelGroup.webchat);
    expect(channelGroupOf('whatever'), ChannelGroup.other);
  });

  test('conversation parses optional support ticket fields defensively', () {
    final conversation = ConversationItem.fromJson(
      conversationJson(
        'ticketed',
        supportTicketUuid: 'ticket-1',
        supportTicketProtocol: 'TKT-0001-0002-0003',
        supportTicketStatus: 'in_progress',
        supportTicketTypeCode: 'service',
      ),
    )!;
    expect(conversation.supportTicketUuid, 'ticket-1');
    expect(conversation.supportTicketProtocol, 'TKT-0001-0002-0003');
    expect(conversation.supportTicketStatus, 'in_progress');
    expect(conversation.supportTicketTypeCode, 'service');

    final withoutTicket = ConversationItem.fromJson(conversationJson('plain'))!;
    expect(withoutTicket.supportTicketUuid, isNull);
    expect(withoutTicket.supportTicketProtocol, isNull);
    expect(withoutTicket.supportTicketStatus, isNull);
    expect(withoutTicket.supportTicketTypeCode, isNull);
  });

  test('the service window: closed, closing soon, or open', () {
    final now = DateTime.utc(2026, 12, 4, 12);
    ConversationItem at(String? ends, {bool? open}) =>
        ConversationItem.fromJson(
          conversationJson('c', windowEndsAt: ends, windowOpen: open),
        )!;
    expect(at('2026-12-04T11:00:00Z').isWindowClosed(now), isTrue);
    expect(at('2026-12-04T13:00:00Z').isWindowClosed(now), isFalse);
    expect(at('2026-12-04T13:00:00Z').isWindowClosing(now: now), isTrue);
    expect(at('2026-12-04T20:00:00Z').isWindowClosing(now: now), isFalse);
    // Without an end the API's own flag decides; channels without a window are never closed.
    expect(at(null, open: false).isWindowClosed(now), isTrue);
    expect(at(null).isWindowClosed(now), isFalse);
  });

  test(
    'a message page is oldest first and keeps the cursor of the older page',
    () {
      final page = MessagePage.fromBody(
        listBody(
          [
            messageJson('m3', 'c', sentAt: '2026-12-04T15:03:00Z'),
            messageJson(
              'm2',
              'b',
              sentAt: '2026-12-04T15:02:00Z',
              direction: 'outbound',
              delivery: 'failed',
            ),
            messageJson(
              'm1',
              'a',
              sentAt: '2026-12-04T15:01:00Z',
              direction: 'internal',
              kind: 'note',
            ),
          ],
          extra: {'nextBefore': 'm1'},
        ),
      );
      expect(page.items.map((m) => m.uuid), ['m1', 'm2', 'm3']);
      expect(page.nextBefore, 'm1');
      expect(page.items[0].isNote, isTrue);
      expect(page.items[1].delivery, MessageDelivery.failed);
      expect(page.items[2].direction, MessageDirection.inbound);
      expect(
        MessagePage.fromBody(listBody([], extra: {'nextBefore': null}))
            .nextBefore,
        isNull,
      );
    },
  );

  test('the events answer parses items, more and resync', () {
    final batch = EventsBatch.fromBody({
      'data': {
        'cursor': 1024,
        'items': [
          {'ConversationCnvUUID': 'c1', 'kind': 'message'},
          {'kind': 'message'},
        ],
        'more': true,
        'resync': false,
      },
    });
    expect(batch.cursor, '1024');
    expect(batch.items.single.conversationUuid, 'c1');
    expect(batch.more, isTrue);
    expect(batch.resync, isFalse);
  });

  test('the unread summary parses the three counters', () {
    final summary = UnreadSummary.fromBody({
      'data': {'assignedUnread': 3, 'unassignedOpen': 5, 'assignedOpen': 8},
    });
    expect(
      (summary.assignedUnread, summary.unassignedOpen, summary.assignedOpen),
      (3, 5, 8),
    );
  });

  test('snooze presets: 1 h, 3 h, tomorrow 08:00 and next Monday 08:00', () {
    // 2026-12-04 is a Friday.
    final presets = snoozePresets(DateTime(2026, 12, 4, 15, 30));
    expect(presets.inOneHour, DateTime(2026, 12, 4, 16, 30));
    expect(presets.inThreeHours, DateTime(2026, 12, 4, 18, 30));
    expect(presets.tomorrow, DateTime(2026, 12, 5, 8));
    expect(presets.nextWeek, DateTime(2026, 12, 7, 8));
    // On a Monday "next Monday" is a week away.
    expect(
      snoozePresets(DateTime(2026, 12, 7, 9)).nextWeek,
      DateTime(2026, 12, 14, 8),
    );
  });

  test('times: HH:mm today, dd/MM HH:mm otherwise', () {
    final now = DateTime(2026, 12, 4, 18);
    expect(formatTime(DateTime(2026, 12, 4, 9, 5), now: now), '09:05');
    expect(formatTime(DateTime(2026, 12, 3, 23, 59), now: now), '03/12 23:59');
    expect(formatTime(null), '');
    expect(formatDateTime(DateTime(2026, 12, 4, 9, 5)), '04/12/2026 09:05');
  });

  test('layout classes follow the page width', () {
    expect(inboxLayoutFor(390), InboxLayout.narrow);
    expect(inboxLayoutFor(719), InboxLayout.narrow);
    expect(inboxLayoutFor(800), InboxLayout.medium);
    expect(inboxLayoutFor(1280), InboxLayout.wide);
  });

  test('"Open in App" goes to the App customers page', () {
    expect(appCustomerPath('abc 1'), '/registry/customers?customer=abc+1');
  });

  test('initials of a name', () {
    expect(initialsOf('Maria Souza'), 'MS');
    expect(initialsOf('maria'), 'MA');
    expect(initialsOf(null), '?');
  });
}
