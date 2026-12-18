import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mnscloud_conversations_app/src/core/api_client.dart';

class RecordedRequest {
  RecordedRequest(this.method, this.uri, this.headers, this.body);

  final String method;
  final Uri uri;
  final Map<String, String> headers;
  final String body;

  String get path => uri.path;

  /// Path after the API base (`/api/v1/`), without the query.
  String get route => uri.path.replaceFirst('/api/v1/', '');

  Map<String, dynamic> get json => body.isEmpty
      ? <String, dynamic>{}
      : jsonDecode(body) as Map<String, dynamic>;
}

typedef Handler = FutureOr<http.Response> Function(RecordedRequest request);

/// In-memory API: routes by `METHOD route` (route without `/api/v1/` and query). Unknown routes
/// answer 404. Every request is recorded.
class FakeBackend {
  final List<RecordedRequest> requests = [];
  final Map<String, Handler> _routes = {};

  /// While true every call fails without an answer (status 0), as when the network is down.
  bool down = false;

  void on(String method, String route, Handler handler) =>
      _routes['$method $route'] = handler;

  void json(String method, String route, Object? body, {int status = 200}) =>
      on(method, route, (_) => jsonResponse(body, status));

  static http.Response jsonResponse(Object? body, [int status = 200]) =>
      http.Response(
        jsonEncode(body),
        status,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );

  Iterable<RecordedRequest> where(String method, String route) =>
      requests.where((r) => r.method == method && r.route == route);

  late final MockClient client = MockClient.streaming((
    request,
    bodyStream,
  ) async {
    final body = await bodyStream.bytesToString();
    final recorded = RecordedRequest(
      request.method,
      request.url,
      Map<String, String>.from(request.headers),
      body,
    );
    requests.add(recorded);
    if (down) throw http.ClientException('network down');
    final handler = _routes['${request.method} ${recorded.route}'];
    final response = handler == null
        ? jsonResponse({'status': 'error', 'message': 'not found'}, 404)
        : await handler(recorded);
    return http.StreamedResponse(
      Stream.value(response.bodyBytes),
      response.statusCode,
      headers: response.headers,
      request: request,
    );
  });

  /// An [ApiClient] over this backend with a CSRF cookie and no retry delays.
  ApiClient api({
    Map<String, String> cookies = const {csrfCookieName: 'csrf-token-1'},
    void Function(String url)? navigate,
    List<Duration> retryDelays = const [Duration.zero, Duration.zero],
  }) => ApiClient(
    client: client,
    baseUrl: '/api/v1',
    cookies: (name) => cookies[name],
    navigate: navigate ?? (_) {},
    platform: 'web',
    retryDelays: retryDelays,
    sleep: (_) async {},
  );
}

Map<String, Object?> conversationJson(
  String uuid, {
  String? name = 'Maria Souza',
  String kind = 'whatsapp-cloud',
  String state = 'open',
  String? assignedTo,
  int unread = 0,
  int revision = 1,
  String? lastMessage = 'Olá, preciso de ajuda',
  String? windowEndsAt,
  bool? windowOpen,
  String? customerUuid,
  String? customerName,
  String? accountUuid,
  String priority = 'normal',
  String? offerExpiresAt,
  String? supportTicketUuid,
  String? supportTicketProtocol,
  String? supportTicketStatus,
  String? supportTicketTypeCode,
}) => {
  'CnvUUID': uuid,
  'ChannelName': 'Canal $kind',
  'ChannelKind': kind,
  'ContactName': name,
  'ContactPhone': '+5592988887777',
  'LastMessage': lastMessage,
  'CnvUnreadCount': unread,
  'MyUnreadCount': unread,
  'CnvState': state,
  'CnvPriority': priority,
  'AssignedUserUsrUUID': assignedTo,
  'CnvLastMessageAt': '2026-12-04T15:30:00Z',
  'CnvServiceWindowEndsAt': windowEndsAt,
  'WindowOpen': windowOpen,
  'CnvRevision': revision,
  'RegCustomerRcuUUID': customerUuid,
  'CustomerName': customerName,
  'ConversationAccountCvaUUID': accountUuid,
  'OfferExpiresAt': offerExpiresAt,
  'SupportTicketStkUUID': supportTicketUuid,
  'SupportTicketProtocol': supportTicketProtocol,
  'SupportTicketStatus': supportTicketStatus,
  'SupportTicketTypeCode': supportTicketTypeCode,
};

/// `item` of the presence routes.
Map<String, Object?> presenceJson({
  String status = 'available',
  bool mobileDuty = false,
  int capacity = 5,
  String? shiftEndsAt,
  int openAssigned = 1,
  bool eligible = true,
}) => {
  'AgentUserUUID': 'user-1',
  'CvpStatus': status,
  'CvpMobileDuty': mobileDuty,
  'CvpCapacity': capacity,
  'CvpShiftEndsAt': shiftEndsAt,
  'CvpLastHeartbeatAt': null,
  'OpenAssigned': openAssigned,
  'Eligible': eligible,
};

Map<String, Object?> messageJson(
  String uuid,
  String body, {
  String direction = 'inbound',
  String delivery = 'received',
  String sentAt = '2026-12-04T15:00:00Z',
  String kind = 'text',
}) => {
  'CnmUUID': uuid,
  'CnmBody': body,
  'CnmDirection': direction,
  'CnmDelivery': delivery,
  'CnmSentAt': sentAt,
  'CnmKind': kind,
  'CnmAuthorType': direction == 'inbound' ? 'contact' : 'agent',
  'AuthorName': direction == 'inbound' ? null : 'Atendente',
};

Map<String, Object?> listBody(
  List<Object?> items, {
  Map<String, Object?>? extra,
}) => {
  'status': 'success',
  'data': {'items': items, 'total': items.length, ...?extra},
};
