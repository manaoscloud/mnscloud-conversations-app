import '../core/ids.dart';

/// Path of this client on the tenant domain: where a notification click lands.
const clientPath = '/conversations-app/';

/// A notification click: `/conversations-app/?conversation=<uuid>&environment=<uuid>`. Only
/// identifiers travel in the link, never message text.
class DeepLink {
  const DeepLink({required this.conversationUuid, this.environmentUuid});

  final String conversationUuid;
  final String? environmentUuid;

  /// The link of [uri] (absolute, or a path), or null when it does not name a conversation. The
  /// host is never used: the link always opens in the current origin.
  static DeepLink? parse(Uri uri) {
    final conversation = normalizeUuid(uri.queryParameters['conversation']);
    if (conversation == null) return null;
    return DeepLink(
      conversationUuid: conversation,
      environmentUuid: normalizeUuid(uri.queryParameters['environment']),
    );
  }

  /// Parses a click target as the service worker sends it (path or URL); null when invalid.
  static DeepLink? parseUrl(String url) {
    final uri = Uri.tryParse(url);
    return uri == null ? null : parse(uri);
  }

  /// Same-origin path to return to after the sign-in.
  String get path {
    final environment = environmentUuid;
    final query = <String, String>{
      'conversation': conversationUuid,
      if (environment != null) 'environment': environment,
    };
    return Uri(path: clientPath, queryParameters: query).toString();
  }

  @override
  bool operator ==(Object other) =>
      other is DeepLink &&
      other.conversationUuid == conversationUuid &&
      other.environmentUuid == environmentUuid;

  @override
  int get hashCode => Object.hash(conversationUuid, environmentUuid);
}
