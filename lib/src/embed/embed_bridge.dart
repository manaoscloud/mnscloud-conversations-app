import 'dart:async';

import 'embed_platform.dart';
import 'embed_transport.dart';

export 'embed_transport.dart' show EmbedMode, EmbedMessage, EmbedTransport;

/// Bridge protocol `mnscloud-conversations` v1 between the App and this client.
const embedChannel = 'mnscloud-conversations';
const embedVersion = 1;

/// Minimum spacing of `unread` events.
const unreadInterval = Duration(seconds: 10);

final RegExp _phonePattern = RegExp(r'^\+?[0-9]{3,20}$');
final RegExp _identifierPattern = RegExp(r'^[0-9A-Za-z][0-9A-Za-z_-]{0,63}$');

const _recordKinds = {'customer', 'crm-contact', 'crm-lead'};

typedef UnreadCounts = ({int assignedUnread, int unassignedOpen, int assignedOpen});

/// Commands of the App (App to client). Unset handlers ignore the command.
class EmbedCommands {
  const EmbedCommands({
    this.onOpenConversation,
    this.onFocus,
    this.onEnvironment,
  });

  final void Function(String conversationUuid)? onOpenConversation;
  final void Function()? onFocus;
  final void Function(String environmentUuid)? onEnvironment;
}

/// Implements the protocol in both directions for the client. It never carries a token, cookie,
/// CSRF value or message text: only identifiers, counters and a phone number the user clicked.
class EmbedBridge {
  EmbedBridge({
    required this.transport,
    required this.mode,
    EmbedCommands commands = const EmbedCommands(),
    DateTime Function()? now,
  }) : _commands = commands,
       _now = now ?? DateTime.now {
    _cancel = transport.listen(_onMessage);
  }

  final EmbedTransport transport;
  final EmbedMode mode;
  final DateTime Function() _now;
  EmbedCommands _commands;
  void Function()? _cancel;

  /// A pop-out window has no minimize button.
  bool get popout => mode == EmbedMode.popout;

  set commands(EmbedCommands value) => _commands = value;

  /// A bridge for this page, or null when it is not embedded (the bridge is inert).
  static EmbedBridge? create() {
    final mode = currentEmbedMode();
    final transport = createEmbedTransport(mode);
    if (transport == null) return null;
    return EmbedBridge(transport: transport, mode: mode);
  }

  void dispose() {
    _unreadTimer?.cancel();
    _unreadTimer = null;
    _cancel?.call();
    _cancel = null;
  }

  // ---- Receive ------------------------------------------------------------------------------

  void _onMessage(EmbedMessage message) {
    if (message.origin != transport.origin || !message.fromPeer) return;
    final data = message.data;
    if (data is! Map) return;
    if (data['channel'] != embedChannel || data['v'] != embedVersion) return;
    final payload = data['payload'];
    final fields = payload is Map ? payload : const <Object?, Object?>{};
    switch (data['type']) {
      case 'open-conversation':
        final uuid = _identifier(fields['conversationUuid']);
        if (uuid != null) _commands.onOpenConversation?.call(uuid);
      case 'focus':
        _commands.onFocus?.call();
      case 'environment':
        final uuid = _identifier(fields['environmentUuid']);
        if (uuid != null) _commands.onEnvironment?.call(uuid);
      default:
        break;
    }
  }

  static String? _identifier(Object? value) =>
      value is String && _identifierPattern.hasMatch(value) ? value : null;

  // ---- Send ---------------------------------------------------------------------------------

  void _send(String type, [Map<String, Object?> payload = const {}]) {
    transport.post({
      'channel': embedChannel,
      'v': embedVersion,
      'type': type,
      'payload': payload,
    });
  }

  void sendReady({required String version, required String environmentUuid}) =>
      _send('ready', {'version': version, 'environmentUuid': environmentUuid});

  void sendAssignment(String conversationUuid) =>
      _send('assignment', {'conversationUuid': conversationUuid});

  /// Returns false when [kind] or [uuid] is not valid (nothing is sent).
  bool sendOpenInApp(String kind, String uuid) {
    if (!_recordKinds.contains(kind) || _identifier(uuid) == null) return false;
    _send('open-in-app', {'kind': kind, 'uuid': uuid});
    return true;
  }

  /// Click-to-call. Spaces, dashes, dots and parentheses are dropped; false when the rest is not a
  /// phone number (nothing is sent).
  bool sendCall(String number) {
    final cleaned = number.replaceAll(RegExp(r'[\s().-]'), '');
    if (!_phonePattern.hasMatch(cleaned)) return false;
    _send('call', {'number': cleaned});
    return true;
  }

  void sendMinimize() => _send('minimize');

  // ---- Unread (on change, at most every 10 s) -------------------------------------------------

  UnreadCounts? _lastSentUnread;
  UnreadCounts? _pendingUnread;
  DateTime? _lastUnreadAt;
  Timer? _unreadTimer;

  void sendUnread({
    required int assignedUnread,
    required int unassignedOpen,
    required int assignedOpen,
  }) {
    final summary = (
      assignedUnread: assignedUnread,
      unassignedOpen: unassignedOpen,
      assignedOpen: assignedOpen,
    );
    if (summary == _lastSentUnread) {
      _pendingUnread = null;
      _unreadTimer?.cancel();
      _unreadTimer = null;
      return;
    }
    _pendingUnread = summary;
    final last = _lastUnreadAt;
    final wait = last == null
        ? Duration.zero
        : unreadInterval - _now().difference(last);
    if (wait <= Duration.zero) {
      _flushUnread();
    } else {
      _unreadTimer ??= Timer(wait, _flushUnread);
    }
  }

  void _flushUnread() {
    _unreadTimer?.cancel();
    _unreadTimer = null;
    final summary = _pendingUnread;
    if (summary == null) return;
    _pendingUnread = null;
    _lastSentUnread = summary;
    _lastUnreadAt = _now();
    _send('unread', {
      'assignedUnread': summary.assignedUnread,
      'unassignedOpen': summary.unassignedOpen,
      'assignedOpen': summary.assignedOpen,
    });
  }
}
