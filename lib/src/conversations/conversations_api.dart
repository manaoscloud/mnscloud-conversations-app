import 'dart:typed_data';

import '../core/api_client.dart';
import 'models.dart';

/// Inbox tabs: Minhas (`assigned=me`), Fila (`assigned=unassigned`, state open), Todas.
enum InboxTab { mine, queue, all }

/// Where "Open in App" goes for a linked customer: the App's Registry customers page.
String appCustomerPath(String customerUuid) =>
    '/registry/customers?customer=${Uri.encodeQueryComponent(customerUuid)}';

/// Typed calls of `/api/v1/conversations/*`. Every call goes through [ApiClient], so the session
/// cookie, CSRF, environment and client headers are the same everywhere.
class ConversationsApi {
  ConversationsApi(this.client);

  final ApiClient client;

  static const pageSize = 100;
  static const messagePageSize = 50;
  Map<String, ChannelCapabilities>? _channelCapabilities;
  Future<Map<String, ChannelCapabilities>>? _channelCapabilitiesRequest;

  Future<Map<String, ChannelCapabilities>> channelCapabilities() async {
    final cached = _channelCapabilities;
    if (cached != null) return cached;
    return _channelCapabilitiesRequest ??= _loadChannelCapabilities();
  }

  Future<Map<String, ChannelCapabilities>> _loadChannelCapabilities() async {
    final body = await client.get('conversations/channels/capabilities');
    final root = dataOf(body) ?? (body is Map ? body : const {});
    final kinds = root['kinds'];
    final result = <String, ChannelCapabilities>{};
    if (kinds is Map) {
      for (final entry in kinds.entries) {
        if (entry.key is String) {
          result[entry.key as String] = ChannelCapabilities.fromJson(
            entry.value,
          );
        }
      }
    }
    _channelCapabilities = result;
    _channelCapabilitiesRequest = null;
    return result;
  }

  Future<ConversationItem> _withCapabilities(ConversationItem item) async {
    final kind = item.channelKind;
    if (item.channelCapabilities != null || kind == null) return item;
    try {
      final capabilities = await channelCapabilities();
      return item.withChannelCapabilities(capabilities[kind]);
    } on ApiException {
      return item;
    }
  }

  Future<List<ConversationItem>> list({
    required InboxTab tab,
    String? search,
    String? accountUuid,
  }) async {
    final body = await client.get(
      'conversations',
      query: {
        'limit': '$pageSize',
        if (tab == InboxTab.mine) 'assigned': 'me',
        if (tab == InboxTab.queue) ...{
          'assigned': 'unassigned',
          'state': 'open',
        },
        'search': search?.trim(),
        'accountUUID': accountUuid,
      },
    );
    final parsed = [
      for (final item in itemsOf(body)) ?ConversationItem.fromJson(item),
    ];
    return [for (final item in parsed) await _withCapabilities(item)];
  }

  Future<ConversationItem?> get(String uuid) async {
    final body = await client.get('conversations/$uuid');
    final item = ConversationItem.fromJson(dataOf(body));
    return item == null ? null : _withCapabilities(item);
  }

  Future<MessagePage> messages(String uuid, {String? before}) async {
    final body = await client.get(
      'conversations/$uuid/messages',
      query: {'limit': '$messagePageSize', 'before': before},
    );
    return MessagePage.fromBody(body);
  }

  /// Sends a reply (`text`) or an internal note (`note`). The same [clientMessageId] on a retry
  /// returns the stored message: the channel is never dispatched twice. Queued offline messages
  /// also carry [offlineGrantId] and [clientQueuedAt] (ISO 8601 UTC).
  Future<MessageItem?> sendMessage(
    String uuid, {
    required bool note,
    required String body,
    required String clientMessageId,
    String? offlineGrantId,
    DateTime? clientQueuedAt,
    bool retry = true,
  }) async {
    final response = await client.post(
      'conversations/$uuid/messages',
      body: {
        'kind': note ? 'note' : 'text',
        'body': body,
        'clientMessageId': clientMessageId,
        'offlineGrantId': ?offlineGrantId,
        if (clientQueuedAt != null)
          'clientQueuedAt': clientQueuedAt.toUtc().toIso8601String(),
      },
      retry: retry,
    );
    final data = dataOf(response);
    return MessageItem.fromJson(data?['message'] ?? data);
  }

  /// `POST /conversations/:uuid/attachments`: stores the file and returns its `CnmMediaJson`. It
  /// does not create the message; [sendMedia] does. Voice notes pass `voice=1` and `durationMs`.
  Future<MediaInfo> uploadAttachment(
    String uuid, {
    required Uint8List bytes,
    required String fileName,
    String? contentType,
    bool voice = false,
    int? durationMs,
  }) async {
    final body = await client.upload(
      'conversations/$uuid/attachments',
      bytes: bytes,
      fileName: fileName,
      contentType: contentType,
      fields: {
        if (voice) 'voice': '1',
        if (durationMs != null) 'durationMs': '$durationMs',
      },
    );
    final data = dataOf(body);
    final media = MediaInfo.fromJson(data?['media']);
    if (media == null) throw const ApiException(502, code: 'INVALID_RESPONSE');
    return media;
  }

  /// Sends an uploaded [media] as a reply. [kind] is `image|audio|video|document`; [body] is the
  /// optional caption. The same [clientMessageId] on a retry never dispatches twice.
  Future<void> sendMedia(
    String uuid, {
    required String kind,
    required MediaInfo media,
    String? body,
    required String clientMessageId,
  }) => client.post(
    'conversations/$uuid/messages',
    body: {
      'kind': kind,
      'media': media.toJson(),
      if (body != null && body.trim().isNotEmpty) 'body': body.trim(),
      'clientMessageId': clientMessageId,
    },
  );

  /// Authenticated proxy of a message attachment (same origin, session cookie, environment
  /// header), as bytes: a plain URL could not carry the environment header.
  Future<({Uint8List bytes, String? contentType})> attachment(
    String uuid,
    String messageUuid,
  ) => client.getBytes('conversations/$uuid/messages/$messageUuid/attachment');

  Future<void> markRead(String uuid) => client.post('conversations/$uuid/read');

  /// `PUT` with the revision the attendant saw; a stale revision is 409 `CONVERSATION_CONFLICT`.
  Future<ConversationItem?> update(
    String uuid, {
    required int? revision,
    required Map<String, Object?> changes,
  }) async {
    final body = await client.put(
      'conversations/$uuid',
      body: {'CnvRevision': ?revision, ...changes},
    );
    final data = dataOf(body);
    return ConversationItem.fromJson(data?['conversation'] ?? data);
  }

  Future<List<ConversationCloseReason>> closeReasons({
    String? accountUuid,
  }) async {
    final body = await client.get(
      'conversations/close-reasons',
      query: {'status': '1', 'limit': '100', 'accountUUID': accountUuid},
    );
    return [
      for (final item in itemsOf(body)) ?ConversationCloseReason.fromJson(item),
    ];
  }

  Future<ConversationItem?> close(
    String uuid, {
    required int? revision,
    String? reasonUuid,
    String? note,
    bool resolveTicket = false,
  }) async {
    final response = await client.post(
      'conversations/$uuid/close',
      body: {
        'revision': ?revision,
        'reasonUUID': ?reasonUuid,
        'note': ?note,
        'resolveTicket': resolveTicket,
      },
    );
    final data = dataOf(response);
    return ConversationItem.fromJson(data?['item'] ?? data);
  }

  Future<TicketMutationResult> transferTicket(
    String ticketUuid, {
    String? targetTeamUuid,
    String? targetAssignedToUserUuid,
    required String note,
    required int? expectedRevision,
    required String idempotencyKey,
  }) async {
    final response = await client.post(
      'support/tickets/$ticketUuid/transfer',
      retry: false,
      body: {
        if (targetTeamUuid != null) 'targetTeamUUID': targetTeamUuid,
        if (targetAssignedToUserUuid != null)
          'targetAssignedToUserUUID': targetAssignedToUserUuid,
        'note': note.trim(),
        'expectedRevision': ?expectedRevision,
        'idempotencyKey': idempotencyKey,
      },
    );
    return TicketMutationResult.fromBody(response);
  }

  Future<TicketMutationResult> resolveTicket(
    String ticketUuid, {
    required int? expectedRevision,
    required String idempotencyKey,
  }) async {
    final response = await client.post(
      'support/tickets/$ticketUuid/resolve',
      retry: false,
      body: {
        'expectedRevision': ?expectedRevision,
        'idempotencyKey': idempotencyKey,
      },
    );
    return TicketMutationResult.fromBody(response);
  }

  Future<List<QuickReply>> quickReplies({String? accountUuid}) async {
    final body = await client.get(
      'conversations/quick-replies',
      query: {'status': '1', 'limit': '500', 'accountUUID': accountUuid},
    );
    return [for (final item in itemsOf(body)) ?QuickReply.fromJson(item)];
  }

  Future<List<Assignee>> members({String? search}) async {
    final body = await client.get(
      'conversations/members',
      query: {'limit': '50', 'search': search?.trim()},
    );
    return [
      for (final item in itemsOf(body))
        if (item['UsrUUID'] != null)
          Assignee(
            uuid: item['UsrUUID'].toString(),
            name: item['UsrName']?.toString() ?? item['UsrUUID'].toString(),
          ),
    ];
  }

  /// Support teams (`support/teams`, the App's support desk). Optional: a user without access to
  /// the support module just gets no teams.
  Future<List<Assignee>> teams({String? search}) async {
    try {
      final body = await client.get(
        'support/teams',
        query: {'limit': '50', 'search': search?.trim()},
      );
      return [
        for (final item in itemsOf(body))
          if (item['SupportTeamUUID'] != null)
            Assignee(
              uuid: item['SupportTeamUUID'].toString(),
              name:
                  item['Name']?.toString() ??
                  item['SupportTeamUUID'].toString(),
              isTeam: true,
            ),
      ];
    } on ApiException catch (error) {
      if (error.isUnauthorized) rethrow;
      return const [];
    }
  }

  Future<List<ConversationAccount>> accounts() async {
    final body = await client.get(
      'conversations/accounts',
      query: {'status': '1', 'limit': '100'},
    );
    return [
      for (final item in itemsOf(body))
        if (item['CvaUUID'] != null)
          ConversationAccount(
            uuid: item['CvaUUID'].toString(),
            name: item['CvaName']?.toString() ?? item['CvaUUID'].toString(),
          ),
    ];
  }

  Future<UnreadSummary> unreadSummary() async =>
      UnreadSummary.fromBody(await client.get('conversations/unread-summary'));

  /// Long-poll feed: without [cursor] the current cursor at once, otherwise waits up to 25 s.
  Future<EventsBatch> events(String? cursor) async {
    final body = await client.get(
      'conversations/events',
      query: cursor == null ? null : {'after': cursor, 'wait': '25'},
      timeout: const Duration(seconds: 35),
    );
    return EventsBatch.fromBody(body);
  }

  // ---- Presence (C4) ------------------------------------------------------------------------

  Future<AgentPresence> presence() async => AgentPresence.fromJson(
    dataOf(await client.get('conversations/presence')),
  );

  /// Upsert of the caller's presence; also counts as a heartbeat. [shiftEndsAt] is sent as UTC
  /// ISO-8601, or null to clear it.
  Future<AgentPresence> setPresence({
    required PresenceStatus status,
    required bool mobileDuty,
    required int capacity,
    DateTime? shiftEndsAt,
  }) async => AgentPresence.fromJson(
    dataOf(
      await client.put(
        'conversations/presence',
        body: {
          'status': status.name,
          'mobileDuty': mobileDuty,
          'capacity': capacity,
          'shiftEndsAt': shiftEndsAt?.toUtc().toIso8601String(),
        },
      ),
    ),
  );

  Future<AgentPresence> heartbeat() async => AgentPresence.fromJson(
    dataOf(await client.post('conversations/presence/heartbeat')),
  );

  Future<List<TeamPresence>> teamPresence({String? accountUuid}) async {
    final body = await client.get(
      'conversations/presence/team',
      query: {'accountUUID': accountUuid},
    );
    return [for (final item in itemsOf(body)) ?TeamPresence.fromJson(item)];
  }

  /// Accepts an offered conversation; 409 `CONVERSATION_OFFER_NOT_YOURS` when it is not mine.
  Future<ConversationItem?> accept(String uuid) async {
    final body = await client.post('conversations/$uuid/accept');
    final data = dataOf(body);
    return ConversationItem.fromJson(data?['conversation'] ?? data);
  }
}
