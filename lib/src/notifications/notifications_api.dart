import '../conversations/models.dart' show dataOf, itemsOf;
import '../core/api_client.dart';

/// The `app` of every call: this client.
const notificationsApp = 'conversations-app';

/// Default time zone of the quiet hours (the server default, kept when the API sends none).
const defaultNotificationTimeZone = 'America/Manaus';

/// The only time zones the quiet hours offer: the 16 Brazilian IANA zones (the database cannot
/// resolve `UTC`).
const notificationTimeZones = <String>[
  'America/Noronha',
  'America/Belem',
  'America/Fortaleza',
  'America/Recife',
  'America/Araguaina',
  'America/Maceio',
  'America/Bahia',
  'America/Sao_Paulo',
  'America/Campo_Grande',
  'America/Cuiaba',
  'America/Santarem',
  'America/Porto_Velho',
  'America/Boa_Vista',
  'America/Manaus',
  'America/Eirunepe',
  'America/Rio_Branco',
];

String? _string(Map<dynamic, dynamic> map, List<String> keys) {
  for (final key in keys) {
    final value = map[key];
    if (value == null) continue;
    final text = value.toString();
    if (text.isNotEmpty) return text;
  }
  return null;
}

bool _flag(Map<dynamic, dynamic> map, List<String> keys, {required bool or}) {
  for (final key in keys) {
    final value = map[key];
    if (value is bool) return value;
    if (value is num) return value != 0;
    if (value is String && value.isNotEmpty) {
      return value == '1' || value.toLowerCase() == 'true';
    }
  }
  return or;
}

/// A device of the current user. The API never returns the subscription itself.
class NotificationDevice {
  const NotificationDevice({
    required this.uuid,
    required this.label,
    required this.platform,
    this.lastSeenAt,
    this.createdAt,
    this.revokedAt,
  });

  final String uuid;
  final String label;
  final String platform;
  final DateTime? lastSeenAt;
  final DateTime? createdAt;
  final DateTime? revokedAt;

  bool get revoked => revokedAt != null;

  static DateTime? _time(Map<dynamic, dynamic> map, List<String> keys) {
    final text = _string(map, keys);
    return text == null ? null : DateTime.tryParse(text)?.toLocal();
  }

  static NotificationDevice? fromJson(Map<dynamic, dynamic> json) {
    final uuid = _string(json, ['uuid', 'deviceUuid', 'NdvUUID']);
    if (uuid == null) return null;
    return NotificationDevice(
      uuid: uuid,
      label: _string(json, ['label', 'NdvLabel']) ?? '',
      platform: _string(json, ['platform', 'NdvPlatform']) ?? 'web',
      lastSeenAt: _time(json, ['lastSeen', 'lastSeenAt', 'NdvLastSeenAt']),
      createdAt: _time(json, ['created', 'createdAt', 'NdvDateCreated']),
      revokedAt: _time(json, ['revoked', 'revokedAt', 'NdvRevokedAt']),
    );
  }
}

/// `HH:mm` of a quiet-hours bound.
class QuietTime {
  const QuietTime(this.hour, this.minute);

  final int hour;
  final int minute;

  /// Accepts `HH:mm` and `HH:mm:ss`; null for anything else.
  static QuietTime? parse(Object? value) {
    if (value is! String) return null;
    final match = RegExp(r'^(\d{1,2}):(\d{2})(?::\d{2})?$').firstMatch(value);
    if (match == null) return null;
    final hour = int.parse(match.group(1)!);
    final minute = int.parse(match.group(2)!);
    if (hour > 23 || minute > 59) return null;
    return QuietTime(hour, minute);
  }

  String get text =>
      '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';

  @override
  bool operator ==(Object other) =>
      other is QuietTime && other.hour == hour && other.minute == minute;

  @override
  int get hashCode => Object.hash(hour, minute);
}

/// What the user wants to be notified about (`GET/PUT /notifications/preferences`). The preview
/// of the contact name is a tenant policy and is not here.
class NotificationPreferences {
  const NotificationPreferences({
    this.assigned = true,
    this.mentions = true,
    this.transfers = true,
    this.teamQueue = false,
    this.quietStart,
    this.quietEnd,
    this.timeZone = defaultNotificationTimeZone,
  });

  final bool assigned;
  final bool mentions;
  final bool transfers;
  final bool teamQueue;
  final QuietTime? quietStart;
  final QuietTime? quietEnd;
  final String timeZone;

  /// Quiet hours are on when both bounds are set.
  bool get quietEnabled => quietStart != null && quietEnd != null;

  NotificationPreferences copyWith({
    bool? assigned,
    bool? mentions,
    bool? transfers,
    bool? teamQueue,
    QuietTime? quietStart,
    QuietTime? quietEnd,
    bool clearQuiet = false,
    String? timeZone,
  }) => NotificationPreferences(
    assigned: assigned ?? this.assigned,
    mentions: mentions ?? this.mentions,
    transfers: transfers ?? this.transfers,
    teamQueue: teamQueue ?? this.teamQueue,
    quietStart: clearQuiet ? null : quietStart ?? this.quietStart,
    quietEnd: clearQuiet ? null : quietEnd ?? this.quietEnd,
    timeZone: timeZone ?? this.timeZone,
  );

  static NotificationPreferences fromJson(Map<dynamic, dynamic> json) =>
      NotificationPreferences(
        assigned: _flag(json, ['UnpAssigned'], or: true),
        mentions: _flag(json, ['UnpMentions'], or: true),
        transfers: _flag(json, ['UnpTransfers'], or: true),
        teamQueue: _flag(json, ['UnpTeamQueue'], or: false),
        quietStart: QuietTime.parse(json['UnpQuietStart']),
        quietEnd: QuietTime.parse(json['UnpQuietEnd']),
        timeZone: _string(json, ['UnpTimeZone']) ?? defaultNotificationTimeZone,
      );

  /// Body of the PUT, with the API field names (the app is in the query). Both quiet bounds are sent as `null` when the window is off.
  Map<String, Object?> toJson() => {
    'UnpAssigned': assigned ? 1 : 0,
    'UnpMentions': mentions ? 1 : 0,
    'UnpTransfers': transfers ? 1 : 0,
    'UnpTeamQueue': teamQueue ? 1 : 0,
    'UnpQuietStart': quietEnabled ? quietStart!.text : null,
    'UnpQuietEnd': quietEnabled ? quietEnd!.text : null,
    'UnpTimeZone': timeZone,
  };

  @override
  bool operator ==(Object other) =>
      other is NotificationPreferences &&
      other.assigned == assigned &&
      other.mentions == mentions &&
      other.transfers == transfers &&
      other.teamQueue == teamQueue &&
      other.quietStart == quietStart &&
      other.quietEnd == quietEnd &&
      other.timeZone == timeZone;

  @override
  int get hashCode => Object.hash(
    assigned,
    mentions,
    transfers,
    teamQueue,
    quietStart,
    quietEnd,
    timeZone,
  );
}

/// The API push locale (`pt-BR`, `en-US`, `es-ES`) of a language tag (`pt`, `en-GB`, ...);
/// anything else is `pt-BR`.
String pushLocaleFor(String? tag) {
  final language = (tag ?? '').toLowerCase().split(RegExp('[-_]')).first;
  return switch (language) {
    'en' => 'en-US',
    'es' => 'es-ES',
    _ => 'pt-BR',
  };
}

/// What this browser sends to register itself.
class DeviceRegistration {
  const DeviceRegistration({
    required this.platform,
    required this.endpoint,
    required this.p256dh,
    required this.auth,
    required this.label,
    required this.locale,
  });

  final String platform;
  final String endpoint;
  final String p256dh;
  final String auth;
  final String label;
  final String locale;

  Map<String, Object?> toJson() => {
    'app': notificationsApp,
    'platform': platform,
    'transport': 'webpush',
    'subscription': {
      'endpoint': endpoint,
      'keys': {'p256dh': p256dh, 'auth': auth},
    },
    'label': label,
    'locale': locale,
  };
}

/// Typed calls of `/api/v1/notifications/*`. Every call goes through [ApiClient] (session cookie,
/// CSRF, environment and client headers).
class NotificationsApi {
  NotificationsApi(this.client);

  final ApiClient client;

  /// The platform VAPID public key (base64url) the browser subscribes with.
  Future<String?> publicKey() async {
    final body = await client.get('notifications/web-push/public-key');
    final data = dataOf(body) ?? (body is Map ? body : null);
    if (data == null) return null;
    return _string(data, ['publicKey', 'key', 'vapidPublicKey']);
  }

  /// Registers or refreshes this browser; returns the device uuid.
  Future<String?> registerDevice(DeviceRegistration registration) async {
    final body = await client.post(
      'notifications/devices',
      body: registration.toJson(),
    );
    final data = dataOf(body);
    if (data == null) return null;
    final nested = data['device'];
    return _string(nested is Map ? nested : data, [
      'uuid',
      'deviceUuid',
      'NdvUUID',
    ]);
  }

  /// My active devices (revoked ones are not listed).
  Future<List<NotificationDevice>> devices() async {
    final body = await client.get('notifications/devices');
    var items = itemsOf(body);
    if (items.isEmpty) {
      final data = body is Map ? body['data'] : null;
      if (data is List) {
        items = [
          for (final item in data)
            if (item is Map) item,
        ];
      }
    }
    return [
      for (final item in items)
        if (NotificationDevice.fromJson(item) case final device?)
          if (!device.revoked) device,
    ];
  }

  Future<void> revokeDevice(String uuid) async {
    await client.delete('notifications/devices/${Uri.encodeComponent(uuid)}');
  }

  Future<NotificationPreferences> preferences() async {
    final body = await client.get(
      'notifications/preferences',
      query: {'app': notificationsApp},
    );
    return _preferencesOf(body) ?? const NotificationPreferences();
  }

  /// Saves the preferences; returns what the server stored.
  Future<NotificationPreferences> savePreferences(
    NotificationPreferences preferences,
  ) async {
    final body = await client.put(
      'notifications/preferences?app=$notificationsApp',
      body: preferences.toJson(),
    );
    return _preferencesOf(body) ?? preferences;
  }

  static NotificationPreferences? _preferencesOf(dynamic body) {
    final data = dataOf(body);
    if (data == null) return null;
    final nested = data['preferences'];
    return NotificationPreferences.fromJson(nested is Map ? nested : data);
  }
}
