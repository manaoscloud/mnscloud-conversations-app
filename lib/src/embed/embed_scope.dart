import 'package:flutter/widgets.dart';

import 'embed_bridge.dart';

/// Makes the embed bridge (null when the page is not embedded) available to the widgets below.
class EmbedScope extends InheritedWidget {
  const EmbedScope({super.key, required this.bridge, required super.child});

  final EmbedBridge? bridge;

  /// The bridge of the nearest scope, or null when not embedded.
  static EmbedBridge? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<EmbedScope>()?.bridge;

  @override
  bool updateShouldNotify(EmbedScope oldWidget) => bridge != oldWidget.bridge;
}
