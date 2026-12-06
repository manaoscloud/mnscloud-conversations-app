import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';

final Random _secureRandom = Random.secure();

/// Deterministic local database name for one `(userUuid, environmentUuid)` pair:
/// `mnscloud-conversations-` + first 16 hex chars of SHA-256(`user|environment`).
String offlineDatabaseName(String userUuid, String environmentUuid) {
  final material =
      '${userUuid.trim().toLowerCase()}|${environmentUuid.trim().toLowerCase()}';
  final digest = sha256.convert(utf8.encode(material)).toString();
  return 'mnscloud-conversations-${digest.substring(0, 16)}';
}

/// [byteLength] cryptographically random bytes encoded as lowercase hex
/// (`byteLength * 2` characters). Used for the 32-byte DB key (64 hex) and
/// the 16-byte device install id (32 hex).
String generateRandomHex(int byteLength, [Random? random]) {
  final rng = random ?? _secureRandom;
  final buffer = StringBuffer();
  for (var i = 0; i < byteLength; i++) {
    buffer.write(rng.nextInt(256).toRadixString(16).padLeft(2, '0'));
  }
  return buffer.toString();
}
