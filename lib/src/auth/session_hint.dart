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
    this.csrfHash = '',
  });

  final String userUuid;
  final String environmentUuid;
  final String displayName;
  final String environmentName;
  final String locale;

  /// SHA-256 (hex) of the `mnscloud_csrf` cookie of the session that wrote the hint. The cookie is
  /// new on every sign-in and gone after sign-out, so the hint is only honoured in that session.
  final String csrfHash;

  String toJsonString() => jsonEncode({
    'userUuid': userUuid,
    'environmentUuid': environmentUuid,
    'displayName': displayName,
    'environmentName': environmentName,
    'locale': locale,
    'csrfHash': csrfHash,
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
        csrfHash: data['csrfHash']?.toString() ?? '',
      );
    } catch (_) {
      return null;
    }
  }
}
