import 'dart:async';

import 'models.dart';

typedef EventsFetcher = Future<EventsBatch> Function(String? cursor);

/// Client of the inbox push gateway, the Dart twin of the App's `watchConversationChanges`:
/// long-polls `GET /conversations/events`, reports the changed conversations and, when the
/// cursor expired (`resync`), asks the owner to reload its lists and the open thread.
///
/// - The first call has no cursor: the server answers the current one at once and nothing is
///   reported (there is nothing to compare with).
/// - A failure waits [retryMin], doubling up to [retryMax], and nothing is shown to the user.
/// - A tab hidden for more than [hiddenPause] stops the polling; showing it again resumes and
///   resyncs (the cursor may have expired meanwhile).
class ConversationEventsWatcher {
  ConversationEventsWatcher({
    required this._fetch,
    required this.onChange,
    required this.onResync,
    this.retryMin = const Duration(seconds: 5),
    this.retryMax = const Duration(seconds: 60),
    this.hiddenPause = const Duration(minutes: 5),
    Future<void> Function(Duration)? pause,
  }) : _pause = pause ?? Future<void>.delayed;

  final EventsFetcher _fetch;
  final void Function(List<ConversationChange> changes) onChange;
  final void Function() onResync;
  final Duration retryMin;
  final Duration retryMax;
  final Duration hiddenPause;
  final Future<void> Function(Duration) _pause;

  String? _cursor;
  int _generation = 0;
  bool _running = false;
  bool _paused = false;
  bool _disposed = false;
  Timer? _hiddenTimer;

  bool get running => _running;

  /// True while polling is suspended because the tab stayed hidden.
  bool get paused => _paused;

  String? get cursor => _cursor;

  void start() {
    if (_running || _disposed) return;
    _running = true;
    _paused = false;
    unawaited(_loop(++_generation));
  }

  void stop() {
    _running = false;
    _generation++;
    _hiddenTimer?.cancel();
  }

  void dispose() {
    _disposed = true;
    stop();
  }

  /// Page visibility: hidden for longer than [hiddenPause] pauses, visible resumes.
  void visibilityChanged(bool visible) {
    if (_disposed) return;
    if (!visible) {
      _hiddenTimer?.cancel();
      _hiddenTimer = Timer(hiddenPause, _suspend);
      return;
    }
    _hiddenTimer?.cancel();
    if (_paused) {
      _paused = false;
      _running = true;
      unawaited(_loop(++_generation));
      onResync();
    }
  }

  void _suspend() {
    if (!_running) return;
    _running = false;
    _paused = true;
    _generation++;
  }

  bool _alive(int generation) => _running && generation == _generation;

  Future<void> _loop(int generation) async {
    var retry = retryMin;
    while (_alive(generation)) {
      try {
        final batch = await _fetch(_cursor);
        if (!_alive(generation)) return;
        if (batch.resync) onResync();
        if (_cursor != null && batch.items.isNotEmpty) onChange(batch.items);
        _cursor = batch.cursor ?? _cursor ?? '0';
        retry = retryMin;
      } on Object {
        if (!_alive(generation)) return;
        await _pause(retry);
        retry = retry * 2 > retryMax ? retryMax : retry * 2;
      }
    }
  }
}
