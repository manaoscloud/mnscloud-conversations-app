import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart' show MediaType;

import '../version/client_identity.dart';
import 'browser.dart' as browser;
import 'ids.dart';

/// Name of the App's CSRF cookie (`mnscloud_csrf`, readable by the page by design) and the header
/// that echoes it on every mutating call (`X-CSRF-Token`), exactly like the App's API interceptor.
const csrfCookieName = 'mnscloud_csrf';
const csrfHeaderName = 'X-CSRF-Token';

/// Where an unauthenticated user goes: the App sign-in returns to this client (App section 7).
const signInUrl = '/signin?returnUrl=/conversations-app/';
const signOutUrl = '/signin';

/// A failed API call. [status] 0 means the request never got an answer (offline, timeout).
class ApiException implements Exception {
  const ApiException(this.status, {this.code, this.message});

  final int status;
  final String? code;
  final String? message;

  bool get isNetwork => status == 0;
  bool get isUnauthorized => status == 401;

  /// The edge answered but the API behind it is down (502/503/504): handled like no answer.
  bool get isUnavailable => status == 502 || status == 503 || status == 504;
  bool get isConflict => status == 409;

  @override
  String toString() => 'ApiException($status, $code, $message)';
}

typedef CookieReader = String? Function(String name);
typedef UrlNavigator = void Function(String url);

/// Same-origin client of the MNSCloud API with the App session.
///
/// The session is the App's HttpOnly cookie: this class never sees a token. It sends the cookie
/// (credentials), the CSRF header on mutations, the selected `X-Environment-UUID` and the client
/// identity headers. A 401 leaves for the App sign-in once. Calls that failed without an answer
/// (network, timeout, 5xx, 408, 429) are retried with the same `Idempotency-Key`, so a retried
/// message is the same message.
class ApiClient {
  ApiClient({
    http.Client? client,
    String? baseUrl,
    CookieReader? cookies,
    UrlNavigator? navigate,
    this._platform,
    this.retryDelays = const [
      Duration(milliseconds: 400),
      Duration(milliseconds: 1200),
    ],
    Future<void> Function(Duration)? sleep,
  }) : _client = client ?? browser.createHttpClient(),
       _base = normalizedApiBase(baseUrl),
       _cookies = cookies ?? browser.readCookie,
       _navigate = navigate ?? browser.navigateTo,
       _sleep = sleep ?? Future<void>.delayed;

  final http.Client _client;
  final String _base;
  final CookieReader _cookies;
  final UrlNavigator _navigate;
  final String? _platform;
  final Future<void> Function(Duration) _sleep;

  /// Delays between automatic retries (its length is the retry count).
  final List<Duration> retryDelays;

  /// Selected environment (tenant), sent as `X-Environment-UUID` on tenant endpoints.
  String? environmentUuid;

  /// Same-origin path the sign-in returns to (a notification deep link); the client root when null.
  String? returnPath;

  bool _leaving = false;

  /// True once a 401 started the sign-in redirect.
  bool get leaving => _leaving;

  /// Session endpoints are the same with or without a tenant (the App's `sessionEndpoint`).
  static bool isSessionEndpoint(String path) {
    final normalized = path.replaceFirst(RegExp(r'^/'), '').split('?').first;
    const prefixes = ['auth', 'user', 'health', 'openapi.yaml', 'docs'];
    return prefixes.any((p) => normalized == p || normalized.startsWith('$p/'));
  }

  /// The App sends the tenant on every tenant endpoint and on `user/me`.
  static bool sendsEnvironment(String path) {
    final normalized = path.replaceFirst(RegExp(r'^/'), '').split('?').first;
    return !isSessionEndpoint(path) || normalized == 'user/me';
  }

  Uri _uri(String path, Map<String, String?>? query) {
    final clean = path.replaceFirst(RegExp(r'^/'), '');
    final params = <String, String>{
      for (final entry in (query ?? const <String, String?>{}).entries)
        if (entry.value != null && entry.value!.isNotEmpty)
          entry.key: entry.value!,
    };
    final uri = Uri.parse('$_base/$clean');
    if (params.isEmpty) return uri;
    final merged = <String, String>{...uri.queryParameters, ...params};
    return uri.replace(queryParameters: merged);
  }

  /// Headers of one call; [mutating] adds the CSRF header from the App cookie.
  Map<String, String> headersFor(
    String path, {
    bool mutating = false,
    bool hasBody = false,
    String? idempotencyKey,
  }) {
    final headers = <String, String>{
      'Accept': 'application/json',
      ...clientHeaders(platform: _platform),
    };
    final environment = environmentUuid;
    if (environment != null && sendsEnvironment(path)) {
      headers['X-Environment-UUID'] = environment;
    }
    if (hasBody) headers['Content-Type'] = 'application/json';
    if (mutating) {
      final csrf = _cookies(csrfCookieName);
      if (csrf != null && csrf.isNotEmpty) headers[csrfHeaderName] = csrf;
      if (idempotencyKey != null) headers['Idempotency-Key'] = idempotencyKey;
    }
    return headers;
  }

  Future<dynamic> get(
    String path, {
    Map<String, String?>? query,
    Duration timeout = const Duration(seconds: 30),
  }) => _send('GET', path, query: query, timeout: timeout);

  Future<dynamic> post(String path, {Object? body, bool retry = true}) =>
      _send('POST', path, body: body ?? const <String, Object?>{}, retry: retry);

  Future<dynamic> put(String path, {Object? body}) =>
      _send('PUT', path, body: body ?? const <String, Object?>{});

  Future<dynamic> delete(String path, {Object? body}) =>
      _send('DELETE', path, body: body);

  /// `multipart/form-data` upload (field `file` plus [fields]). Same headers as every mutation
  /// (cookie, CSRF, environment). Not retried automatically: the attendant picks again. The
  /// browser client has no upload progress events, so callers show an indeterminate indicator.
  Future<dynamic> upload(
    String path, {
    required Uint8List bytes,
    required String fileName,
    String? contentType,
    Map<String, String> fields = const {},
    Duration timeout = const Duration(seconds: 120),
  }) async {
    final request = http.MultipartRequest('POST', _uri(path, null));
    request.headers.addAll(
      headersFor(path, mutating: true, idempotencyKey: newUuidV4()),
    );
    request.fields.addAll(fields);
    request.files.add(
      http.MultipartFile.fromBytes(
        'file',
        bytes,
        filename: fileName,
        contentType: _mediaType(contentType),
      ),
    );
    return await _decode(await _roundTrip(request, timeout));
  }

  static MediaType? _mediaType(String? value) {
    if (value == null || !value.contains('/')) return null;
    try {
      return MediaType.parse(value);
    } on FormatException {
      return null;
    }
  }

  /// Raw bytes of an authenticated GET (the attachment proxy): the headers a URL cannot carry
  /// (environment) are sent here. Returns the bytes and the answered content type.
  Future<({Uint8List bytes, String? contentType})> getBytes(
    String path, {
    Duration timeout = const Duration(seconds: 60),
  }) async {
    final request = http.Request('GET', _uri(path, null));
    request.headers.addAll(headersFor(path));
    request.headers['Accept'] = '*/*';
    final response = await _roundTrip(request, timeout);
    if (response.statusCode >= 200 && response.statusCode < 300) {
      return (
        bytes: response.bodyBytes,
        contentType: response.headers['content-type'],
      );
    }
    await _decode(response);
    throw ApiException(response.statusCode);
  }

  Future<http.Response> _roundTrip(
    http.BaseRequest request,
    Duration timeout,
  ) async {
    try {
      final streamed = await _client.send(request).timeout(timeout);
      return await http.Response.fromStream(streamed);
    } on TimeoutException {
      throw const ApiException(0, code: 'TIMEOUT');
    } on Object catch (error) {
      if (error is ApiException) rethrow;
      throw ApiException(0, code: 'NETWORK', message: error.toString());
    }
  }

  Future<dynamic> _send(
    String method,
    String path, {
    Map<String, String?>? query,
    Object? body,
    Duration timeout = const Duration(seconds: 30),
    bool retry = true,
  }) async {
    final mutating = method != 'GET';
    final encoded = body == null ? null : jsonEncode(body);
    // One key for every attempt of this call: a lost answer never duplicates the effect.
    final key = mutating ? newUuidV4() : null;
    var attempt = 0;
    while (true) {
      try {
        return await _once(
          method,
          path,
          query: query,
          encoded: encoded,
          key: key,
          timeout: timeout,
        );
      } on ApiException catch (error) {
        final canRetry =
            retry && attempt < retryDelays.length && _retryable(error);
        if (!canRetry) rethrow;
        await _sleep(retryDelays[attempt]);
        attempt++;
      }
    }
  }

  static bool _retryable(ApiException error) =>
      error.status == 0 ||
      error.status >= 500 ||
      error.status == 408 ||
      error.status == 429;

  Future<dynamic> _once(
    String method,
    String path, {
    Map<String, String?>? query,
    String? encoded,
    String? key,
    required Duration timeout,
  }) async {
    final request = http.Request(method, _uri(path, query));
    request.headers.addAll(
      headersFor(
        path,
        mutating: method != 'GET',
        hasBody: encoded != null,
        idempotencyKey: key,
      ),
    );
    if (encoded != null) request.body = encoded;
    http.Response response;
    try {
      final streamed = await _client.send(request).timeout(timeout);
      response = await http.Response.fromStream(streamed);
    } on TimeoutException {
      throw const ApiException(0, code: 'TIMEOUT');
    } on Object catch (error) {
      if (error is ApiException) rethrow;
      throw ApiException(0, code: 'NETWORK', message: error.toString());
    }
    return _decode(response);
  }

  Future<dynamic> _decode(http.Response response) async {
    final status = response.statusCode;
    dynamic body;
    if (response.body.isNotEmpty) {
      try {
        body = jsonDecode(utf8.decode(response.bodyBytes));
      } on FormatException {
        body = null;
      }
    }
    if (status >= 200 && status < 300) return body;
    final code = _errorCode(body);
    noteClientVersionAnswer(status, code);
    if (status == 401) {
      final drop = onUnauthorized;
      if (drop != null) {
        // The hint is gone before the page navigates away (bounded wait).
        try {
          await drop().timeout(const Duration(seconds: 1));
        } catch (_) {}
      }
      _leaveForSignIn();
    }
    throw ApiException(status, code: code, message: _errorMessage(body));
  }

  /// Value of the CSRF cookie now (null when there is no session cookie set).
  String? get csrfToken => _cookies(csrfCookieName);

  /// Called on every 401 (before leaving for the sign-in), e.g. to drop the offline hint.
  Future<void> Function()? onUnauthorized;

  /// Leaves for the App sign-in without ending any session (another user is signed in).
  void goToSignIn() => _leaveForSignIn();

  void _leaveForSignIn() {
    if (_leaving) return;
    _leaving = true;
    final path = returnPath;
    _navigate(
      path == null
          ? signInUrl
          : '/signin?returnUrl=${Uri.encodeComponent(path)}',
    );
  }

  /// Sign out: asks the App to end the session, then leaves for the App sign-in.
  Future<void> signOut() async {
    try {
      await post('auth/signout');
    } on ApiException {
      // The session may already be gone; leaving is what matters.
    }
    if (_leaving) return;
    _leaving = true;
    _navigate(signOutUrl);
  }

  static String? _errorCode(dynamic body) {
    if (body is! Map) return null;
    final direct = body['code'];
    if (direct is String && direct.isNotEmpty) return direct;
    final error = body['error'];
    if (error is Map && error['code'] is String) return error['code'] as String;
    final data = body['data'];
    if (data is Map && data['code'] is String) return data['code'] as String;
    return null;
  }

  static String? _errorMessage(dynamic body) {
    if (body is! Map) return null;
    final message = body['message'];
    return message is String && message.isNotEmpty ? message : null;
  }

  void close() => _client.close();
}
