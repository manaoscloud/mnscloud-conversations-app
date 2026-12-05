import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

import 'media_platform.dart';

MediaPlatform createMediaPlatform() => _WebMediaPlatform();

/// Same-origin, vendored (`web/vendor/opus-recorder/`, MIT; see its README). Relative to the
/// document `<base href>`, so it works under `/conversations-app/`.
const _recorderScript = 'vendor/opus-recorder/recorder.min.js';
const _encoderWorker = 'vendor/opus-recorder/encoderWorker.min.js';

class _WebMediaPlatform implements MediaPlatform {
  _WebMediaPlatform() {
    if (canRecordVoice) unawaited(_loadRecorder());
  }

  Future<bool>? _loaded;

  /// Loads the encoder script once, ahead of the first press so the gesture stays synchronous.
  Future<bool> _loadRecorder() => _loaded ??= _inject();

  Future<bool> _inject() {
    if (globalContext.has('Recorder')) return Future<bool>.value(true);
    final done = Completer<bool>();
    final script = web.document.createElement('script') as web.HTMLScriptElement
      ..src = _recorderScript;
    script.addEventListener(
      'load',
      ((web.Event _) => done.complete(true)).toJS,
    );
    script.addEventListener(
      'error',
      ((web.Event _) => done.complete(false)).toJS,
    );
    web.document.head!.appendChild(script);
    return done.future;
  }

  @override
  bool get canRecordVoice {
    try {
      final JSObject navigator = web.window.navigator;
      return navigator.has('mediaDevices') &&
          (globalContext.has('AudioContext') ||
              globalContext.has('webkitAudioContext')) &&
          globalContext.has('WebAssembly');
    } catch (_) {
      return false;
    }
  }

  @override
  Future<PickedFile?> pickFile({required String accept, bool capture = false}) {
    final done = Completer<PickedFile?>();
    final input = web.document.createElement('input') as web.HTMLInputElement
      ..type = 'file'
      ..accept = accept;
    if (capture) input.setAttribute('capture', 'environment');
    Future<void> read() async {
      final file = input.files?.item(0);
      if (file == null) {
        done.complete(null);
        return;
      }
      try {
        final buffer = await file.arrayBuffer().toDart;
        done.complete(
          PickedFile(
            bytes: buffer.toDart.asUint8List(),
            name: file.name,
            contentType: file.type,
          ),
        );
      } catch (_) {
        done.complete(null);
      }
    }

    input.addEventListener(
      'change',
      ((web.Event _) {
        unawaited(read());
      }).toJS,
    );
    input.addEventListener(
      'cancel',
      ((web.Event _) {
        if (!done.isCompleted) done.complete(null);
      }).toJS,
    );
    input.click();
    return done.future;
  }

  @override
  Future<VoiceRecording> startRecording() async {
    if (!canRecordVoice) throw const VoiceUnsupported();
    if (!await _loadRecorder()) throw const VoiceUnsupported();
    final options = JSObject()
      ..['encoderPath'] = _encoderWorker.toJS
      ..['numberOfChannels'] = 1.toJS
      ..['encoderSampleRate'] = 48000.toJS
      ..['encoderApplication'] = 2048.toJS
      ..['streamPages'] = false.toJS
      ..['mediaTrackConstraints'] = true.toJS;
    final recorder = globalContext
        .getProperty<JSFunction>('Recorder'.toJS)
        .callAsConstructor<JSObject>(options);
    final data = Completer<Uint8List>();
    recorder['ondataavailable'] = ((JSUint8Array bytes) {
      if (!data.isCompleted) data.complete(bytes.toDart);
    }).toJS;
    try {
      final started = recorder.callMethod<JSAny?>('start'.toJS);
      if (started.isA<JSPromise<JSAny?>>()) {
        await (started as JSPromise<JSAny?>).toDart;
      }
    } catch (error) {
      final text = error.toString();
      if (text.contains('NotAllowed') ||
          text.contains('Permission') ||
          text.contains('SecurityError')) {
        throw const MicrophoneDenied();
      }
      throw const VoiceUnsupported();
    }
    return _WebRecording(recorder, data.future);
  }

  @override
  AudioClip openAudio(Uint8List bytes, String contentType) =>
      _WebAudio(_objectUrl(bytes, contentType));

  @override
  void saveFile(Uint8List bytes, String fileName, String contentType) {
    final url = _objectUrl(bytes, contentType);
    final link = web.document.createElement('a') as web.HTMLAnchorElement
      ..href = url
      ..download = fileName;
    web.document.body!.appendChild(link);
    link.click();
    link.remove();
    Timer(const Duration(seconds: 10), () => web.URL.revokeObjectURL(url));
  }
}

String _objectUrl(Uint8List bytes, String contentType) =>
    web.URL.createObjectURL(
      web.Blob([bytes.toJS].toJS, web.BlobPropertyBag(type: contentType)),
    );

class _WebRecording implements VoiceRecording {
  _WebRecording(this._recorder, this._data) : _clock = Stopwatch()..start();

  final JSObject _recorder;
  final Future<Uint8List> _data;
  final Stopwatch _clock;

  void _halt() {
    _clock.stop();
    try {
      _recorder.callMethod<JSAny?>('stop'.toJS);
    } catch (_) {
      // Already stopped.
    }
  }

  @override
  Future<VoiceClip> stop() async {
    _halt();
    final bytes = await _data.timeout(const Duration(seconds: 10));
    return VoiceClip(bytes: bytes, durationMs: _clock.elapsedMilliseconds);
  }

  @override
  Future<void> cancel() async {
    _halt();
    unawaited(_data.then<void>((_) {}, onError: (_) {}));
  }
}

class _WebAudio implements AudioClip {
  _WebAudio(this._url) : _element = web.HTMLAudioElement() {
    _element
      ..src = _url
      ..preload = 'metadata';
    for (final name in const [
      'play',
      'pause',
      'ended',
      'timeupdate',
      'loadedmetadata',
      'durationchange',
    ]) {
      _element.addEventListener(
        name,
        ((web.Event _) => _changes.add(null)).toJS,
      );
    }
    _element.addEventListener(
      'error',
      ((web.Event _) {
        _failed = true;
        _changes.add(null);
      }).toJS,
    );
  }

  final String _url;
  final web.HTMLAudioElement _element;
  final StreamController<void> _changes = StreamController<void>.broadcast();
  bool _failed = false;

  @override
  bool get playing => !_element.paused && !_element.ended;
  @override
  bool get failed => _failed;
  @override
  Duration get position =>
      Duration(milliseconds: (_element.currentTime * 1000).round());
  @override
  Duration? get duration {
    final seconds = _element.duration;
    if (seconds.isNaN || seconds.isInfinite) return null;
    return Duration(milliseconds: (seconds * 1000).round());
  }

  @override
  Stream<void> get changes => _changes.stream;

  @override
  Future<void> play() async {
    try {
      await _element.play().toDart;
    } catch (_) {
      _failed = true;
      _changes.add(null);
    }
  }

  @override
  void pause() => _element.pause();

  @override
  void seek(Duration to) => _element.currentTime = to.inMilliseconds / 1000;

  @override
  void dispose() {
    _element.pause();
    web.URL.revokeObjectURL(_url);
    unawaited(_changes.close());
  }
}
