/// Models of the `/conversations` API. Field names are the API's; unknown fields are ignored and
/// a missing field never throws (the server is the source of truth).
library;

import 'dart:convert';

String? _text(Map<dynamic, dynamic> map, String key) {
  final value = map[key];
  if (value == null) return null;
  final text = value.toString();
  return text.isEmpty ? null : text;
}

String? _firstText(Map<dynamic, dynamic> map, List<String> keys) {
  for (final key in keys) {
    final value = _text(map, key);
    if (value != null) return value;
  }
  return null;
}

DateTime? _time(Map<dynamic, dynamic> map, String key) {
  final text = _text(map, key);
  return text == null ? null : DateTime.tryParse(text)?.toLocal();
}

int? _int(Map<dynamic, dynamic> map, String key) {
  final value = map[key];
  if (value is int) return value;
  if (value is num) return value.toInt();
  return int.tryParse('${value ?? ''}');
}

/// `data` of an `{ data: ... }` answer.
Map<dynamic, dynamic>? dataOf(dynamic body) {
  final data = body is Map ? body['data'] : null;
  return data is Map ? data : null;
}

/// Features supported by one channel connection for agent-to-customer delivery.
/// The API is the source of truth; malformed or missing values are conservative.
class ChannelCapabilities {
  const ChannelCapabilities({
    this.text = true,
    this.media = false,
    this.documents = false,
    this.maxMediaBytes,
    this.interactive = false,
    this.templates = false,
    this.typing = false,
    this.deliveryReceipts = false,
    this.readReceipts = false,
    this.markRead = false,
    this.serviceWindowHours,
    this.customerClose = false,
    this.surveyNative = false,
    this.departmentMenu = false,
  });

  final bool text;
  final bool media;
  final bool documents;
  final int? maxMediaBytes;
  final bool interactive;
  final bool templates;
  final bool typing;
  final bool deliveryReceipts;
  final bool readReceipts;
  final bool markRead;
  final int? serviceWindowHours;
  final bool customerClose;
  final bool surveyNative;
  final bool departmentMenu;

  static const conservative = ChannelCapabilities();

  static bool _bool(
    Map<dynamic, dynamic> map,
    String key, [
    bool fallback = false,
  ]) {
    final value = map[key];
    return value is bool ? value : fallback;
  }

  static int? _int(Map<dynamic, dynamic> map, String key) {
    final value = map[key];
    if (value == null) return null;
    if (value is num) return value.toInt();
    return int.tryParse(value.toString());
  }

  static ChannelCapabilities fromJson(dynamic json) {
    if (json is! Map) return conservative;
    return ChannelCapabilities(
      text: _bool(json, 'text', true),
      media: _bool(json, 'media'),
      documents: _bool(json, 'documents'),
      maxMediaBytes: _int(json, 'maxMediaBytes'),
      interactive: _bool(json, 'interactive'),
      templates: _bool(json, 'templates'),
      typing: _bool(json, 'typing'),
      deliveryReceipts: _bool(json, 'deliveryReceipts'),
      readReceipts: _bool(json, 'readReceipts'),
      markRead: _bool(json, 'markRead'),
      serviceWindowHours: _int(json, 'serviceWindowHours'),
      customerClose: _bool(json, 'customerClose'),
      surveyNative: _bool(json, 'surveyNative'),
      departmentMenu: _bool(json, 'departmentMenu'),
    );
  }

  Map<String, Object?> toJson() => {
    'text': text,
    'media': media,
    'documents': documents,
    'maxMediaBytes': maxMediaBytes,
    'interactive': interactive,
    'templates': templates,
    'typing': typing,
    'deliveryReceipts': deliveryReceipts,
    'readReceipts': readReceipts,
    'markRead': markRead,
    'serviceWindowHours': serviceWindowHours,
    'customerClose': customerClose,
    'surveyNative': surveyNative,
    'departmentMenu': departmentMenu,
  };
}

List<Map<dynamic, dynamic>> itemsOf(dynamic body) {
  final data = dataOf(body);
  final items = data?['items'];
  if (items is! List) return const [];
  return [
    for (final item in items)
      if (item is Map) item,
  ];
}

enum ConversationState { open, pending, snoozed, resolved }

ConversationState parseState(String? value) => switch (value) {
  'pending' => ConversationState.pending,
  'snoozed' => ConversationState.snoozed,
  'resolved' => ConversationState.resolved,
  _ => ConversationState.open,
};

enum ConversationPriority { low, normal, high, urgent }

ConversationPriority parsePriority(String? value) => switch (value) {
  'low' => ConversationPriority.low,
  'high' => ConversationPriority.high,
  'urgent' => ConversationPriority.urgent,
  _ => ConversationPriority.normal,
};

/// Channel family (WhatsApp Cloud and Twilio are one family), as in the App inbox.
enum ChannelGroup {
  whatsapp,
  webchat,
  instagram,
  messenger,
  telegram,
  email,
  internal,
  other,
}

ChannelGroup channelGroupOf(String? kind) => switch (kind) {
  'whatsapp-cloud' || 'whatsapp-twilio' || 'whatsapp' => ChannelGroup.whatsapp,
  'webchat' => ChannelGroup.webchat,
  'instagram' => ChannelGroup.instagram,
  'messenger' => ChannelGroup.messenger,
  'telegram' => ChannelGroup.telegram,
  'email' => ChannelGroup.email,
  'internal' => ChannelGroup.internal,
  _ => ChannelGroup.other,
};

class ConversationItem {
  const ConversationItem({
    required this.uuid,
    this.channelName,
    this.channelKind,
    this.accountUuid,
    this.accountName,
    this.contactName,
    this.contactPhone,
    this.contactEmail,
    this.contactExternalId,
    this.lastMessage,
    this.unreadCount = 0,
    this.state = ConversationState.open,
    this.priority = ConversationPriority.normal,
    this.assignedUserUuid,
    this.assignedName,
    this.teamUuid,
    this.lastMessageAt,
    this.subject,
    this.serviceWindowEndsAt,
    this.windowOpen,
    this.snoozedUntil,
    this.revision,
    this.customerUuid,
    this.customerName,
    this.crmContactUuid,
    this.crmContactName,
    this.crmLeadUuid,
    this.crmLeadName,
    this.supportTicketUuid,
    this.supportTicketProtocol,
    this.supportTicketStatus,
    this.supportTicketTypeCode,
    this.supportTicketRevision,
    this.supportTicketTeamName,
    this.ticketTimeline = const [],
    this.ticketSnapshotAt,
    this.ticketSnapshotPresent = false,
    this.closedBy,
    this.closeReasonCode,
    this.closeReasonName,
    this.closeNote,
    this.reopenCount = 0,
    this.offerExpiresAt,
    this.assigneePresence,
    this.channelCapabilities,
    this.rawJson,
  });

  final String uuid;
  final String? channelName;
  final String? channelKind;
  final String? accountUuid;
  final String? accountName;
  final String? contactName;
  final String? contactPhone;
  final String? contactEmail;
  final String? contactExternalId;
  final String? lastMessage;

  /// `MyUnreadCount` (personal), else the team counter `CnvUnreadCount`.
  final int unreadCount;
  final ConversationState state;
  final ConversationPriority priority;
  final String? assignedUserUuid;
  final String? assignedName;
  final String? teamUuid;
  final DateTime? lastMessageAt;
  final String? subject;
  final DateTime? serviceWindowEndsAt;
  final bool? windowOpen;
  final DateTime? snoozedUntil;

  /// `CnvRevision`: sent back on every update so a concurrent change is a 409.
  final int? revision;
  final String? customerUuid;
  final String? customerName;
  final String? crmContactUuid;
  final String? crmContactName;
  final String? crmLeadUuid;
  final String? crmLeadName;

  /// Ticket fields are optional because older API responses and conversations
  /// without a linked ticket do not include them.
  final String? supportTicketUuid;
  final String? supportTicketProtocol;
  final String? supportTicketStatus;
  final String? supportTicketTypeCode;
  final int? supportTicketRevision;
  final String? supportTicketTeamName;
  final List<TicketTimelineEvent> ticketTimeline;
  final DateTime? ticketSnapshotAt;
  final bool ticketSnapshotPresent;
  final String? closedBy;
  final String? closeReasonCode;
  final String? closeReasonName;
  final String? closeNote;
  final int reopenCount;

  /// `OfferExpiresAt`: the automatic assignment waits for the assignee to accept until then.
  final DateTime? offerExpiresAt;

  /// `AssigneePresence`: `CvpStatus` of the assignee (available, busy, away, offline) or null.
  final String? assigneePresence;
  final ChannelCapabilities? channelCapabilities;

  /// Original API row map when parsed from JSON (stored verbatim in the encrypted offline cache).
  final Map<String, Object?>? rawJson;

  ChannelGroup get channel => channelGroupOf(channelKind);

  bool get resolved => state == ConversationState.resolved;

  /// Name to show for the contact, falling back through phone, e-mail and channel identity.
  String? get contactLabel =>
      contactName ?? contactPhone ?? contactEmail ?? contactExternalId;

  /// The channel's reply window ended (free-form replies are refused by the API).
  bool isWindowClosed([DateTime? now]) {
    final ends = serviceWindowEndsAt;
    if (ends != null) return ends.isBefore(now ?? DateTime.now());
    return windowOpen == false;
  }

  /// The window closes within [within] (a hint to answer soon).
  bool isWindowClosing({
    Duration within = const Duration(hours: 2),
    DateTime? now,
  }) {
    final ends = serviceWindowEndsAt;
    if (ends == null) return false;
    final at = now ?? DateTime.now();
    return ends.isAfter(at) && ends.difference(at) <= within;
  }

  bool get hasLinks =>
      customerUuid != null || crmContactUuid != null || crmLeadUuid != null;

  static ConversationItem? fromJson(dynamic json) {
    if (json is! Map) return null;
    final uuid = _text(json, 'CnvUUID');
    if (uuid == null) return null;
    final mine = _int(json, 'MyUnreadCount');
    final windowOpen = json['WindowOpen'];
    return ConversationItem(
      uuid: uuid,
      channelName: _text(json, 'ChannelName'),
      channelKind: _text(json, 'ChannelKind'),
      accountUuid: _text(json, 'ConversationAccountCvaUUID'),
      accountName: _text(json, 'AccountName'),
      contactName: _text(json, 'ContactName'),
      contactPhone: _text(json, 'ContactPhone'),
      contactEmail: _text(json, 'ContactEmail'),
      contactExternalId: _text(json, 'ContactExternalId'),
      lastMessage: _text(json, 'LastMessage'),
      unreadCount: mine ?? _int(json, 'CnvUnreadCount') ?? 0,
      state: parseState(_text(json, 'CnvState')),
      priority: parsePriority(_text(json, 'CnvPriority')),
      assignedUserUuid: _text(json, 'AssignedUserUsrUUID'),
      assignedName: _text(json, 'AssignedName'),
      teamUuid: _text(json, 'SupportTeamStmUUID'),
      lastMessageAt: _time(json, 'CnvLastMessageAt'),
      subject: _text(json, 'CnvSubject'),
      serviceWindowEndsAt: _time(json, 'CnvServiceWindowEndsAt'),
      windowOpen: windowOpen is bool ? windowOpen : null,
      snoozedUntil: _time(json, 'CnvSnoozedUntil'),
      revision: _int(json, 'CnvRevision'),
      customerUuid: _text(json, 'RegCustomerRcuUUID'),
      customerName: _text(json, 'CustomerName'),
      crmContactUuid: _text(json, 'CrmContactCcoUUID'),
      crmContactName: _text(json, 'CrmContactName'),
      crmLeadUuid: _text(json, 'CrmLeadCleUUID'),
      crmLeadName: _text(json, 'CrmLeadName'),
      supportTicketUuid: _text(json, 'SupportTicketStkUUID'),
      supportTicketProtocol: _text(json, 'SupportTicketProtocol'),
      supportTicketStatus: _text(json, 'SupportTicketStatus'),
      supportTicketTypeCode: _text(json, 'SupportTicketTypeCode'),
      supportTicketRevision:
          _int(json, 'SupportTicketRevision') ?? _int(json, 'StkRevision'),
      supportTicketTeamName: _firstText(json, [
        'SupportTicketTeamName',
        'TicketTeamName',
      ]),
      ticketTimeline: TicketTimelineEvent.fromList(
        json['SupportTicketTimeline'] ?? json['TicketTimeline'],
      ),
      ticketSnapshotAt:
          _time(json, 'SupportTicketSnapshotAt') ??
          _time(json, 'TicketSnapshotAt'),
      ticketSnapshotPresent:
          json['SupportTicketSnapshotPresent'] == true ||
          json['TicketSnapshotPresent'] == true ||
          _time(json, 'SupportTicketSnapshotAt') != null ||
          _time(json, 'TicketSnapshotAt') != null,
      closedBy: _text(json, 'CnvClosedBy'),
      closeReasonCode: _text(json, 'CloseReasonCode'),
      closeReasonName: _text(json, 'CloseReasonName'),
      closeNote: _text(json, 'CnvCloseNote'),
      reopenCount: _int(json, 'CnvReopenCount') ?? 0,
      offerExpiresAt: _time(json, 'OfferExpiresAt'),
      assigneePresence: _text(json, 'AssigneePresence'),
      channelCapabilities: json['channelCapabilities'] == null
          ? null
          : ChannelCapabilities.fromJson(json['channelCapabilities']),
      rawJson: {
        for (final entry in json.entries) entry.key.toString(): entry.value,
      },
    );
  }

  /// Row map in the list API's format (exact [rawJson] when available, reconstructed otherwise).
  Map<String, Object?> toJson() =>
      rawJson ??
      {
        'CnvUUID': uuid,
        if (channelName != null) 'ChannelName': channelName,
        if (channelKind != null) 'ChannelKind': channelKind,
        if (accountUuid != null) 'ConversationAccountCvaUUID': accountUuid,
        if (accountName != null) 'AccountName': accountName,
        if (contactName != null) 'ContactName': contactName,
        if (contactPhone != null) 'ContactPhone': contactPhone,
        if (contactEmail != null) 'ContactEmail': contactEmail,
        if (contactExternalId != null) 'ContactExternalId': contactExternalId,
        if (lastMessage != null) 'LastMessage': lastMessage,
        'MyUnreadCount': unreadCount,
        'CnvUnreadCount': unreadCount,
        'CnvState': state.name,
        'CnvPriority': priority.name,
        if (assignedUserUuid != null) 'AssignedUserUsrUUID': assignedUserUuid,
        if (assignedName != null) 'AssignedName': assignedName,
        if (teamUuid != null) 'SupportTeamStmUUID': teamUuid,
        if (lastMessageAt != null)
          'CnvLastMessageAt': lastMessageAt!.toUtc().toIso8601String(),
        if (subject != null) 'CnvSubject': subject,
        if (serviceWindowEndsAt != null)
          'CnvServiceWindowEndsAt': serviceWindowEndsAt!
              .toUtc()
              .toIso8601String(),
        if (windowOpen != null) 'WindowOpen': windowOpen,
        if (snoozedUntil != null)
          'CnvSnoozedUntil': snoozedUntil!.toUtc().toIso8601String(),
        if (revision != null) 'CnvRevision': revision,
        if (customerUuid != null) 'RegCustomerRcuUUID': customerUuid,
        if (customerName != null) 'CustomerName': customerName,
        if (crmContactUuid != null) 'CrmContactCcoUUID': crmContactUuid,
        if (crmContactName != null) 'CrmContactName': crmContactName,
        if (crmLeadUuid != null) 'CrmLeadCleUUID': crmLeadUuid,
        if (crmLeadName != null) 'CrmLeadName': crmLeadName,
        if (supportTicketUuid != null)
          'SupportTicketStkUUID': supportTicketUuid,
        if (supportTicketProtocol != null)
          'SupportTicketProtocol': supportTicketProtocol,
        if (supportTicketStatus != null)
          'SupportTicketStatus': supportTicketStatus,
        if (supportTicketTypeCode != null)
          'SupportTicketTypeCode': supportTicketTypeCode,
        if (supportTicketRevision != null)
          'SupportTicketRevision': supportTicketRevision,
        if (supportTicketTeamName != null)
          'SupportTicketTeamName': supportTicketTeamName,
        if (ticketTimeline.isNotEmpty)
          'SupportTicketTimeline': [for (final e in ticketTimeline) e.toJson()],
        if (ticketSnapshotAt != null)
          'SupportTicketSnapshotAt': ticketSnapshotAt!
              .toUtc()
              .toIso8601String(),
        if (closedBy != null) 'CnvClosedBy': closedBy,
        if (closeReasonCode != null) 'CloseReasonCode': closeReasonCode,
        if (closeReasonName != null) 'CloseReasonName': closeReasonName,
        if (closeNote != null) 'CnvCloseNote': closeNote,
        'CnvReopenCount': reopenCount,
        if (offerExpiresAt != null)
          'OfferExpiresAt': offerExpiresAt!.toUtc().toIso8601String(),
        if (assigneePresence != null) 'AssigneePresence': assigneePresence,
        if (channelCapabilities != null)
          'channelCapabilities': channelCapabilities!.toJson(),
      };

  ConversationItem copyWith({
    int? unreadCount,
    bool clearOffer = false,
    ChannelCapabilities? channelCapabilities,
  }) => ConversationItem(
    uuid: uuid,
    channelName: channelName,
    channelKind: channelKind,
    accountUuid: accountUuid,
    accountName: accountName,
    contactName: contactName,
    contactPhone: contactPhone,
    contactEmail: contactEmail,
    contactExternalId: contactExternalId,
    lastMessage: lastMessage,
    unreadCount: unreadCount ?? this.unreadCount,
    state: state,
    priority: priority,
    assignedUserUuid: assignedUserUuid,
    assignedName: assignedName,
    teamUuid: teamUuid,
    lastMessageAt: lastMessageAt,
    subject: subject,
    serviceWindowEndsAt: serviceWindowEndsAt,
    windowOpen: windowOpen,
    snoozedUntil: snoozedUntil,
    revision: revision,
    customerUuid: customerUuid,
    customerName: customerName,
    crmContactUuid: crmContactUuid,
    crmContactName: crmContactName,
    crmLeadUuid: crmLeadUuid,
    crmLeadName: crmLeadName,
    supportTicketUuid: supportTicketUuid,
    supportTicketProtocol: supportTicketProtocol,
    supportTicketStatus: supportTicketStatus,
    supportTicketTypeCode: supportTicketTypeCode,
    closedBy: closedBy,
    closeReasonCode: closeReasonCode,
    closeReasonName: closeReasonName,
    closeNote: closeNote,
    reopenCount: reopenCount,
    offerExpiresAt: clearOffer ? null : offerExpiresAt,
    assigneePresence: assigneePresence,
    channelCapabilities: channelCapabilities ?? this.channelCapabilities,
    supportTicketRevision: supportTicketRevision,
    supportTicketTeamName: supportTicketTeamName,
    ticketTimeline: ticketTimeline,
    ticketSnapshotAt: ticketSnapshotAt,
    ticketSnapshotPresent: ticketSnapshotPresent,
    rawJson: rawJson,
  );

  ConversationItem withChannelCapabilities(ChannelCapabilities? value) =>
      copyWith(channelCapabilities: value);

  ConversationItem withTicketResult(Map<dynamic, dynamic> ticket) {
    final merged = <String, Object?>{...toJson()};
    void put(String target, List<String> keys) {
      for (final key in keys) {
        if (ticket[key] != null) {
          merged[target] = ticket[key];
          return;
        }
      }
    }

    put('SupportTicketStkUUID', [
      'SupportTicketStkUUID',
      'SupportTicketUUID',
      'StkUUID',
      'uuid',
    ]);
    put('SupportTicketProtocol', [
      'SupportTicketProtocol',
      'SupportTicketID',
      'Protocol',
      'protocol',
    ]);
    put('SupportTicketStatus', ['SupportTicketStatus', 'Status', 'status']);
    put('SupportTicketRevision', [
      'SupportTicketRevision',
      'StkRevision',
      'revision',
    ]);
    put('SupportTicketTeamName', [
      'SupportTicketTeamName',
      'SupportTeamName',
      'TeamName',
      'teamName',
    ]);
    put('SupportTicketTimeline', ['SupportTicketTimeline', 'timeline']);
    put('SupportTicketSnapshotAt', ['SupportTicketSnapshotAt', 'snapshotAt']);
    put('SupportTicketSnapshotPresent', [
      'SupportTicketSnapshotPresent',
      'snapshotPresent',
      'ResolutionSnapshotAvailable',
    ]);
    put('SupportTicketSnapshotAt', [
      'SupportTicketSnapshotAt',
      'snapshotAt',
      'ResolutionSnapshotAt',
    ]);
    return ConversationItem.fromJson(merged) ?? this;
  }
}

class TicketTimelineEvent {
  const TicketTimelineEvent({
    required this.kind,
    required this.sector,
    this.message,
    this.note,
    this.createdAt,
  });

  final String kind;
  final String sector;
  /// Customer-safe event text returned by the API. This is distinct from [note],
  /// which is an attendant-only internal note.
  final String? message;
  final String? note;
  final DateTime? createdAt;

  static TicketTimelineEvent? fromJson(dynamic json) {
    if (json is! Map) return null;
    return TicketTimelineEvent(
      kind: _firstText(json, ['kind', 'event', 'Type']) ?? 'transfer',
      sector: _firstText(json, [
            'sector',
            'teamName',
            'SupportTeamName',
            'DestinationTeamName',
          ]) ??
          '',
      message: _firstText(json, ['message', 'Message', 'customerSafeMessage']),
      note: _firstText(json, ['note', 'internalNote', 'Note']),
      createdAt: _time(json, 'createdAt') ??
          _time(json, 'CreatedAt') ??
          _time(json, 'DateCreated'),
    );
  }

  static List<TicketTimelineEvent> fromList(dynamic json) => [
    if (json is List)
      for (final item in json) ?fromJson(item),
  ];

  Map<String, Object?> toJson() => {
    'kind': kind,
    'sector': sector,
    if (message != null) 'message': message,
    if (note != null) 'note': note,
    if (createdAt != null) 'createdAt': createdAt!.toUtc().toIso8601String(),
  };
}

class TicketMutationResult {
  const TicketMutationResult({this.conversation, this.ticket});

  final ConversationItem? conversation;
  final Map<dynamic, dynamic>? ticket;

  static TicketMutationResult fromBody(dynamic body) {
    final data = dataOf(body) ?? (body is Map ? body : const {});
    final conversation = ConversationItem.fromJson(
      data['conversation'] ?? data['item'],
    );
    // Support desk mutations return the canonical ticket directly in `data`.
    // Keep accepting the older nested shape for compatibility with existing
    // tenants and fixtures.
    final ticket = data['ticket'] is Map ? data['ticket'] as Map : data;
    return TicketMutationResult(conversation: conversation, ticket: ticket);
  }
}

class ConversationCloseReason {
  const ConversationCloseReason({
    required this.uuid,
    required this.code,
    required this.name,
  });

  final String uuid;
  final String code;
  final String name;

  static ConversationCloseReason? fromJson(dynamic json) {
    if (json is! Map) return null;
    final uuid = _text(json, 'CcrUUID');
    final code = _text(json, 'CcrCode');
    if (uuid == null || code == null) return null;
    return ConversationCloseReason(
      uuid: uuid,
      code: code,
      name: _text(json, 'CcrName') ?? code,
    );
  }
}

enum MessageDirection { inbound, outbound, internal }

enum MessageDelivery { received, queued, sent, delivered, read, failed }

MessageDelivery parseDelivery(String? value) => switch (value) {
  'queued' => MessageDelivery.queued,
  'sent' => MessageDelivery.sent,
  'delivered' => MessageDelivery.delivered,
  'read' => MessageDelivery.read,
  'failed' => MessageDelivery.failed,
  _ => MessageDelivery.received,
};

class MessageItem {
  const MessageItem({
    required this.uuid,
    required this.body,
    required this.direction,
    required this.delivery,
    this.sentAt,
    this.authorType,
    this.authorName,
    this.kind,
    this.error,
    this.media,
    this.importState = 'none',
    this.mediaScanState,
    this.clientMessageId,
    this.rawJson,
  });

  final String uuid;
  final String body;
  final MessageDirection direction;
  final MessageDelivery delivery;
  final DateTime? sentAt;
  final String? authorType;
  final String? authorName;
  final String? kind;
  final String? error;

  /// Stored media (`CnmMediaJson`); never a URL: the bytes come from the authenticated proxy.
  final MediaInfo? media;

  /// `CnmMediaImportState`: none, pending (provider media being downloaded), done, failed.
  final String importState;

  /// `CnmMediaScanState`: pending, clean, infected, unavailable, skipped, or null (legacy / non-media, treated
  /// as clean for display).
  final String? mediaScanState;

  /// `CnmClientMessageId`: idempotency key sent by the client, used to dedupe outbox bubbles.
  final String? clientMessageId;

  /// Original API row map when parsed from JSON (stored in the encrypted offline cache).
  final Map<String, Object?>? rawJson;

  bool get isNote => direction == MessageDirection.internal || kind == 'note';

  /// Media kinds of the contract (`image|audio|video|document`).
  bool get isMediaKind => mediaKinds.contains(kind);

  bool get hasMedia => media != null;

  /// Inbound media still being imported from the provider ("Baixando mídia…").
  bool get mediaImporting =>
      media == null && isMediaKind && importState == 'pending';

  /// Import gave up: the message keeps its label body ("Mídia indisponível").
  bool get mediaUnavailable =>
      media == null && isMediaKind && importState == 'failed';

  /// Stored media waiting for the asynchronous antivirus worker ("Verificando antivírus…").
  bool get mediaScanPending => isMediaKind && mediaScanState == 'pending';

  /// Stored media blocked by the antivirus ("Arquivo bloqueado pelo antivírus").
  bool get mediaScanInfected => isMediaKind && mediaScanState == 'infected';

  /// Antivirus scan failed five times: the file stays blocked ("Não foi possível verificar").
  bool get mediaScanUnavailable =>
      isMediaKind && mediaScanState == 'unavailable';

  static MessageItem? fromJson(dynamic json) {
    if (json is! Map) return null;
    final uuid = _text(json, 'CnmUUID');
    if (uuid == null) return null;
    final kind = _text(json, 'CnmKind');
    final direction = switch (_text(json, 'CnmDirection')) {
      'outbound' => MessageDirection.outbound,
      'internal' => MessageDirection.internal,
      _ =>
        kind == 'note' ? MessageDirection.internal : MessageDirection.inbound,
    };
    return MessageItem(
      uuid: uuid,
      body: json['CnmBody']?.toString() ?? '',
      direction: direction,
      delivery: parseDelivery(_text(json, 'CnmDelivery')),
      sentAt: _time(json, 'CnmSentAt'),
      authorType: _text(json, 'CnmAuthorType'),
      authorName: _text(json, 'AuthorName'),
      kind: kind,
      error: _text(json, 'CnmError'),
      media: MediaInfo.fromJson(json['CnmMediaJson']),
      importState: _text(json, 'CnmMediaImportState') ?? 'none',
      mediaScanState: _text(json, 'CnmMediaScanState'),
      clientMessageId:
          _text(json, 'CnmClientMessageId') ?? _text(json, 'clientMessageId'),
      rawJson: {
        for (final entry in json.entries) entry.key.toString(): entry.value,
      },
    );
  }

  Map<String, Object?> toJson() =>
      rawJson ??
      {
        'CnmUUID': uuid,
        'CnmBody': body,
        'CnmDirection': direction.name,
        'CnmDelivery': delivery.name,
        if (sentAt != null) 'CnmSentAt': sentAt!.toUtc().toIso8601String(),
        if (authorType != null) 'CnmAuthorType': authorType,
        if (authorName != null) 'AuthorName': authorName,
        if (kind != null) 'CnmKind': kind,
        if (error != null) 'CnmError': error,
        if (media != null) 'CnmMediaJson': media!.toJson(),
        'CnmMediaImportState': importState,
        if (mediaScanState != null) 'CnmMediaScanState': mediaScanState,
        if (clientMessageId != null) 'CnmClientMessageId': clientMessageId,
      };
}

const mediaKinds = {'image', 'audio', 'video', 'document'};

/// `CnmMediaJson`: `{storageBucketUUID,key,fileName,contentType,size,sha256,durationMs,voice}`.
/// The API returns it from the upload (with optional `scan`: `pending|clean|skipped`) and the
/// client sends it back unchanged when sending.
class MediaInfo {
  const MediaInfo({
    required this.storageBucketUuid,
    required this.key,
    required this.fileName,
    required this.contentType,
    required this.size,
    this.sha256,
    this.durationMs,
    this.voice = false,
    this.scan,
  });

  final String storageBucketUuid;
  final String key;
  final String fileName;
  final String contentType;
  final int size;
  final String? sha256;
  final int? durationMs;
  final bool voice;

  /// Initial scan state returned by the upload endpoint (`pending`, `clean`, `skipped`), passed
  /// back when creating the message so the DB stores `CnmMediaScanState`.
  final String? scan;

  bool get isImage => contentType.startsWith('image/');
  bool get isAudio => contentType.startsWith('audio/');
  bool get isVideo => contentType.startsWith('video/');

  /// Message `kind` for this media.
  String get kind => isImage
      ? 'image'
      : isAudio
      ? 'audio'
      : isVideo
      ? 'video'
      : 'document';

  /// Accepts the object or its JSON text (the column is stored as text).
  static MediaInfo? fromJson(dynamic json) {
    var value = json;
    if (value is String && value.trim().startsWith('{')) {
      try {
        value = jsonDecode(value);
      } on FormatException {
        return null;
      }
    }
    if (value is! Map) return null;
    final key = _text(value, 'key');
    if (key == null) return null;
    final voice = value['voice'];
    return MediaInfo(
      storageBucketUuid: _text(value, 'storageBucketUUID') ?? '',
      key: key,
      fileName: _text(value, 'fileName') ?? 'file',
      contentType: _text(value, 'contentType') ?? 'application/octet-stream',
      size: _int(value, 'size') ?? 0,
      sha256: _text(value, 'sha256'),
      durationMs: _int(value, 'durationMs'),
      voice: voice == 1 || voice == true || voice == '1',
      scan: _text(value, 'scan'),
    );
  }

  Map<String, Object?> toJson() => {
    'storageBucketUUID': storageBucketUuid,
    'key': key,
    'fileName': fileName,
    'contentType': contentType,
    'size': size,
    'sha256': sha256,
    'durationMs': durationMs,
    'voice': voice ? 1 : 0,
  };
}

/// One page of messages, oldest first, plus the cursor of the next older page.
class MessagePage {
  const MessagePage({required this.items, this.nextBefore});

  final List<MessageItem> items;
  final String? nextBefore;

  static MessagePage fromBody(dynamic body) {
    final parsed = [
      for (final item in itemsOf(body)) ?MessageItem.fromJson(item),
    ];
    final data = dataOf(body);
    final cursor =
        data?['nextBefore'] ?? (body is Map ? body['nextBefore'] : null);
    final next = cursor?.toString();
    return MessagePage(
      // The API answers newest first; the thread reads oldest to newest.
      items: parsed.reversed.toList(),
      nextBefore: next == null || next.isEmpty ? null : next,
    );
  }
}

class QuickReply {
  const QuickReply({
    required this.uuid,
    required this.shortcut,
    required this.title,
    required this.body,
    this.accountUuid,
    this.active = true,
  });

  final String uuid;
  final String shortcut;
  final String title;
  final String body;
  final String? accountUuid;
  final bool active;

  static QuickReply? fromJson(dynamic json) {
    if (json is! Map) return null;
    final uuid = _text(json, 'CqrUUID');
    final shortcut = _text(json, 'CqrShortcut');
    if (uuid == null || shortcut == null) return null;
    return QuickReply(
      uuid: uuid,
      shortcut: shortcut,
      title: _text(json, 'CqrTitle') ?? shortcut,
      body: json['CqrBody']?.toString() ?? '',
      accountUuid: _text(json, 'ConversationAccountCvaUUID'),
      active: (_int(json, 'CqrStatus') ?? 1) == 1,
    );
  }
}

/// A member or a support team a conversation can be transferred to.
/// Presence status of an attendant (`CvpStatus`).
enum PresenceStatus { available, busy, away, offline }

PresenceStatus parsePresenceStatus(String? value) => switch (value) {
  'available' => PresenceStatus.available,
  'busy' => PresenceStatus.busy,
  'away' => PresenceStatus.away,
  _ => PresenceStatus.offline,
};

/// `item` of `GET/PUT /conversations/presence` (and the heartbeat): the caller's presence.
class AgentPresence {
  const AgentPresence({
    this.status = PresenceStatus.offline,
    this.mobileDuty = false,
    this.capacity = 5,
    this.shiftEndsAt,
    this.lastHeartbeatAt,
    this.openAssigned = 0,
    this.eligible = false,
  });

  final PresenceStatus status;
  final bool mobileDuty;
  final int capacity;
  final DateTime? shiftEndsAt;
  final DateTime? lastHeartbeatAt;
  final int openAssigned;
  final bool eligible;

  static AgentPresence fromJson(dynamic json) {
    if (json is! Map) return const AgentPresence();
    final duty = json['CvpMobileDuty'];
    final eligible = json['Eligible'];
    return AgentPresence(
      status: parsePresenceStatus(_text(json, 'CvpStatus')),
      mobileDuty: duty == true || duty == 1 || duty == '1',
      capacity: (_int(json, 'CvpCapacity') ?? 5).clamp(1, 50),
      shiftEndsAt: _time(json, 'CvpShiftEndsAt'),
      lastHeartbeatAt: _time(json, 'CvpLastHeartbeatAt'),
      openAssigned: _int(json, 'OpenAssigned') ?? 0,
      eligible: eligible == true || eligible == 1 || eligible == '1',
    );
  }
}

/// One attendant of `GET /conversations/presence/team`.
class TeamPresence {
  const TeamPresence({
    required this.uuid,
    required this.name,
    required this.status,
    this.mobileDuty = false,
    this.capacity = 5,
    this.openAssigned = 0,
    this.eligible = false,
  });

  final String uuid;
  final String name;
  final PresenceStatus status;
  final bool mobileDuty;
  final int capacity;
  final int openAssigned;
  final bool eligible;

  static TeamPresence? fromJson(dynamic json) {
    if (json is! Map) return null;
    final uuid = _text(json, 'AgentUserUUID');
    if (uuid == null) return null;
    final duty = json['CvpMobileDuty'];
    final eligible = json['Eligible'];
    return TeamPresence(
      uuid: uuid,
      name: _text(json, 'Name') ?? uuid,
      status: parsePresenceStatus(_text(json, 'CvpStatus')),
      mobileDuty: duty == true || duty == 1 || duty == '1',
      capacity: _int(json, 'CvpCapacity') ?? 5,
      openAssigned: _int(json, 'OpenAssigned') ?? 0,
      eligible: eligible == true || eligible == 1 || eligible == '1',
    );
  }
}

class Assignee {
  const Assignee({required this.uuid, required this.name, this.isTeam = false});

  final String uuid;
  final String name;
  final bool isTeam;
}

class ConversationAccount {
  const ConversationAccount({required this.uuid, required this.name});

  final String uuid;
  final String name;
}

class UnreadSummary {
  const UnreadSummary({
    this.assignedUnread = 0,
    this.unassignedOpen = 0,
    this.assignedOpen = 0,
  });

  final int assignedUnread;
  final int unassignedOpen;
  final int assignedOpen;

  static UnreadSummary fromBody(dynamic body) {
    final data = dataOf(body);
    if (data == null) return const UnreadSummary();
    return UnreadSummary(
      assignedUnread: _int(data, 'assignedUnread') ?? 0,
      unassignedOpen: _int(data, 'unassignedOpen') ?? 0,
      assignedOpen: _int(data, 'assignedOpen') ?? 0,
    );
  }
}

/// One entry of the long-poll feed.
class ConversationChange {
  const ConversationChange({
    required this.conversationUuid,
    required this.kind,
  });

  final String conversationUuid;
  final String kind;

  bool get isMessage => kind == 'message';
}

/// Answer of `GET /conversations/events`.
class EventsBatch {
  const EventsBatch({
    required this.cursor,
    this.items = const [],
    this.more = false,
    this.resync = false,
  });

  final String? cursor;
  final List<ConversationChange> items;
  final bool more;
  final bool resync;

  static EventsBatch fromBody(dynamic body) {
    final data = dataOf(body);
    final items = data?['items'];
    return EventsBatch(
      cursor: data?['cursor']?.toString(),
      items: [
        if (items is List)
          for (final item in items)
            if (item is Map && item['ConversationCnvUUID'] != null)
              ConversationChange(
                conversationUuid: item['ConversationCnvUUID'].toString(),
                kind: item['kind']?.toString() ?? 'conversation',
              ),
      ],
      more: data?['more'] == true,
      resync: data?['resync'] == true,
    );
  }
}
