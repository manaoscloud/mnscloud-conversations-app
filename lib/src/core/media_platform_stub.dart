import 'dart:async';
import 'dart:typed_data';

import 'media_platform.dart';

MediaPlatform createMediaPlatform() => _StubMediaPlatform();

class _StubMediaPlatform implements MediaPlatform {
  @override
  bool get canRecordVoice => false;

  @override
  Future<PickedFile?> pickFile({
    required String accept,
    bool capture = false,
  }) async => null;

  @override
  Future<VoiceRecording> startRecording() async =>
      throw const VoiceUnsupported();

  @override
  AudioClip openAudio(Uint8List bytes, String contentType) => _InertAudio();

  @override
  void saveFile(Uint8List bytes, String fileName, String contentType) {}
}

class _InertAudio implements AudioClip {
  @override
  bool get playing => false;
  @override
  bool get failed => false;
  @override
  Duration get position => Duration.zero;
  @override
  Duration? get duration => null;
  @override
  Stream<void> get changes => const Stream<void>.empty();
  @override
  Future<void> play() async {}
  @override
  void pause() {}
  @override
  void seek(Duration to) {}
  @override
  void dispose() {}
}
