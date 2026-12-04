import 'package:flutter/foundation.dart';

/// True while the attendant has an unsent message in the composer. The update notice keeps
/// "Update now" disabled meanwhile: the app never reloads on top of a message being written.
final ValueNotifier<bool> composerActive = ValueNotifier<bool>(false);
