import '../conversations/models.dart' show dataOf, itemsOf;
import '../core/api_client.dart';
import 'offline_models.dart';

/// Typed calls of `/api/v1/conversations/app/offline-*`.
class OfflineApi {
  OfflineApi(this.client);

  final ApiClient client;

  /// `GET /conversations/app/offline-policy`: tenant policy (defaults when none) + `canManage`.
  Future<OfflinePolicy> getPolicy() async {
    final body = await client.get('conversations/app/offline-policy');
    final data = dataOf(body) ?? (body is Map ? body : null);
    if (data == null) return const OfflinePolicy();
    return OfflinePolicy.fromJson(data);
  }

  /// `PUT /conversations/app/offline-policy`: updates policy with optimistic locking [revision].
  Future<OfflinePolicy> setPolicy(OfflinePolicy policy) async {
    final body = await client.put(
      'conversations/app/offline-policy',
      body: policy.toJson(),
    );
    final data = dataOf(body) ?? (body is Map ? body : null);
    if (data == null) return policy;
    return OfflinePolicy.fromJson(data).copyWith(canManage: true);
  }

  /// `POST /conversations/app/offline-grants`: issues or renews the active grant for [deviceId]
  /// (32 lowercase hex) and returns the grant, active policy, and any previous grant state.
  Future<OfflineGrantIssueResult> issueGrant({
    required String deviceId,
    String? deviceLabel,
  }) async {
    final body = await client.post(
      'conversations/app/offline-grants',
      body: {
        'deviceId': deviceId,
        if (deviceLabel != null && deviceLabel.trim().isNotEmpty)
          'deviceLabel': deviceLabel.trim(),
      },
      retry: false,
    );
    final data = dataOf(body) ?? (body is Map ? body : null);
    if (data == null) {
      throw const ApiException(502, code: 'INVALID_RESPONSE');
    }
    final rawGrant = data['grant'];
    final grant = rawGrant is Map
        ? OfflineGrant.fromJson(rawGrant)
        : OfflineGrant.fromJson(data);
    if (grant == null) {
      throw const ApiException(502, code: 'INVALID_RESPONSE');
    }
    final rawPolicy = data['policy'];
    final policy = rawPolicy is Map
        ? OfflinePolicy.fromJson(rawPolicy)
        : const OfflinePolicy();
    final previous = PreviousOfflineGrant.fromJson(data['previous']);
    return OfflineGrantIssueResult(
      grant: grant,
      policy: policy,
      previous: previous,
    );
  }

  /// `GET /conversations/app/offline-grants?scope=own|all&search&limit&offset`.
  Future<OfflineGrantsPage> listGrants({
    String scope = 'own',
    String? search,
    int limit = 50,
    int offset = 0,
  }) async {
    final body = await client.get(
      'conversations/app/offline-grants',
      query: {
        'scope': scope,
        'search': search?.trim(),
        'limit': '$limit',
        'offset': '$offset',
      },
    );
    final data = dataOf(body);
    final rawItems = itemsOf(body);
    final items = [
      for (final item in rawItems) ?OfflineGrant.fromJson(item),
    ];
    final totalRaw = data?['total'];
    final total = totalRaw is int
        ? totalRaw
        : (totalRaw is num
              ? totalRaw.toInt()
              : int.tryParse('${totalRaw ?? ''}') ?? items.length);
    return OfflineGrantsPage(items: items, total: total);
  }

  /// `POST /conversations/app/offline-grants/:uuid/revoke`.
  Future<OfflineGrant?> revokeGrant(String grantUuid) async {
    final body = await client.post(
      'conversations/app/offline-grants/${Uri.encodeComponent(grantUuid)}/revoke',
      retry: false,
    );
    final data = dataOf(body) ?? (body is Map ? body : null);
    if (data == null) return null;
    final rawGrant = data['grant'];
    return OfflineGrant.fromJson(rawGrant is Map ? rawGrant : data);
  }
}
