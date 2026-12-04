import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mnscloud_conversations_app/src/conversations/events_watcher.dart';
import 'package:mnscloud_conversations_app/src/conversations/models.dart';

/// Answers the scripted batches (or throws the scripted errors) in order, then hangs like a
/// long-poll with nothing new.
class ScriptedFeed {
  ScriptedFeed(this.script);

  final List<Object> script;
  final List<String?> cursors = [];
  final Completer<void> exhausted = Completer<void>();

  Future<EventsBatch> fetch(String? cursor) async {
    cursors.add(cursor);
    if (script.isEmpty) {
      if (!exhausted.isCompleted) exhausted.complete();
      return Completer<EventsBatch>().future;
    }
    final next = script.removeAt(0);
    if (next is EventsBatch) return next;
    throw next;
  }
}

ConversationChange change(String uuid, [String kind = 'message']) =>
    ConversationChange(conversationUuid: uuid, kind: kind);

void main() {
  test('the first call only learns the cursor, later calls report the changes', () async {
    final feed = ScriptedFeed([
      EventsBatch(cursor: '10', items: [change('old')]),
      EventsBatch(cursor: '11', items: [change('c1'), change('c2', 'conversation')]),
    ]);
    final seen = <List<ConversationChange>>[];
    final watcher = ConversationEventsWatcher(
      fetch: feed.fetch,
      onChange: seen.add,
      onResync: () => fail('no resync expected'),
    )..start();
    await feed.exhausted.future;
    watcher.dispose();

    expect(feed.cursors, [null, '10', '11']);
    expect(seen, hasLength(1));
    expect(seen.single.map((c) => c.conversationUuid), ['c1', 'c2']);
    expect(seen.single.first.isMessage, isTrue);
  });

  test('resync asks for a reload and polling continues with the new cursor', () async {
    final feed = ScriptedFeed([
      const EventsBatch(cursor: '5'),
      const EventsBatch(cursor: '900', resync: true),
    ]);
    var resyncs = 0;
    final watcher = ConversationEventsWatcher(
      fetch: feed.fetch,
      onChange: (_) => fail('an expired cursor carries no items'),
      onResync: () => resyncs++,
    )..start();
    await feed.exhausted.future;
    watcher.dispose();

    expect(resyncs, 1);
    expect(feed.cursors, [null, '5', '900']);
  });

  test('failures back off 5 s doubling up to 60 s and never reach the user', () async {
    final delays = <Duration>[];
    final feed = ScriptedFeed([
      for (var i = 0; i < 6; i++) Exception('offline'),
      const EventsBatch(cursor: '1'),
    ]);
    final watcher = ConversationEventsWatcher(
      fetch: feed.fetch,
      onChange: (_) {},
      onResync: () {},
      pause: (d) async => delays.add(d),
    )..start();
    await feed.exhausted.future;
    watcher.dispose();

    expect(delays.map((d) => d.inSeconds), [5, 10, 20, 40, 60, 60]);
    // A failed call never advances the cursor.
    expect(feed.cursors.take(7).every((c) => c == null), isTrue);
  });

  test('the backoff restarts after a good answer', () async {
    final delays = <Duration>[];
    final feed = ScriptedFeed([
      Exception('x'),
      Exception('x'),
      const EventsBatch(cursor: '1'),
      Exception('x'),
    ]);
    final watcher = ConversationEventsWatcher(
      fetch: feed.fetch,
      onChange: (_) {},
      onResync: () {},
      pause: (d) async => delays.add(d),
    )..start();
    await feed.exhausted.future;
    watcher.dispose();
    expect(delays.map((d) => d.inSeconds), [5, 10, 5]);
  });

  test('a tab hidden longer than the limit pauses; showing it resumes and resyncs', () async {
    final feed = ScriptedFeed([const EventsBatch(cursor: '7')]);
    var resyncs = 0;
    final watcher = ConversationEventsWatcher(
      fetch: feed.fetch,
      onChange: (_) {},
      onResync: () => resyncs++,
      hiddenPause: const Duration(milliseconds: 20),
    )..start();
    await feed.exhausted.future;

    watcher.visibilityChanged(false);
    await Future<void>.delayed(const Duration(milliseconds: 60));
    expect(watcher.paused, isTrue);
    expect(watcher.running, isFalse);

    final before = feed.cursors.length;
    watcher.visibilityChanged(true);
    await pumpEventQueue();
    expect(watcher.paused, isFalse);
    expect(watcher.running, isTrue);
    expect(resyncs, 1);
    // It resumes from the cursor it had.
    expect(feed.cursors.length, before + 1);
    expect(feed.cursors.last, '7');
    watcher.dispose();
  });

  test('a short hide does not pause nor resync', () async {
    final feed = ScriptedFeed([const EventsBatch(cursor: '7')]);
    var resyncs = 0;
    final watcher = ConversationEventsWatcher(
      fetch: feed.fetch,
      onChange: (_) {},
      onResync: () => resyncs++,
      hiddenPause: const Duration(seconds: 30),
    )..start();
    await feed.exhausted.future;

    watcher.visibilityChanged(false);
    watcher.visibilityChanged(true);
    await pumpEventQueue();
    expect(watcher.paused, isFalse);
    expect(watcher.running, isTrue);
    expect(resyncs, 0);
    watcher.dispose();
  });
}
