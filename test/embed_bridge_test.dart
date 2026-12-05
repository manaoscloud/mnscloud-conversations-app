import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:mnscloud_conversations_app/src/embed/embed_bridge.dart';
import 'package:mnscloud_conversations_app/src/embed/embed_transport.dart';

const appOrigin = 'https://app.example.com';

class FakeTransport implements EmbedTransport {
  final List<Map<String, Object?>> posted = [];
  void Function(EmbedMessage)? listener;
  bool cancelled = false;

  @override
  String get origin => appOrigin;

  @override
  void post(Map<String, Object?> message) => posted.add(message);

  @override
  void Function() listen(void Function(EmbedMessage message) listener) {
    this.listener = listener;
    return () {
      cancelled = true;
      this.listener = null;
    };
  }

  void receive(
    Object? data, {
    String from = appOrigin,
    bool fromPeer = true,
  }) => listener?.call(
    EmbedMessage(origin: from, fromPeer: fromPeer, data: data),
  );
}

Map<String, Object?> command(
  String type, [
  Object? payload,
  Object? channel = embedChannel,
  Object? v = embedVersion,
]) => {'channel': channel, 'v': v, 'type': type, 'payload': payload};

void main() {
  late FakeTransport transport;
  late DateTime clock;
  late List<String> opened;
  late List<String> environments;
  late int focused;

  EmbedBridge make({EmbedMode mode = EmbedMode.app}) {
    return EmbedBridge(
      transport: transport,
      mode: mode,
      commands: EmbedCommands(
        onOpenConversation: opened.add,
        onFocus: () => focused++,
        onEnvironment: environments.add,
      ),
      now: () => clock,
    );
  }

  setUp(() {
    transport = FakeTransport();
    clock = DateTime.utc(2026, 12, 5, 12);
    opened = [];
    environments = [];
    focused = 0;
  });

  group('embed mode', () {
    test('is read from the embed query parameter', () {
      expect(embedModeOf(Uri.parse('https://x/?embed=app')), EmbedMode.app);
      expect(
        embedModeOf(Uri.parse('https://x/?embed=popout')),
        EmbedMode.popout,
      );
      expect(embedModeOf(Uri.parse('https://x/?embed=other')), EmbedMode.none);
      expect(embedModeOf(Uri.parse('https://x/')), EmbedMode.none);
    });

    test('is inert when not embedded (no transport outside the browser)', () {
      expect(EmbedBridge.create(), isNull);
    });

    test('the pop-out has no minimize', () {
      expect(make(mode: EmbedMode.popout).popout, isTrue);
      expect(make().popout, isFalse);
    });
  });

  group('receiving commands', () {
    test('open-conversation, focus and environment reach the handlers', () {
      make();
      transport.receive(command('open-conversation', {'conversationUuid': 'c-1'}));
      transport.receive(command('focus', {}));
      transport.receive(command('focus'));
      transport.receive(command('environment', {'environmentUuid': 'env-1'}));
      expect(opened, ['c-1']);
      expect(focused, 2);
      expect(environments, ['env-1']);
    });

    test('a message from another origin is ignored', () {
      make();
      transport.receive(
        command('open-conversation', {'conversationUuid': 'c-1'}),
        from: 'https://evil.example.com',
      );
      transport.receive(command('focus', {}), from: 'null');
      expect(opened, isEmpty);
      expect(focused, 0);
    });

    test('a message that is not from the expected source is ignored', () {
      make();
      transport.receive(
        command('open-conversation', {'conversationUuid': 'c-1'}),
        fromPeer: false,
      );
      transport.receive(command('focus', {}), fromPeer: false);
      expect(opened, isEmpty);
      expect(focused, 0);
    });

    test('wrong channel, version or type are ignored', () {
      make();
      final payload = {'conversationUuid': 'c-1'};
      transport.receive(command('open-conversation', payload, 'other'));
      transport.receive(command('open-conversation', payload, null));
      transport.receive(command('open-conversation', payload, embedChannel, 2));
      transport.receive(command('open-conversation', payload, embedChannel, '1'));
      transport.receive(command('open-conversation', payload, embedChannel, null));
      transport.receive(command('unknown', payload));
      transport.receive(command('ready', {'version': '1', 'environmentUuid': 'e'}));
      transport.receive(const {'channel': embedChannel, 'v': 1});
      expect(opened, isEmpty);
      expect(focused, 0);
    });

    test('data that is not a message is ignored', () {
      make();
      for (final data in <Object?>[null, 'text', 42, ['a'], true]) {
        transport.receive(data);
      }
      expect(opened, isEmpty);
    });

    test('invalid payloads are ignored', () {
      make();
      transport.receive(command('open-conversation'));
      transport.receive(command('open-conversation', 'c-1'));
      transport.receive(command('open-conversation', {'conversationUuid': 7}));
      transport.receive(command('open-conversation', {'conversationUuid': ''}));
      transport.receive(command('open-conversation', {'conversationUuid': '../x'}));
      transport.receive(command('open-conversation', {'conversationUuid': 'a b'}));
      transport.receive(command('open-conversation', {'conversationUuid': 'x' * 65}));
      transport.receive(command('environment', {'environmentUuid': null}));
      transport.receive(command('environment', {'environmentUuid': '<script>'}));
      transport.receive(command('environment', {}));
      expect(opened, isEmpty);
      expect(environments, isEmpty);
    });

    test('unset handlers and a disposed bridge do nothing', () {
      final bridge = EmbedBridge(transport: transport, mode: EmbedMode.app);
      transport.receive(command('focus', {}));
      bridge.dispose();
      expect(transport.cancelled, isTrue);
      transport.receive(command('focus', {}));
      expect(focused, 0);
    });

    test('commands can be replaced', () {
      final bridge = make();
      bridge.commands = const EmbedCommands();
      transport.receive(command('focus', {}));
      expect(focused, 0);
    });
  });

  group('sending events', () {
    Map<String, Object?> last() => transport.posted.last;

    test('every event carries the channel and the version', () {
      final bridge = make();
      bridge.sendMinimize();
      expect(last(), {
        'channel': 'mnscloud-conversations',
        'v': 1,
        'type': 'minimize',
        'payload': <String, Object?>{},
      });
    });

    test('ready', () {
      make().sendReady(version: '0.1.5', environmentUuid: 'env-1');
      expect(last()['type'], 'ready');
      expect(last()['payload'], {'version': '0.1.5', 'environmentUuid': 'env-1'});
    });

    test('assignment carries only the conversation uuid', () {
      make().sendAssignment('c-9');
      expect(last()['type'], 'assignment');
      expect(last()['payload'], {'conversationUuid': 'c-9'});
    });

    test('open-in-app accepts only the three record kinds', () {
      final bridge = make();
      for (final kind in ['customer', 'crm-contact', 'crm-lead']) {
        expect(bridge.sendOpenInApp(kind, 'u-1'), isTrue);
        expect(last()['type'], 'open-in-app');
        expect(last()['payload'], {'kind': kind, 'uuid': 'u-1'});
      }
      final count = transport.posted.length;
      expect(bridge.sendOpenInApp('conversation', 'u-1'), isFalse);
      expect(bridge.sendOpenInApp('customer', ''), isFalse);
      expect(bridge.sendOpenInApp('customer', 'a/b'), isFalse);
      expect(transport.posted.length, count);
    });

    test('call validates the number and strips formatting', () {
      final bridge = make();
      expect(bridge.sendCall('+5592988887777'), isTrue);
      expect(last()['type'], 'call');
      expect(last()['payload'], {'number': '+5592988887777'});
      expect(bridge.sendCall('0800 123-456'), isTrue);
      expect(last()['payload'], {'number': '0800123456'});
      expect(bridge.sendCall('+55 (92) 98888.7777'), isTrue);
      expect(last()['payload'], {'number': '+559298888' '7777'});
      expect(bridge.sendCall('123'), isTrue);
      expect(bridge.sendCall('1' * 20), isTrue);
      final count = transport.posted.length;
      for (final bad in [
        '',
        '12',
        '1' * 21,
        'abc',
        '12a45',
        '++123',
        '12+34',
        '*123#',
        '+',
        'tel:123456',
        '123\n456',
      ]) {
        expect(bridge.sendCall(bad), isFalse, reason: bad);
      }
      expect(transport.posted.length, count);
    });

    test('unread is sent at once the first time, only on change', () {
      final bridge = make();
      bridge.sendUnread(assignedUnread: 2, unassignedOpen: 1, assignedOpen: 3);
      expect(last()['type'], 'unread');
      expect(last()['payload'], {
        'assignedUnread': 2,
        'unassignedOpen': 1,
        'assignedOpen': 3,
      });
      expect(transport.posted, hasLength(1));
      // Same counters: nothing, even after the interval.
      clock = clock.add(const Duration(seconds: 30));
      bridge.sendUnread(assignedUnread: 2, unassignedOpen: 1, assignedOpen: 3);
      expect(transport.posted, hasLength(1));
    });

    test('unread is throttled to once every 10 s and the latest value wins', () async {
      final bridge = make();
      bridge.sendUnread(assignedUnread: 1, unassignedOpen: 0, assignedOpen: 0);
      expect(transport.posted, hasLength(1));

      clock = clock.add(const Duration(seconds: 3));
      bridge.sendUnread(assignedUnread: 2, unassignedOpen: 0, assignedOpen: 0);
      bridge.sendUnread(assignedUnread: 5, unassignedOpen: 0, assignedOpen: 1);
      expect(transport.posted, hasLength(1));

      // After the interval a new change goes out immediately.
      clock = clock.add(const Duration(seconds: 8));
      bridge.sendUnread(assignedUnread: 6, unassignedOpen: 0, assignedOpen: 1);
      expect(transport.posted, hasLength(2));
      expect(last()['payload'], {
        'assignedUnread': 6,
        'unassignedOpen': 0,
        'assignedOpen': 1,
      });
    });

    testWidgets('a throttled unread is delivered by the timer with the latest value', (
      tester,
    ) async {
      final bridge = make();
      bridge.sendUnread(assignedUnread: 1, unassignedOpen: 0, assignedOpen: 0);
      clock = clock.add(const Duration(seconds: 4));
      bridge.sendUnread(assignedUnread: 4, unassignedOpen: 0, assignedOpen: 0);
      bridge.sendUnread(assignedUnread: 7, unassignedOpen: 1, assignedOpen: 0);
      expect(transport.posted, hasLength(1));
      await tester.pump(const Duration(seconds: 5));
      expect(transport.posted, hasLength(1));
      clock = clock.add(const Duration(seconds: 6));
      await tester.pump(const Duration(seconds: 2));
      expect(transport.posted, hasLength(2));
      expect(transport.posted.last['payload'], {
        'assignedUnread': 7,
        'unassignedOpen': 1,
        'assignedOpen': 0,
      });
      bridge.dispose();
    });

    testWidgets('a change back to the last sent value cancels the pending unread', (
      tester,
    ) async {
      final bridge = make();
      bridge.sendUnread(assignedUnread: 1, unassignedOpen: 0, assignedOpen: 0);
      clock = clock.add(const Duration(seconds: 2));
      bridge.sendUnread(assignedUnread: 3, unassignedOpen: 0, assignedOpen: 0);
      bridge.sendUnread(assignedUnread: 1, unassignedOpen: 0, assignedOpen: 0);
      clock = clock.add(const Duration(seconds: 20));
      await tester.pump(const Duration(seconds: 20));
      expect(transport.posted, hasLength(1));
      bridge.dispose();
    });

    test('no token, cookie, CSRF value or message text in any payload', () {
      final bridge = make();
      bridge.sendReady(version: '0.1.5', environmentUuid: 'env-1');
      bridge.sendUnread(assignedUnread: 1, unassignedOpen: 2, assignedOpen: 3);
      bridge.sendAssignment('c-1');
      bridge.sendOpenInApp('customer', 'u-1');
      bridge.sendCall('+5592988887777');
      bridge.sendMinimize();
      expect(transport.posted, hasLength(6));
      final allowed = {
        'ready': {'version', 'environmentUuid'},
        'unread': {'assignedUnread', 'unassignedOpen', 'assignedOpen'},
        'assignment': {'conversationUuid'},
        'open-in-app': {'kind', 'uuid'},
        'call': {'number'},
        'minimize': <String>{},
      };
      for (final message in transport.posted) {
        expect(message.keys.toSet(), {'channel', 'v', 'type', 'payload'});
        final payload = message['payload']! as Map<String, Object?>;
        expect(payload.keys.toSet(), allowed[message['type']]);
        final text = jsonEncode(message).toLowerCase();
        for (final forbidden in [
          'token',
          'cookie',
          'csrf',
          'authorization',
          'body',
          'text',
          'message"',
        ]) {
          expect(text.contains(forbidden), isFalse, reason: '$forbidden in $text');
        }
      }
    });
  });
}
