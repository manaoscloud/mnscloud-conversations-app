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
    return [
      for (final item in itemsOf(body))
        ?ConversationItem.fromJson(item),
    ];
  }

  Future<ConversationItem?> get(String uuid) async {
    final body = await client.get('conversations/$uuid');
    return ConversationItem.fromJson(dataOf(body));
  }

  Future<MessagePage> messages(String uuid, {String? before}) async {
    final body = await client.get(
      'conversations/$uuid/messages',
      query: {'limit': '$messagePageSize', 'before': before},
    );
    return MessagePage.fromBody(body);
  }

  /// Sends a reply (`text`) or an internal note (`note`). The same [clientMessageId] on a retry
  /// returns the stored message: the channel is never dispatched twice.
  Future<void> sendMessage(
    String uuid, {
    required bool note,
    required String body,
    required String clientMessageId,
  }) => client.post(
    'conversations/$uuid/messages',
    body: {
      'kind': note ? 'note' : 'text',
      'body': body,
      'clientMessageId': clientMessageId,
    },
  );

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

  Future<List<QuickReply>> quickReplies({String? accountUuid}) async {
    final body = await client.get(
      'conversations/quick-replies',
      query: {'status': '1', 'limit': '500', 'accountUUID': accountUuid},
    );
    return [
      for (final item in itemsOf(body))
        ?QuickReply.fromJson(item),
    ];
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
              name: item['Name']?.toString() ?? item['SupportTeamUUID'].toString(),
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
}
