/// One named channel shared by every tab of a database. Messages are JSON strings; a channel
/// never delivers its own messages back to itself.
abstract interface class OwnerChannel {
  Stream<String> get messages;
  void post(String message);
  void close();
}

/// No cross-tab messaging outside the web.
OwnerChannel? openOwnerChannel(String name) => null;
