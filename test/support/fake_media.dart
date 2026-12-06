import 'dart:async';
import 'dart:typed_data';

import 'package:mnscloud_conversations_app/src/core/media_platform.dart';

/// Browser services of the media feature, scripted by the test.
class FakeMediaPlatform implements MediaPlatform {
  FakeMediaPlatform({this.voice = true});

  final bool voice;

  /// Next file the picker returns (null: the attendant cancels).
  PickedFile? next;

  /// What the last `pickFile` call asked for.
  String? lastAccept;
  bool? lastCapture;

  /// Make `startRecording` fail with this (e.g. [MicrophoneDenied]).
  Object? recordError;
  final FakeRecording recording = FakeRecording();
  int startCount = 0;

  /// When set, `startRecording` waits for it (a permission prompt still open).
  Completer<void>? startGate;

  final List<({String name, int size})> saved = [];
  final List<FakeAudio> audios = [];

  @override
  bool get canRecordVoice => voice;

  @override
  Future<PickedFile?> pickFile({
    required String accept,
    bool capture = false,
  }) async {
    lastAccept = accept;
    lastCapture = capture;
    return next;
  }

  @override
  Future<VoiceRecording> startRecording() async {
    startCount++;
    final error = recordError;
    final gate = startGate;
    if (gate != null) await gate.future;
    if (error != null) throw error;
    return recording;
  }

  @override
  AudioClip openAudio(Uint8List bytes, String contentType) {
    final audio = FakeAudio();
    audios.add(audio);
    return audio;
  }

  @override
  void saveFile(Uint8List bytes, String fileName, String contentType) =>
      saved.add((name: fileName, size: bytes.length));
}

class FakeRecording implements VoiceRecording {
  int durationMs = 4200;
  bool stopped = false;
  bool cancelled = false;

  @override
  Future<VoiceClip> stop() async {
    stopped = true;
    // ASCII only: the fake backend decodes request bodies as text.
    return VoiceClip(
      bytes: Uint8List.fromList('OggS-voice'.codeUnits),
      durationMs: durationMs,
    );
  }

  @override
  Future<void> cancel() async => cancelled = true;
}

class FakeAudio implements AudioClip {
  final StreamController<void> _changes = StreamController<void>.broadcast();
  bool _playing = false;
  Duration _position = Duration.zero;
  bool disposed = false;

  @override
  bool get playing => _playing;
  @override
  bool get failed => false;
  @override
  Duration get position => _position;
  @override
  Duration? get duration => const Duration(seconds: 10);
  @override
  Stream<void> get changes => _changes.stream;

  @override
  Future<void> play() async {
    _playing = true;
    _position = const Duration(seconds: 3);
    _changes.add(null);
  }

  @override
  void pause() {
    _playing = false;
    _changes.add(null);
  }

  @override
  void seek(Duration to) => _position = to;

  @override
  void dispose() {
    disposed = true;
    unawaited(_changes.close());
  }
}
