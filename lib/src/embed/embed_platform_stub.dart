import 'embed_transport.dart';

/// Outside the browser there is no App window to talk to.
EmbedMode currentEmbedMode() => EmbedMode.none;

EmbedTransport? createEmbedTransport(EmbedMode mode) => null;
