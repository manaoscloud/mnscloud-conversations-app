/// How the page is embedded (`?embed=app` inside the App dock iframe, `?embed=popout` in a window
/// the App opened); anything else is [none] and the bridge is inert.
enum EmbedMode { none, app, popout }

EmbedMode embedModeOf(Uri uri) => switch (uri.queryParameters['embed']) {
  'app' => EmbedMode.app,
  'popout' => EmbedMode.popout,
  _ => EmbedMode.none,
};

/// A `message` event as the bridge needs it: where it came from and its data.
class EmbedMessage {
  const EmbedMessage({
    required this.origin,
    required this.fromPeer,
    required this.data,
  });

  final String origin;

  /// `event.source` is the App window (the parent when embedded, the opener in a pop-out).
  final bool fromPeer;

  /// The structured-cloned data converted to Dart (maps, lists, strings, numbers).
  final Object? data;
}

/// The `window.postMessage` plumbing, replaceable in tests.
abstract class EmbedTransport {
  /// `window.location.origin`: the only origin messages are accepted from and sent to.
  String get origin;

  /// Posts [message] to the App window with the page origin as target origin.
  void post(Map<String, Object?> message);

  /// Starts listening; returns the cancel function.
  void Function() listen(void Function(EmbedMessage message) listener);
}
