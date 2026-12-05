import 'dart:typed_data';

import 'media_platform_stub.dart'
    if (dart.library.js_interop) 'media_platform_web.dart'
    as impl;

/// A file chosen by the attendant (picker or camera).
class PickedFile {
  const PickedFile({
    required this.bytes,
    required this.name,
    required this.contentType,
  });

  final Uint8List bytes;
  final String name;
  final String contentType;
}

/// A finished voice note: Ogg/Opus bytes and how long it is.
class VoiceClip {
  const VoiceClip({required this.bytes, required this.durationMs});

  final Uint8List bytes;
  final int durationMs;
}

/// A recording in progress. [stop] finishes it; [cancel] throws it away.
abstract class VoiceRecording {
  Future<VoiceClip> stop();
  Future<void> cancel();
}

/// The browser refused the microphone (the attendant denied the permission).
class MicrophoneDenied implements Exception {
  const MicrophoneDenied();
}

/// This browser cannot record Ogg/Opus (no microphone API or the encoder did not load).
class VoiceUnsupported implements Exception {
  const VoiceUnsupported();
}

/// Playback of one audio message (an `<audio>` element on the web).
abstract class AudioClip {
  bool get playing;
  bool get failed;
  Duration get position;
  Duration? get duration;

  /// Fires on every state change (play, pause, time, metadata, error).
  Stream<void> get changes;

  Future<void> play();
  void pause();
  void seek(Duration to);
  void dispose();
}

/// Browser services of the media feature. Native and test builds use the inert stub; tests
/// replace [mediaPlatform] with a fake.
abstract class MediaPlatform {
  /// Microphone plus encoder are available (the voice button is hidden otherwise).
  bool get canRecordVoice;

  /// Opens the file picker. [capture] asks the camera on mobile browsers. Must be called from the
  /// tap handler itself (browsers only open the picker on a user gesture). Null when cancelled.
  Future<PickedFile?> pickFile({required String accept, bool capture = false});

  /// Starts recording Ogg/Opus. Call from the tap/press itself so the microphone permission
  /// prompt belongs to the gesture. Throws [MicrophoneDenied] or [VoiceUnsupported].
  Future<VoiceRecording> startRecording();

  AudioClip openAudio(Uint8List bytes, String contentType);

  /// Saves [bytes] as a download with [fileName].
  void saveFile(Uint8List bytes, String fileName, String contentType);
}

/// Replaced by tests.
MediaPlatform mediaPlatform = impl.createMediaPlatform();
