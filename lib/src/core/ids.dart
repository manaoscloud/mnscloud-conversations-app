import 'dart:math';

final Random _secure = Random.secure();

/// RFC 4122 version 4 UUID (`clientMessageId` and `Idempotency-Key`).
String newUuidV4([Random? random]) {
  final rng = random ?? _secure;
  final bytes = List<int>.generate(16, (_) => rng.nextInt(256));
  bytes[6] = (bytes[6] & 0x0f) | 0x40;
  bytes[8] = (bytes[8] & 0x3f) | 0x80;
  String hex(int from, int to) => bytes
      .sublist(from, to)
      .map((b) => b.toRadixString(16).padLeft(2, '0'))
      .join();
  return '${hex(0, 4)}-${hex(4, 6)}-${hex(6, 8)}-${hex(8, 10)}-${hex(10, 16)}';
}

final RegExp _uuidPattern = RegExp(
  r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
  caseSensitive: false,
);

/// The App's `normalizeEnvironmentUUID`: lower-case dashed UUID from a dashed or 32-hex value.
String? normalizeUuid(String? value) {
  final trimmed = value?.trim();
  if (trimmed == null || trimmed.isEmpty) return null;
  if (_uuidPattern.hasMatch(trimmed)) return trimmed.toLowerCase();
  if (!RegExp(r'^[0-9a-fA-F]{32}$').hasMatch(trimmed)) return null;
  final c = trimmed.toLowerCase();
  return '${c.substring(0, 8)}-${c.substring(8, 12)}-${c.substring(12, 16)}-'
      '${c.substring(16, 20)}-${c.substring(20)}';
}
