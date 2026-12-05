import 'dart:async';

import 'package:flutter/foundation.dart';

import '../core/api_client.dart';
import 'conversations_api.dart';
import 'models.dart';

/// Heartbeat period while the page is visible.
const presenceHeartbeatInterval = Duration(seconds: 60);

/// The attendant's own presence (status, mobile duty, capacity, shift end): loaded from
/// `GET /conversations/presence`, saved with `PUT`, kept alive with a heartbeat every 60 s while
/// the page is visible. Hidden pages send nothing (mobile duty keeps eligibility server-side).
class PresenceController extends ChangeNotifier {
  PresenceController({
    required this.api,
    this.interval = presenceHeartbeatInterval,
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  final ConversationsApi api;
  final Duration interval;
  final DateTime Function() _now;

  AgentPresence _presence = const AgentPresence();
  bool _loaded = false;
  bool _saving = false;
  bool _failed = false;
  bool _visible = true;
  bool _started = false;
  bool _disposed = false;
  Timer? _timer;

  AgentPresence get presence => _presence;
  bool get loaded => _loaded;
  bool get saving => _saving;

  /// The last load or save failed (the screen offers a retry).
  bool get failed => _failed;
  PresenceStatus get status => _presence.status;

  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  /// Loads the presence and starts the heartbeat.
  Future<void> start() async {
    _started = true;
    await load();
    _schedule();
  }

  Future<void> load() async {
    try {
      _presence = await api.presence();
      _loaded = true;
      _failed = false;
    } on ApiException catch (error) {
      if (!error.isUnauthorized) _failed = true;
    }
    notifyListeners();
  }

  /// Saves the whole presence (the API upserts it and counts it as a heartbeat).
  Future<bool> save({
    PresenceStatus? status,
    bool? mobileDuty,
    int? capacity,
    DateTime? shiftEndsAt,
    bool clearShift = false,
  }) async {
    final current = _presence;
    _saving = true;
    notifyListeners();
    try {
      _presence = await api.setPresence(
        status: status ?? current.status,
        mobileDuty: mobileDuty ?? current.mobileDuty,
        capacity: (capacity ?? current.capacity).clamp(1, 50),
        shiftEndsAt: clearShift
            ? null
            : _liveShift(shiftEndsAt ?? current.shiftEndsAt),
      );
      _loaded = true;
      _failed = false;
      return true;
    } on ApiException catch (error) {
      if (!error.isUnauthorized) _failed = true;
      return false;
    } finally {
      _saving = false;
      notifyListeners();
    }
  }

  /// A shift end that already passed is never sent again (the server would read it as today's).
  DateTime? _liveShift(DateTime? value) =>
      value != null && value.isAfter(_now()) ? value : null;

  Future<void> heartbeat() async {
    try {
      _presence = await api.heartbeat();
      notifyListeners();
    } on ApiException {
      // The next beat tries again.
    }
  }

  /// Page visibility: beats stop while hidden and one is sent at once when the page returns.
  void visibilityChanged(bool visible) {
    if (visible == _visible) return;
    _visible = visible;
    if (!_started) return;
    if (visible) {
      unawaited(heartbeat());
      _schedule();
    } else {
      _timer?.cancel();
      _timer = null;
    }
  }

  void _schedule() {
    _timer?.cancel();
    if (!_visible || _disposed) return;
    _timer = Timer.periodic(interval, (_) => unawaited(heartbeat()));
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    super.dispose();
  }
}
