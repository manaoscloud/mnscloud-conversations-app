import 'dart:convert';

/// Minimal "last session" hint kept next to the wrapped database key (IndexedDB, never
/// `localStorage`): enough to boot the offline inbox from the encrypted cache when the session
/// check cannot reach the server. No tokens, no cookies.
class SessionHint {
  const SessionHint({
    required this.userUuid,
    required this.environmentUuid,
    this.displayName = '',
    this.environmentName = '',
    this.locale = '',
  });

  final String userUuid;
  final String environmentUuid;
  final String displayName;
  final String environmentName;
  final String locale;

  String toJsonString() => jsonEncode({
    'userUuid': userUuid,
    'environmentUuid': environmentUuid,
    'displayName': displayName,
    'environmentName': environmentName,
    'locale': locale,
  });

  static SessionHint? parse(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    try {
      final data = jsonDecode(raw);
      if (data is! Map) return null;
      final user = data['userUuid']?.toString() ?? '';
      final env = data['environmentUuid']?.toString() ?? '';
      if (user.isEmpty || env.isEmpty) return null;
      return SessionHint(
        userUuid: user,
        environmentUuid: env,
        displayName: data['displayName']?.toString() ?? '',
        environmentName: data['environmentName']?.toString() ?? '',
        locale: data['locale']?.toString() ?? '',
      );
    } catch (_) {
      return null;
    }
  }
}
