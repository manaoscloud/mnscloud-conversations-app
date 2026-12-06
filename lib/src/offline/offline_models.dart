/// Models and error codes for C6 offline mode (policy, grants, drafts and outbox).
library;

const offlineDisabledCode = 'CONVERSATION_OFFLINE_DISABLED';
const offlineGrantInvalidCode = 'CONVERSATION_OFFLINE_GRANT_INVALID';
const offlineGrantRevokedCode = 'CONVERSATION_OFFLINE_GRANT_REVOKED';
const offlineGrantExpiredCode = 'CONVERSATION_OFFLINE_GRANT_EXPIRED';
const offlinePolicyInvalidCode = 'CONVERSATION_OFFLINE_POLICY_INVALID';
const authorInvalidCode = 'CONVERSATION_AUTHOR_INVALID';
const conversationConflictCode = 'CONVERSATION_CONFLICT';

String? _str(Map<dynamic, dynamic> map, List<String> keys) {
  for (final key in keys) {
    final value = map[key];
    if (value == null) continue;
    final text = value.toString();
    if (text.isNotEmpty) return text;
  }
  return null;
}

int? _int(Map<dynamic, dynamic> map, List<String> keys) {
  for (final key in keys) {
    final value = map[key];
    if (value is int) return value;
    if (value is num) return value.toInt();
    if (value is String && value.isNotEmpty) {
      final parsed = int.tryParse(value);
      if (parsed != null) return parsed;
    }
  }
  return null;
}

bool? _bool(Map<dynamic, dynamic> map, List<String> keys) {
  for (final key in keys) {
    final value = map[key];
    if (value is bool) return value;
    if (value is num) return value != 0;
    if (value is String && value.isNotEmpty) {
      final lower = value.toLowerCase();
      if (lower == '1' || lower == 'true') return true;
      if (lower == '0' || lower == 'false') return false;
    }
  }
  return null;
}

DateTime? _utc(Map<dynamic, dynamic> map, List<String> keys) {
  final text = _str(map, keys);
  return text == null ? null : DateTime.tryParse(text)?.toUtc();
}

/// Tenant offline policy (`GET/PUT /conversations/app/offline-policy`).
class OfflinePolicy {
  const OfflinePolicy({
    this.enabled = defaultEnabled,
    this.maxConversations = defaultMaxConversations,
    this.maxMessagesPerConversation = defaultMaxMessagesPerConversation,
    this.grantHours = defaultGrantHours,
    this.outboxMax = defaultOutboxMax,
    this.revision = '0',
    this.canManage = false,
  });

  static const defaultEnabled = true;
  static const defaultMaxConversations = 50;
  static const defaultMaxMessagesPerConversation = 100;
  static const defaultGrantHours = 72;
  static const defaultOutboxMax = 50;

  static const minConversations = 1;
  static const maxConversationsLimit = 200;
  static const minMessages = 10;
  static const maxMessagesLimit = 500;
  static const minGrantHours = 1;
  static const maxGrantHoursLimit = 720;
  static const minOutboxMax = 1;
  static const maxOutboxMaxLimit = 200;

  final bool enabled;
  final int maxConversations;
  final int maxMessagesPerConversation;
  final int grantHours;
  final int outboxMax;
  final String revision;
  final bool canManage;

  bool get isValid =>
      maxConversations >= minConversations &&
      maxConversations <= maxConversationsLimit &&
      maxMessagesPerConversation >= minMessages &&
      maxMessagesPerConversation <= maxMessagesLimit &&
      grantHours >= minGrantHours &&
      grantHours <= maxGrantHoursLimit &&
      outboxMax >= minOutboxMax &&
      outboxMax <= maxOutboxMaxLimit;

  OfflinePolicy copyWith({
    bool? enabled,
    int? maxConversations,
    int? maxMessagesPerConversation,
    int? grantHours,
    int? outboxMax,
    String? revision,
    bool? canManage,
  }) => OfflinePolicy(
    enabled: enabled ?? this.enabled,
    maxConversations: maxConversations ?? this.maxConversations,
    maxMessagesPerConversation:
        maxMessagesPerConversation ?? this.maxMessagesPerConversation,
    grantHours: grantHours ?? this.grantHours,
    outboxMax: outboxMax ?? this.outboxMax,
    revision: revision ?? this.revision,
    canManage: canManage ?? this.canManage,
  );

  static OfflinePolicy fromJson(Map<dynamic, dynamic> json) {
    final nested = json['policy'] is Map ? json['policy'] as Map : json;
    final revRaw =
        nested['revision'] ??
        nested['CopRevision'] ??
        json['revision'] ??
        json['CopRevision'];
    return OfflinePolicy(
      enabled:
          _bool(nested, ['enabled', 'CopEnabled']) ??
          _bool(json, ['enabled', 'CopEnabled']) ??
          defaultEnabled,
      maxConversations:
          _int(nested, ['maxConversations', 'CopMaxConversations']) ??
          defaultMaxConversations,
      maxMessagesPerConversation:
          _int(nested, [
            'maxMessagesPerConversation',
            'maxMessages',
            'CopMaxMessagesPerConversation',
          ]) ??
          defaultMaxMessagesPerConversation,
      grantHours:
          _int(nested, ['grantHours', 'CopGrantHours']) ?? defaultGrantHours,
      outboxMax:
          _int(nested, ['outboxMax', 'CopOutboxMax']) ?? defaultOutboxMax,
      revision: revRaw == null ? '0' : revRaw.toString(),
      canManage:
          _bool(json, ['canManage']) ?? _bool(nested, ['canManage']) ?? false,
    );
  }

  Map<String, Object?> toJson() => {
    'enabled': enabled,
    'maxConversations': maxConversations,
    'maxMessagesPerConversation': maxMessagesPerConversation,
    'grantHours': grantHours,
    'outboxMax': outboxMax,
    'revision': revision,
  };

  @override
  bool operator ==(Object other) =>
      other is OfflinePolicy &&
      other.enabled == enabled &&
      other.maxConversations == maxConversations &&
      other.maxMessagesPerConversation == maxMessagesPerConversation &&
      other.grantHours == grantHours &&
      other.outboxMax == outboxMax &&
      other.revision == revision &&
      other.canManage == canManage;

  @override
  int get hashCode => Object.hash(
    enabled,
    maxConversations,
    maxMessagesPerConversation,
    grantHours,
    outboxMax,
    revision,
    canManage,
  );
}

enum OfflineGrantState { active, expired, revoked }

OfflineGrantState parseOfflineGrantState(
  String? value, {
  DateTime? revokedAt,
  DateTime? expiresAt,
  DateTime? now,
}) {
  switch (value) {
    case 'active':
      return OfflineGrantState.active;
    case 'expired':
      return OfflineGrantState.expired;
    case 'revoked':
      return OfflineGrantState.revoked;
  }
  if (revokedAt != null) return OfflineGrantState.revoked;
  if (expiresAt != null && !(now ?? DateTime.now().toUtc()).isBefore(expiresAt)) {
    return OfflineGrantState.expired;
  }
  return OfflineGrantState.active;
}

/// A server-issued offline grant for a (tenant, attendant, device install id).
class OfflineGrant {
  const OfflineGrant({
    required this.uuid,
    required this.deviceId,
    this.deviceLabel,
    this.userUuid,
    this.userName,
    required this.issuedAt,
    required this.expiresAt,
    this.lastSeenAt,
    this.revokedAt,
    this.revokeReason,
    this.rejectedCount = 0,
    this.lastRejectedAt,
    this.lastRejectCode,
    this.state = OfflineGrantState.active,
  });

  final String uuid;
  final String deviceId;
  final String? deviceLabel;
  final String? userUuid;
  final String? userName;
  final DateTime issuedAt;
  final DateTime expiresAt;
  final DateTime? lastSeenAt;
  final DateTime? revokedAt;
  final String? revokeReason;
  final int rejectedCount;
  final DateTime? lastRejectedAt;
  final String? lastRejectCode;
  final OfflineGrantState state;

  bool isExpiredAt(DateTime now) => !now.toUtc().isBefore(expiresAt.toUtc());

  bool get isActive => state == OfflineGrantState.active && revokedAt == null;

  /// True when less than half the grant validity remains and the client should renew while online.
  bool shouldRenewAt(DateTime now, {int? policyGrantHours}) {
    final current = now.toUtc();
    final expires = expiresAt.toUtc();
    if (!current.isBefore(expires)) return true;
    // The server keeps `issuedAt` on renewal, so `expiresAt - issuedAt` grows without bound:
    // the policy validity is the only stable span.
    final span = Duration(
      hours: policyGrantHours ?? OfflinePolicy.defaultGrantHours,
    );
    final remaining = expires.difference(current);
    return remaining.inMilliseconds < span.inMilliseconds ~/ 2;
  }

  static OfflineGrant? fromJson(Map<dynamic, dynamic> json) {
    final uuid = _str(json, ['uuid', 'CogUUID']);
    if (uuid == null) return null;
    final issuedAt =
        _utc(json, ['issuedAt', 'CogIssuedAt']) ?? DateTime.now().toUtc();
    final expiresAt =
        _utc(json, ['expiresAt', 'CogExpiresAt']) ??
        issuedAt.add(const Duration(hours: OfflinePolicy.defaultGrantHours));
    final revokedAt = _utc(json, ['revokedAt', 'CogRevokedAt']);
    return OfflineGrant(
      uuid: uuid,
      deviceId: _str(json, ['deviceId', 'CogDeviceId']) ?? '',
      deviceLabel: _str(json, ['deviceLabel', 'CogDeviceLabel']),
      userUuid: _str(json, ['userUuid', 'userUUID', 'UserUsrUUID']),
      userName: _str(json, ['userName', 'displayName', 'UserName', 'UsrName']),
      issuedAt: issuedAt,
      expiresAt: expiresAt,
      lastSeenAt: _utc(json, ['lastSeenAt', 'CogLastSeenAt']),
      revokedAt: revokedAt,
      revokeReason: _str(json, ['revokeReason', 'reason', 'CogRevokeReason']),
      rejectedCount: _int(json, ['rejectedCount', 'CogRejectedCount']) ?? 0,
      lastRejectedAt: _utc(json, ['lastRejectedAt', 'CogLastRejectedAt']),
      lastRejectCode: _str(json, ['lastRejectCode', 'CogLastRejectCode']),
      state: parseOfflineGrantState(
        _str(json, ['state']),
        revokedAt: revokedAt,
        expiresAt: expiresAt,
      ),
    );
  }

  Map<String, Object?> toJson() => {
    'uuid': uuid,
    'deviceId': deviceId,
    if (deviceLabel != null) 'deviceLabel': deviceLabel,
    if (userUuid != null) 'userUuid': userUuid,
    if (userName != null) 'userName': userName,
    'issuedAt': issuedAt.toUtc().toIso8601String(),
    'expiresAt': expiresAt.toUtc().toIso8601String(),
    if (lastSeenAt != null) 'lastSeenAt': lastSeenAt!.toUtc().toIso8601String(),
    if (revokedAt != null) 'revokedAt': revokedAt!.toUtc().toIso8601String(),
    if (revokeReason != null) 'revokeReason': revokeReason,
    'rejectedCount': rejectedCount,
    if (lastRejectedAt != null)
      'lastRejectedAt': lastRejectedAt!.toUtc().toIso8601String(),
    if (lastRejectCode != null) 'lastRejectCode': lastRejectCode,
    'state': state.name,
  };
}

/// Information about the most recent earlier grant of this device returned by `POST offline-grants`.
class PreviousOfflineGrant {
  const PreviousOfflineGrant({
    required this.uuid,
    required this.state,
    this.revokedAt,
  });

  final String uuid;
  final OfflineGrantState state;
  final DateTime? revokedAt;

  bool get isRevoked => state == OfflineGrantState.revoked;

  static PreviousOfflineGrant? fromJson(dynamic raw) {
    if (raw is! Map) return null;
    final uuid = _str(raw, ['uuid', 'PreviousUUID']);
    final stateText = _str(raw, ['state', 'PreviousState']);
    if (uuid == null || stateText == null) return null;
    return PreviousOfflineGrant(
      uuid: uuid,
      state: parseOfflineGrantState(stateText),
      revokedAt: _utc(raw, ['revokedAt', 'PreviousRevokedAt']),
    );
  }
}

class OfflineGrantIssueResult {
  const OfflineGrantIssueResult({
    required this.grant,
    required this.policy,
    this.previous,
  });

  final OfflineGrant grant;
  final OfflinePolicy policy;
  final PreviousOfflineGrant? previous;
}

class OfflineGrantsPage {
  const OfflineGrantsPage({required this.items, required this.total});

  final List<OfflineGrant> items;
  final int total;
}

/// Local outbox delivery state — separate from server/channel delivery receipts.
enum OutboxState { queued, sending, sent, failed, rejected }

OutboxState parseOutboxState(String? value) => switch (value) {
  'sending' => OutboxState.sending,
  'sent' => OutboxState.sent,
  'failed' => OutboxState.failed,
  'rejected' => OutboxState.rejected,
  _ => OutboxState.queued,
};

/// One locally queued reply (`text`) or internal note (`note`).
class OutboxItem {
  const OutboxItem({
    required this.clientMessageId,
    required this.conversationUuid,
    required this.kind,
    required this.body,
    required this.queuedAt,
    required this.grantUuid,
    this.state = OutboxState.queued,
    this.attempts = 0,
    this.nextAttemptAt,
    this.lastCode,
    this.lastMessage,
  });

  final String clientMessageId;
  final String conversationUuid;

  /// `'text'` or `'note'`.
  final String kind;
  final String body;
  final DateTime queuedAt;
  final String grantUuid;
  final OutboxState state;
  final int attempts;
  final DateTime? nextAttemptAt;
  final String? lastCode;
  final String? lastMessage;

  bool get isNote => kind == 'note';
  bool get isUnsent =>
      state == OutboxState.queued ||
      state == OutboxState.sending ||
      state == OutboxState.failed;
  bool get isWindowClosed =>
      state == OutboxState.rejected &&
      lastCode == 'CONVERSATION_WINDOW_CLOSED';

  OutboxItem copyWith({
    OutboxState? state,
    int? attempts,
    DateTime? nextAttemptAt,
    bool clearNextAttempt = false,
    String? lastCode,
    bool clearLastError = false,
    String? lastMessage,
  }) => OutboxItem(
    clientMessageId: clientMessageId,
    conversationUuid: conversationUuid,
    kind: kind,
    body: body,
    queuedAt: queuedAt,
    grantUuid: grantUuid,
    state: state ?? this.state,
    attempts: attempts ?? this.attempts,
    nextAttemptAt: clearNextAttempt
        ? null
        : nextAttemptAt ?? this.nextAttemptAt,
    lastCode: clearLastError ? null : lastCode ?? this.lastCode,
    lastMessage: clearLastError ? null : lastMessage ?? this.lastMessage,
  );
}

class DraftEntry {
  const DraftEntry({
    required this.conversationUuid,
    required this.body,
    required this.updatedAt,
  });

  final String conversationUuid;
  final String body;
  final DateTime updatedAt;
}

class OfflineMeta {
  const OfflineMeta({this.grant, this.policy, this.syncedAt});

  final OfflineGrant? grant;
  final OfflinePolicy? policy;
  final DateTime? syncedAt;
}

/// Thrown when adding to the outbox would exceed the tenant policy's `outboxMax`.
class OutboxFullException implements Exception {
  const OutboxFullException(this.limit);

  final int limit;

  @override
  String toString() => 'OutboxFullException(limit: $limit)';
}
