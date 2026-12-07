import 'dart:async';
import 'dart:js_interop';

import 'package:web/web.dart' as web;

import 'owner_channel_stub.dart';

export 'owner_channel_stub.dart' show OwnerChannel;

class _WebOwnerChannel implements OwnerChannel {
  _WebOwnerChannel(String name) : _channel = web.BroadcastChannel(name) {
    _channel.onmessage = ((web.MessageEvent event) {
      final data = event.data;
      if (data != null && data.isA<JSString>() && !_messages.isClosed) {
        _messages.add((data as JSString).toDart);
      }
    }).toJS;
  }

  final web.BroadcastChannel _channel;
  final StreamController<String> _messages = StreamController<String>.broadcast();

  @override
  Stream<String> get messages => _messages.stream;

  @override
  void post(String message) => _channel.postMessage(message.toJS);

  @override
  void close() {
    _channel.close();
    unawaited(_messages.close());
  }
}

OwnerChannel? openOwnerChannel(String name) {
  try {
    return _WebOwnerChannel(name);
  } catch (_) {
    return null;
  }
}
