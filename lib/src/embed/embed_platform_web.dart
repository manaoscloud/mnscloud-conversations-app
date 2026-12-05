import 'dart:js_interop';

import 'package:web/web.dart' as web;

import 'embed_transport.dart';

EmbedMode currentEmbedMode() => embedModeOf(Uri.base);

/// The App window: the parent of the dock iframe, or the opener of a pop-out.
web.Window? _peer(EmbedMode mode) {
  switch (mode) {
    case EmbedMode.app:
      final parent = web.window.parent;
      if (parent == null || parent.strictEquals(web.window).toDart) {
        return null;
      }
      return parent;
    case EmbedMode.popout:
      final opener = web.window.opener;
      return opener != null && opener.isA<web.Window>()
          ? opener as web.Window
          : null;
    case EmbedMode.none:
      return null;
  }
}

EmbedTransport? createEmbedTransport(EmbedMode mode) {
  final peer = _peer(mode);
  return peer == null ? null : _WebTransport(peer);
}

class _WebTransport implements EmbedTransport {
  _WebTransport(this._peer);

  final web.Window _peer;

  @override
  String get origin => web.window.location.origin;

  @override
  void post(Map<String, Object?> message) {
    try {
      _peer.postMessage(message.jsify(), origin.toJS);
    } catch (_) {
      // The App window may be gone (closed pop-out).
    }
  }

  @override
  void Function() listen(void Function(EmbedMessage message) listener) {
    final callback = ((web.MessageEvent event) {
      final source = event.source;
      listener(
        EmbedMessage(
          origin: event.origin,
          fromPeer: source != null && source.strictEquals(_peer).toDart,
          data: event.data.dartify(),
        ),
      );
    }).toJS;
    web.window.addEventListener('message', callback);
    return () => web.window.removeEventListener('message', callback);
  }
}
