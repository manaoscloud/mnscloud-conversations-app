import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../conversations/conversations_api.dart';
import '../conversations/models.dart';
import '../core/api_client.dart';
import '../core/browser.dart' as browser;
import '../core/ids.dart';
import '../pwa/pwa.dart';
import 'offline_api.dart';
import 'offline_database.dart';
import 'db_lock.dart';
import 'offline_database_name.dart';
import 'offline_models.dart';
import 'offline_storage.dart';
import 'owner_channel.dart';
import 'outbox_lock.dart';

/// Derives a concise, non-sensitive browser/device label (max 120 chars) from the user agent.
String deriveDeviceLabel([String? userAgent]) {
  final ua = (userAgent ?? browser.userAgent()).trim();
  if (ua.isEmpty) return 'Web';
  String browserName = 'Browser';
  if (ua.contains('Edg/')) {
    browserName = 'Edge';
  } else if (ua.contains('Firefox/')) {
    browserName = 'Firefox';
  } else if (ua.contains('Chrome/') && !ua.contains('Chromium/')) {
    browserName = 'Chrome';
  } else if (ua.contains('Safari/') && !ua.contains('Chrome/')) {
    browserName = 'Safari';
  }
  String osName = '';
  if (ua.contains('Android')) {
    osName = 'Android';
  } else if (ua.contains('iPhone') || ua.contains('iPad')) {
    osName = 'iOS';
  } else if (ua.contains('Windows')) {
    osName = 'Windows';
  } else if (ua.contains('Mac OS X') || ua.contains('Macintosh')) {
    osName = 'macOS';
  } else if (ua.contains('Linux')) {
    osName = 'Linux';
  }
  final label = osName.isEmpty ? browserName : '$browserName ($osName)';
  return label.length <= 120 ? label : label.substring(0, 120);
}

/// Manages the encrypted offline database, grant lifecycle, cached conversations/messages,
/// persisted drafts and single-writer outbox flushing for one `(userUuid, environmentUuid)` pair.
class OfflineController extends ChangeNotifier {
  static DateTime _defaultNow() => DateTime.now().toUtc();

  OfflineController({
    required this.userUuid,
    required this.environmentUuid,
    required this.offlineApi,
    required this.conversationsApi,
    OfflineStorageBackend? backend,
    DateTime Function()? now,
    bool Function()? isBrowserOnline,
    void Function() Function(void Function(bool online))? listenOnline,
    void Function() Function(void Function(bool visible))? listenVisibility,
    Future<void> Function()? persistStorage,
    String Function()? deviceLabel,
    Future<void Function()?> Function(String dbName)? acquireDbLock,
    bool Function()? environmentIsCurrent,
    bool Function()? networkBlocked,
    OwnerChannel? Function(String name)? openChannel,
    this.ownerReplyTimeout = const Duration(seconds: 2),
    this.ownerAckTimeout = const Duration(seconds: 3),
    this.lockRetryInterval = const Duration(seconds: 60),
    this.flushInterval = const Duration(seconds: 30),
    this.enablePeriodicFlush = true,
  }) : _backend = backend ?? defaultOfflineStorageBackend(),
       _now = now ?? _defaultNow,
       _isBrowserOnline = isBrowserOnline ?? browser.isOnline,
       _listenOnline = listenOnline ?? browser.listenOnline,
       _listenVisibility = listenVisibility ?? browser.listenVisibility,
       _persistStorage = persistStorage ?? pwaPersistStorage,
       _deviceLabel = deviceLabel ?? deriveDeviceLabel,
       _acquireDbLock = acquireDbLock ?? acquireExclusiveDbLock,
       _environmentIsCurrent = environmentIsCurrent ?? (() => true),
       _networkBlocked = networkBlocked ?? (() => false),
       _openChannel = openChannel ?? openOwnerChannel,
       dbName = offlineDatabaseName(userUuid, environmentUuid) {
    _browserOnline = _isBrowserOnline();
  }

  final String userUuid;
  final String environmentUuid;
  final OfflineApi offlineApi;
  final ConversationsApi conversationsApi;
  final OfflineStorageBackend _backend;
  final DateTime Function() _now;
  final bool Function() _isBrowserOnline;
  final void Function() Function(void Function(bool online)) _listenOnline;
  final void Function() Function(void Function(bool visible)) _listenVisibility;
  final Future<void> Function() _persistStorage;
  final String Function() _deviceLabel;
  final Future<void Function()?> Function(String dbName) _acquireDbLock;

  /// False once the API client moved to another environment than [environmentUuid]: nothing of
  /// this controller may be sent then.
  final bool Function() _environmentIsCurrent;

  /// True while the session is an unconfirmed offline boot: no call may reach the server and the
  /// controller reports offline (cache only) until [resumeAfterSessionConfirmed].
  final bool Function() _networkBlocked;
  final OwnerChannel? Function(String name) _openChannel;
  final Duration ownerReplyTimeout;
  final Duration ownerAckTimeout;
  final Duration lockRetryInterval;
  final Duration flushInterval;
  final bool enablePeriodicFlush;

  /// `mnscloud-conversations-<16-hex>` for this `(user, environment)`.
  final String dbName;

  /// Invoked when an outbox item succeeds (200 duplicate or 201) so the inbox can reload the
  /// conversation and reconcile the server message.
  Future<void> Function(String conversationUuid)? onMessageSent;

  /// Invoked when cache/drafts are wiped (revocation or admin disable) so the inbox refreshes.
  void Function()? onCacheWiped;

  /// Invoked after a lost connection came back and the outbox was flushed, so the inbox reloads
  /// the list and the open thread silently.
  Future<void> Function()? onReconnected;

  OfflineDatabase? _db;
  Future<void>? _startFuture;
  bool _ready = false;
  bool _disposed = false;
  bool _flushing = false;
  bool _browserOnline = true;
  bool _networkOffline = false;
  bool _offlineDisabledByAdmin = false;
  bool _grantRevokedNotice = false;
  bool _lockedForAuth = false;
  bool _halted = false;
  bool _onlineOnlyNotice = false;
  void Function()? _releaseDbLock;
  bool _lockDenied = false;
  bool _opening = false;
  bool _grantIssueSuspended = false;
  Timer? _lockRetryTimer;
  OwnerChannel? _ownerChannel;
  StreamSubscription<String>? _ownerSub;

  String? _deviceId;
  OfflineGrant? _grant;
  OfflinePolicy _policy = const OfflinePolicy();
  DateTime? _syncedAt;

  Timer? _flushTimer;
  void Function()? _stopOnline;
  void Function()? _stopVisibility;

  bool get ready => _ready;
  OfflineDatabase? get database => _db;
  String? get deviceId => _deviceId;
  OfflineGrant? get grant => _grant;
  OfflinePolicy get policy => _policy;
  DateTime? get syncedAt => _syncedAt;

  /// A page that is not ready (no lock, unreadable key, storage failed) has no probe and no
  /// listeners, so it never reports offline: it behaves like the online-only app.
  bool get isOffline =>
      _ready && (_networkBlocked() || !_browserOnline || _networkOffline);
  bool get offlineDisabledByAdmin => _offlineDisabledByAdmin;
  bool get grantRevokedNotice => _grantRevokedNotice;
  bool get isLockedForAuth => _lockedForAuth;

  /// Another tab/window owns the offline database, or its key could not be read: this page runs
  /// online-only (no cache, drafts persistence or outbox) and shows a notice.
  bool get onlineOnlyNotice => _onlineOnlyNotice;

  bool get _inactive =>
      _disposed || _halted || _networkBlocked() || !_environmentIsCurrent();

  /// True when the local grant exists and its `expiresAt` has passed.
  bool get isGrantExpired =>
      _grant != null && _grant!.isExpiredAt(_now().toUtc());

  /// Cached content is shown and new queued items are accepted only while an active, unexpired
  /// grant exists and the tenant has not disabled offline mode.
  bool get canUseOfflineCache =>
      _ready && !_offlineDisabledByAdmin && _grant != null && !isGrantExpired;

  bool get canQueueOffline => canUseOfflineCache;

  /// Flags cached data older than 1 hour (or from a prior day) in the offline banner.
  bool get isSyncedDataOld {
    final at = _syncedAt;
    if (at == null) return false;
    final now = _now().toUtc();
    return now.difference(at.toUtc()) >= const Duration(hours: 1);
  }

  int get unsentOutboxCount => _db?.unsentOutboxCount() ?? 0;

  List<OutboxItem> get allOutbox => _db?.readOutbox() ?? const [];

  List<OutboxItem> outboxFor(String conversationUuid) =>
      _db?.readOutbox(conversationUuid: conversationUuid) ?? const [];

  /// Exponential backoff per item, capped at 5 minutes (5s, 10s, 20s, 40s, 80s, 160s, 300s).
  static Duration backoffForAttempt(int attempt) {
    if (attempt <= 0) return const Duration(seconds: 5);
    final shift = attempt - 1 > 6 ? 6 : attempt - 1;
    final seconds = 5 * (1 << shift);
    return seconds >= 300
        ? const Duration(minutes: 5)
        : Duration(seconds: seconds);
  }

  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  /// Opens the encrypted database, recovers interrupted sends, attaches connectivity/visibility
  /// listeners, issues/renews the offline grant and flushes any pending outbox items.
  Future<void> start() => _startFuture ??= _init();

  Future<void> _init({Future<void Function()?>? lockFuture}) async {
    _lockRetryTimer?.cancel();
    _lockRetryTimer = null;
    _stopVisibility?.call();
    _stopVisibility = null;
    OfflineDatabase? opened;
    try {
      // Exclusive ownership BEFORE the key is read/created or the database opened: it also
      // settles the first-run key race between tabs.
      final release = await (lockFuture ?? _acquireDbLock(dbName));
      if (release == null) {
        _lockDenied = true;
        _onlineOnlyNotice = true;
        _startLockRetry();
        notifyListeners();
        return;
      }
      _lockDenied = false;
      _onlineOnlyNotice = false;
      _releaseDbLock = release;
      if (_disposed) {
        _releaseLock();
        return;
      }
      _opening = true;
      try {
        opened = await OfflineDatabase.open(
          userUuid: userUuid,
          environmentUuid: environmentUuid,
          backend: _backend,
        );
      } finally {
        _opening = false;
      }
      final db = opened;
      if (_disposed) {
        // Disposed while opening: close first, only then release the lock.
        db.close();
        _releaseLock();
        return;
      }
      _db = db;
      _deviceId = await _backend.getOrCreateDeviceId();
      await db.recoverSendingItems();
      final meta = db.readMeta();
      _grant = meta.grant;
      if (meta.policy != null) _policy = meta.policy!;
      _syncedAt = meta.syncedAt;
      _ready = true;
      _listenOwnerChannel();
      notifyListeners();

      // Best-effort storage persistence request (PWA standard section 4).
      unawaited(_persistStorage());

      _stopOnline = _listenOnline(_handleOnlineChanged);
      _stopVisibility = _listenVisibility((visible) {
        if (visible) unawaited(handleVisibilityVisible());
      });
      if (enablePeriodicFlush) {
        _flushTimer = Timer.periodic(flushInterval, (_) {
          if (_inactive || _lockedForAuth) return;
          if (!isOffline || (_networkOffline && _browserOnline)) {
            unawaited(_periodicTick());
          }
        });
      }

      if (!isOffline) {
        // Forced once at start so revocations and policy changes are seen right away.
        await syncGrant(force: true);
        await flushOutbox();
      }
    } catch (error) {
      // Key unreadable, storage blocked or any failure after taking the lock: never regenerate
      // the key or delete data; the page runs online-only with the generic notice and the lock
      // is released.
      _opening = false;
      opened?.close();
      _db = null;
      _flushTimer?.cancel();
      _flushTimer = null;
      _stopOnline?.call();
      _stopOnline = null;
      _stopVisibility?.call();
      _stopVisibility = null;
      _ready = false;
      _onlineOnlyNotice = true;
      _releaseLock();
      notifyListeners();
    }
  }

  // ---- Lock retry (a page that lost the race becomes the owner when the other tab closes) ---

  void _startLockRetry() {
    _stopVisibility = _listenVisibility((visible) {
      if (visible) unawaited(_retryLock());
    });
    if (enablePeriodicFlush) {
      _lockRetryTimer = Timer.periodic(
        lockRetryInterval,
        (_) => unawaited(_retryLock()),
      );
    }
  }

  Future<void> _retryLock() async {
    if (_disposed || _halted || _ready || !_lockDenied || _opening) return;
    final release = await _acquireDbLock(dbName);
    if (release == null) return;
    // Granted: initialise as the owner with the lock just taken.
    if (_disposed || _halted || _ready) {
      release();
      return;
    }
    _startFuture = _init(lockFuture: Future.value(release));
    await _startFuture;
  }

  // ---- Cross-tab sign-out protocol ----------------------------------------------------------

  String get _channelName => 'mnscloud-conversations-$dbName';

  void _listenOwnerChannel() {
    if (_ownerChannel != null) return;
    final channel = _openChannel(_channelName);
    if (channel == null) return;
    _ownerChannel = channel;
    _ownerSub = channel.messages.listen((raw) => unawaited(_onOwnerMessage(raw)));
  }

  Future<void> _onOwnerMessage(String raw) async {
    if (!_ready) return;
    final Map<String, dynamic> message;
    try {
      message = Map<String, dynamic>.from(jsonDecode(raw) as Map);
    } catch (_) {
      return;
    }
    final id = message['id'];
    switch (message['type']) {
      case 'unsent-count-request':
        _ownerChannel?.post(
          jsonEncode({
            'type': 'unsent-count',
            'id': id,
            'count': unsentOutboxCount,
          }),
        );
      case 'wipe-request':
        final channel = _ownerChannel;
        await prepareForSignOut();
        channel?.post(jsonEncode({'type': 'wipe-ack', 'id': id}));
    }
  }

  /// Asks the owner tab through the shared channel; `null` when nobody answers in [timeout].
  Future<Map<String, dynamic>?> _askOwner(
    String type,
    String replyType,
    Duration timeout,
  ) async {
    final channel = _openChannel(_channelName);
    if (channel == null) return null;
    final id = newUuidV4();
    final completer = Completer<Map<String, dynamic>?>();
    final sub = channel.messages.listen((raw) {
      try {
        final m = Map<String, dynamic>.from(jsonDecode(raw) as Map);
        if (m['type'] == replyType && m['id'] == id && !completer.isCompleted) {
          completer.complete(m);
        }
      } catch (_) {}
    });
    try {
      channel.post(jsonEncode({'type': type, 'id': id}));
      return await completer.future.timeout(timeout, onTimeout: () => null);
    } finally {
      await sub.cancel();
      channel.close();
    }
  }

  /// Unsent outbox items for the sign-out confirmation. A page that does not own the database
  /// asks the owner (answer within [ownerReplyTimeout], otherwise 0).
  Future<int> unsentCountForSignOut() async {
    if (_ready) return unsentOutboxCount;
    if (!_lockDenied) return 0;
    final reply = await _askOwner(
      'unsent-count-request',
      'unsent-count',
      ownerReplyTimeout,
    );
    final count = reply?['count'];
    return count is int ? count : 0;
  }

  void _releaseLock() {
    final release = _releaseDbLock;
    _releaseDbLock = null;
    release?.call();
  }

  /// Stops timers and listeners and refuses any further send (environment switch). The database
  /// stays closed by [dispose].
  void halt() {
    _halted = true;
    _lockRetryTimer?.cancel();
    _flushTimer?.cancel();
    _flushTimer = null;
    _stopOnline?.call();
    _stopOnline = null;
    _stopVisibility?.call();
    _stopVisibility = null;
  }

  Future<void> _periodicTick() async {
    if (_networkOffline) {
      await _probeNetwork();
      return;
    }
    await syncGrant();
    await flushOutbox();
  }

  /// Only the network-failure flag is set (the browser says it is online): a light forced grant
  /// call proves the API is back; success clears the flag, flushes and reloads.
  Future<void> _probeNetwork() async {
    if (_inactive || !_ready || _lockedForAuth || !_browserOnline) return;
    if (!_networkOffline) return;
    await syncGrant(force: true);
    if (_networkOffline || _inactive) return;
    await _db?.resetFailedBackoff();
    notifyListeners();
    await _afterReconnect();
  }

  Future<void> _afterReconnect() async {
    await flushOutbox();
    if (_inactive) return;
    final hook = onReconnected;
    if (hook != null) await hook();
  }

  void _handleOnlineChanged(bool online) {
    _browserOnline = online;
    if (!online) {
      notifyListeners();
      return;
    }
    _networkOffline = false;
    notifyListeners();
    unawaited(_onRegainedConnection());
  }

  /// The server confirmed the same user after an offline boot: validate the grant, flush the
  /// outbox and let the inbox reload.
  Future<void> resumeAfterSessionConfirmed() async {
    if (_inactive || !_ready) return;
    _networkOffline = false;
    _browserOnline = _isBrowserOnline();
    notifyListeners();
    await _db?.resetFailedBackoff();
    await syncGrant(force: true);
    await _afterReconnect();
  }

  Future<void> _onRegainedConnection() async {
    if (_inactive || !_ready) return;
    await _db?.resetFailedBackoff();
    await syncGrant();
    await _afterReconnect();
  }

  /// Called when the browser tab becomes visible again.
  Future<void> handleVisibilityVisible() async {
    if (_inactive || !_ready || _lockedForAuth) return;
    if (_networkOffline && _browserOnline) {
      await _probeNetwork();
      return;
    }
    if (isOffline) return;
    await syncGrant();
    await flushOutbox();
  }

  /// Records that a network call failed with status 0 (offline/timeout).
  void markNetworkOffline() {
    if (_networkOffline || !_ready) return;
    _networkOffline = true;
    notifyListeners();
  }

  /// Records that an API call succeeded: restores online state and flushes queued items.
  void markNetworkOnline() {
    final wasOffline = _networkOffline || !_browserOnline;
    _browserOnline = true;
    _networkOffline = false;
    if (wasOffline) {
      notifyListeners();
      unawaited(_onRegainedConnection());
    }
  }

  void dismissGrantRevokedNotice() {
    if (!_grantRevokedNotice) return;
    _grantRevokedNotice = false;
    notifyListeners();
  }

  // ---- Grant lifecycle ----------------------------------------------------------------------

  /// Issues a new grant or renews the existing one when less than half its validity remains.
  Future<void> syncGrant({bool force = false, bool manual = false}) async {
    final db = _db;
    final id = _deviceId;
    if (_inactive || !_ready || db == null || id == null || _lockedForAuth) {
      return;
    }
    if (!_browserOnline && !force) return;
    if (manual) _grantIssueSuspended = false;
    // After an "offline disabled" answer nothing is issued until the next start or a manual
    // action (the tab works online without cache).
    if (_grantIssueSuspended) return;

    final current = _grant;
    final needsIssue =
        force ||
        current == null ||
        current.shouldRenewAt(_now(), policyGrantHours: _policy.grantHours);
    if (!needsIssue) return;

    try {
      final result = await offlineApi.issueGrant(
        deviceId: id,
        deviceLabel: _deviceLabel(),
      );
      if (_disposed || db.isClosed) return;
      _networkOffline = false;
      _offlineDisabledByAdmin = false;

      final prev = result.previous;
      final localUuid = _grant?.uuid;
      // Only this device's own grant counts: a null local grant (already revoked and cleared by
      // handleLocalGrantRevoked) or another grant uuid never wipes again.
      final revoked =
          prev != null &&
          prev.isRevoked &&
          localUuid != null &&
          prev.uuid == localUuid;
      if (revoked) {
        await db.applyGrantRevocation(code: offlineGrantRevokedCode);
        _syncedAt = null;
        _grantRevokedNotice = true;
        onCacheWiped?.call();
      }

      _grant = result.grant;
      _policy = result.policy;
      await db.saveGrantAndPolicy(result.grant, result.policy);
      notifyListeners();
    } on ApiException catch (error) {
      if (_disposed) return;
      if (error.isNetwork) {
        markNetworkOffline();
        return;
      }
      // The API answered: the network is back whatever the answer was.
      _networkOffline = false;
      if (error.code == offlineDisabledCode) {
        _grantIssueSuspended = true;
        await _handleOfflineDisabled();
      } else if (error.isUnauthorized) {
        _lockedForAuth = true;
        notifyListeners();
      } else {
        notifyListeners();
      }
    }
  }

  /// Called when the user revokes this device's own grant from Settings › Dispositivos offline.
  Future<void> handleLocalGrantRevoked() async {
    final db = _db;
    if (db == null || db.isClosed) return;
    await db.applyGrantRevocation(code: offlineGrantRevokedCode);
    await db.clearGrant();
    _grant = null;
    _syncedAt = null;
    _grantRevokedNotice = true;
    onCacheWiped?.call();
    notifyListeners();
  }

  Future<void> _handleOfflineDisabled() async {
    final db = _db;
    _offlineDisabledByAdmin = true;
    _grant = null;
    _syncedAt = null;
    _policy = _policy.copyWith(enabled: false);
    if (db != null && !db.isClosed) {
      await db.wipeContents();
    }
    onCacheWiped?.call();
    notifyListeners();
  }

  // ---- Cache (conversations and messages) ---------------------------------------------------

  /// Caches a fresh first page. With [replace] (an unfiltered full refresh) the cached set
  /// becomes exactly this page: conversations absent from it are removed with their messages and
  /// drafts.
  Future<void> cacheConversations(
    List<ConversationItem> items, {
    bool replace = false,
    String? protectUuid,
  }) async {
    final db = _db;
    if (!_ready || db == null || db.isClosed || _offlineDisabledByAdmin) return;
    final syncedAt = _now().toUtc();
    await db.upsertConversations(
      [for (final item in items) item.toJson()],
      syncedAt: syncedAt,
      maxConversations: _policy.maxConversations,
    );
    if (replace) {
      await db.retainConversations({
        for (final item in items) item.uuid,
      }, protectUuid: protectUuid);
    }
    _syncedAt = syncedAt;
    notifyListeners();
  }

  /// Cached conversations filtered locally for offline display. Returns empty when the grant is
  /// expired or offline mode was disabled.
  List<ConversationItem> readCachedConversations({
    required InboxTab tab,
    required String meUuid,
    String? search,
    String? accountUuid,
  }) {
    final db = _db;
    if (!canUseOfflineCache || db == null || db.isClosed) return const [];
    final all = db.readConversations();
    final query = (search ?? '').trim().toLowerCase();
    return [
      for (final c in all)
        if (_matchesFilter(
          c,
          tab: tab,
          meUuid: meUuid,
          searchLower: query,
          accountUuid: accountUuid,
        ))
          c,
    ];
  }

  static bool _matchesFilter(
    ConversationItem c, {
    required InboxTab tab,
    required String meUuid,
    required String searchLower,
    required String? accountUuid,
  }) {
    if (tab == InboxTab.mine && c.assignedUserUuid != meUuid) return false;
    if (tab == InboxTab.queue &&
        (c.assignedUserUuid != null || c.state != ConversationState.open)) {
      return false;
    }
    if (accountUuid != null &&
        accountUuid.isNotEmpty &&
        c.accountUuid != accountUuid) {
      return false;
    }
    if (searchLower.isNotEmpty) {
      final hay = [
        c.contactName,
        c.contactPhone,
        c.contactEmail,
        c.contactExternalId,
        c.lastMessage,
        c.subject,
      ].whereType<String>().join(' ').toLowerCase();
      if (!hay.contains(searchLower)) return false;
    }
    return true;
  }

  Future<void> cacheMessages(
    String conversationUuid,
    List<MessageItem> items,
  ) async {
    final db = _db;
    if (!_ready || db == null || db.isClosed || _offlineDisabledByAdmin) return;
    await db.upsertMessages(
      conversationUuid,
      [for (final item in items) item.toJson()],
      maxMessages: _policy.maxMessagesPerConversation,
    );
  }

  /// The server answered 403/404 for [conversationUuid]: drop its cached row, messages and draft.
  Future<void> discardConversation(String conversationUuid) async {
    final db = _db;
    if (!_ready || db == null || db.isClosed) return;
    await db.removeConversation(conversationUuid);
  }

  List<MessageItem> readCachedMessages(String conversationUuid) {
    final db = _db;
    if (!canUseOfflineCache || db == null || db.isClosed) return const [];
    return db.readMessages(conversationUuid);
  }

  // ---- Drafts -------------------------------------------------------------------------------

  String? readDraft(String conversationUuid) {
    final db = _db;
    if (!_ready || db == null || db.isClosed || _offlineDisabledByAdmin) {
      return null;
    }
    return db.readDraft(conversationUuid);
  }

  Future<void> saveDraft(String conversationUuid, String body) async {
    final db = _db;
    if (!_ready || db == null || db.isClosed || _offlineDisabledByAdmin) return;
    await db.saveDraft(conversationUuid, body, now: _now());
  }

  Future<void> deleteDraft(String conversationUuid) async {
    final db = _db;
    if (!_ready || db == null || db.isClosed) return;
    await db.deleteDraft(conversationUuid);
  }

  // ---- Outbox -------------------------------------------------------------------------------

  /// Enqueues a reply (`text`) or internal note (`note`) and removes the conversation draft in
  /// one transaction. Throws [OutboxFullException] when the outbox reached `policy.outboxMax`, or
  /// [StateError] when no valid grant exists.
  Future<OutboxItem> enqueue({
    required String conversationUuid,
    required bool note,
    required String body,
    String? clientMessageId,
  }) async {
    final db = _db;
    final activeGrant = _grant;
    if (!canQueueOffline || db == null || db.isClosed || activeGrant == null) {
      throw StateError('Offline queueing is not permitted without a valid grant');
    }
    final item = OutboxItem(
      clientMessageId: clientMessageId ?? newUuidV4(),
      conversationUuid: conversationUuid,
      kind: note ? 'note' : 'text',
      body: body,
      queuedAt: _now().toUtc(),
      grantUuid: activeGrant.uuid,
      state: OutboxState.queued,
    );
    await db.enqueueOutboxAndClearDraft(item, outboxMax: _policy.outboxMax);
    notifyListeners();
    if (!isOffline && !_lockedForAuth) {
      unawaited(flushOutbox());
    }
    return item;
  }

  /// Flushes due outbox items under the cross-tab Web Lock `mnscloud-conversations-outbox-<db>`.
  Future<void> flushOutbox() async {
    if (_disposed ||
        !_ready ||
        _db == null ||
        _db!.isClosed ||
        _lockedForAuth ||
        _offlineDisabledByAdmin ||
        !_browserOnline ||
        _flushing) {
      return;
    }
    _flushing = true;
    try {
      await withOutboxLock(dbName, _flushLocked);
    } finally {
      _flushing = false;
    }
  }

  Future<void> _flushLocked() async {
    final db = _db;
    if (_disposed ||
        db == null ||
        db.isClosed ||
        _lockedForAuth ||
        _offlineDisabledByAdmin) {
      return;
    }
    final due = db.readDueOutbox(_now());
    for (final snapshot in due) {
      if (_inactive || db.isClosed || _lockedForAuth || _offlineDisabledByAdmin) {
        return;
      }
      // Re-read: a revocation or wipe earlier in this loop may have rejected or removed it, and
      // a rejected item is never sent again.
      final item = db.readOutboxItem(snapshot.clientMessageId);
      if (item == null ||
          (item.state != OutboxState.queued &&
              item.state != OutboxState.failed)) {
        continue;
      }
      await db.updateOutboxState(
        item.clientMessageId,
        state: OutboxState.sending,
      );
      notifyListeners();
      // The environment may have switched (or the controller stopped) while the state write
      // was pending: re-check right before sending, otherwise put the item back.
      if (_inactive || db.isClosed || _lockedForAuth || _offlineDisabledByAdmin) {
        if (!db.isClosed) {
          await db.updateOutboxState(
            item.clientMessageId,
            state: OutboxState.queued,
          );
        }
        return;
      }

      try {
        await conversationsApi.sendMessage(
          item.conversationUuid,
          note: item.isNote,
          body: item.body,
          clientMessageId: item.clientMessageId,
          offlineGrantId: item.grantUuid,
          clientQueuedAt: item.queuedAt,
          retry: false,
        );
        if (_disposed || db.isClosed) return;
        _networkOffline = false;
        await db.updateOutboxState(
          item.clientMessageId,
          state: OutboxState.sent,
          clearNextAttempt: true,
          clearLastError: true,
        );
        notifyListeners();
        final hook = onMessageSent;
        if (hook != null) {
          await hook(item.conversationUuid);
        }
      } on ApiException catch (error) {
        if (_disposed || db.isClosed) return;
        if (error.isUnauthorized) {
          // 401 only locks flushing; keep items encrypted until the same user signs in again.
          await db.updateOutboxState(
            item.clientMessageId,
            state: OutboxState.queued,
          );
          _lockedForAuth = true;
          notifyListeners();
          return;
        }
        if (error.code == offlineDisabledCode) {
          await _handleOfflineDisabled();
          return;
        }
        if (error.code == offlineGrantRevokedCode) {
          await db.updateOutboxState(
            item.clientMessageId,
            state: OutboxState.rejected,
            clearNextAttempt: true,
            lastCode: offlineGrantRevokedCode,
            lastMessage: error.message,
          );
          await db.applyGrantRevocation(
            code: offlineGrantRevokedCode,
            onlyGrantUuid: item.grantUuid,
          );
          if (_grant?.uuid == item.grantUuid) {
            await db.clearGrant();
            _grant = null;
          }
          _syncedAt = null;
          _grantRevokedNotice = true;
          onCacheWiped?.call();
          notifyListeners();
          continue;
        }
        if (!_isRetryable(error)) {
          await db.updateOutboxState(
            item.clientMessageId,
            state: OutboxState.rejected,
            clearNextAttempt: true,
            lastCode: error.code ?? 'HTTP_${error.status}',
            lastMessage: error.message,
          );
          notifyListeners();
          continue;
        }
        // Retryable (0, 5xx, 408, 429): exponential backoff up to 5 minutes.
        final attempts = item.attempts + 1;
        final delay = backoffForAttempt(attempts);
        await db.updateOutboxState(
          item.clientMessageId,
          state: OutboxState.failed,
          attempts: attempts,
          nextAttemptAt: _now().toUtc().add(delay),
          lastCode: error.code ?? 'HTTP_${error.status}',
          lastMessage: error.message,
        );
        if (error.isNetwork) {
          _networkOffline = true;
          notifyListeners();
          return;
        }
        notifyListeners();
      }
    }
  }

  /// Only a lost connection (status 0), a server error (5xx), 408 and 429 are retried; any other
  /// answer (400/403/404/409/422, ...) is a definitive rejection kept for the user.
  static bool _isRetryable(ApiException error) {
    final status = error.status;
    return error.isNetwork ||
        status == 0 ||
        status >= 500 ||
        status == 408 ||
        status == 429;
  }

  /// Removes `sent` outbox items after the thread reloaded from the server (deduped by
  /// `clientMessageId`, or any `sent` item once the conversation messages refreshed).
  Future<void> reconcileThreadMessages(
    String conversationUuid,
    List<MessageItem> serverMessages,
  ) async {
    final db = _db;
    if (!_ready || db == null || db.isClosed) return;
    final seenIds = <String>{
      for (final m in serverMessages)
        if (m.clientMessageId != null && m.clientMessageId!.isNotEmpty)
          m.clientMessageId!,
    };
    if (seenIds.isNotEmpty) {
      await db.pruneSentOutboxForConversation(
        conversationUuid,
        seenClientMessageIds: seenIds,
      );
    }
    // Any remaining `sent` items for this conversation are cleared once the fresh thread arrived.
    await db.pruneSentOutboxForConversation(conversationUuid);
    notifyListeners();
  }

  Future<void> retryOutboxItem(String clientMessageId) async {
    final db = _db;
    if (!_ready || db == null || db.isClosed) return;
    await db.updateOutboxState(
      clientMessageId,
      state: OutboxState.queued,
      clearNextAttempt: true,
    );
    notifyListeners();
    await flushOutbox();
  }

  Future<void> dismissOutboxItem(String clientMessageId) async {
    final db = _db;
    if (!_ready || db == null || db.isClosed) return;
    await db.deleteOutboxItem(clientMessageId);
    notifyListeners();
  }

  /// Converts a rejected reply (such as `CONVERSATION_WINDOW_CLOSED`) into a brand new internal
  /// note outbox item with a new `clientMessageId` and removes the rejected reply.
  Future<OutboxItem?> sendRejectedAsNote(String rejectedClientMessageId) async {
    final db = _db;
    if (!_ready || db == null || db.isClosed || _offlineDisabledByAdmin) {
      return null;
    }
    final items = db.readOutbox();
    OutboxItem? rejected;
    for (final item in items) {
      if (item.clientMessageId == rejectedClientMessageId) {
        rejected = item;
        break;
      }
    }
    if (rejected == null) return null;
    final active = _grant;
    // Derived id: retrying the same rejected item is idempotent on the server.
    final noteId = noteIdFor(rejected.clientMessageId);
    if (!canQueueOffline || active == null) {
      // No valid grant to queue under (revoked, expired or disabled): when the connection is up
      // the note goes straight to the API (failures propagate to the caller); otherwise nothing
      // is sent and the item stays.
      if (isOffline || _inactive || _lockedForAuth) return null;
      await conversationsApi.sendMessage(
        rejected.conversationUuid,
        note: true,
        body: rejected.body,
        clientMessageId: noteId,
      );
      await db.deleteOutboxItem(rejectedClientMessageId);
      notifyListeners();
      final hook = onMessageSent;
      if (hook != null) await hook(rejected.conversationUuid);
      return null;
    }
    final note = OutboxItem(
      clientMessageId: noteId,
      conversationUuid: rejected.conversationUuid,
      kind: 'note',
      body: rejected.body,
      queuedAt: _now().toUtc(),
      grantUuid: active.uuid,
      state: OutboxState.queued,
    );
    await db.convertRejectedToNote(
      rejectedClientMessageId: rejectedClientMessageId,
      noteItem: note,
      outboxMax: _policy.outboxMax,
    );
    notifyListeners();
    if (!isOffline && !_lockedForAuth) {
      unawaited(flushOutbox());
    }
    return note;
  }

  /// `n-` + the rejected item's id, at most 64 characters (same charset as the source id).
  static String noteIdFor(String rejectedClientMessageId) {
    final id = 'n-$rejectedClientMessageId';
    return id.length <= 64 ? id : id.substring(0, 64);
  }

  // ---- Sign-out -----------------------------------------------------------------------------

  /// Best-effort revokes the active grant, then wipes the database and deletes its wrapped key.
  Future<void> prepareForSignOut() async {
    if (!_ready && _lockDenied) {
      // Another tab owns the database: it revokes and wipes, this tab waits for its ack.
      await _askOwner('wipe-request', 'wipe-ack', ownerAckTimeout);
      return;
    }
    final grantUuid = _grant?.uuid;
    if (grantUuid != null && grantUuid.isNotEmpty) {
      try {
        await offlineApi.revokeGrant(grantUuid);
      } catch (_) {
        // Ignore network/API failure on sign-out revoke (best effort).
      }
    }
    final db = _db;
    _db = null;
    _grant = null;
    _syncedAt = null;
    _ready = false;
    if (db != null) {
      await db.wipeAndClose(deleteKey: true);
    } else if (_releaseDbLock != null) {
      // Only the tab that owns the database may delete it.
      await _backend.delete(dbName);
      await _backend.deleteKey(dbName);
    }
    _releaseLock();
    try {
      await _backend.deleteSessionHint();
    } catch (_) {}
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _flushTimer?.cancel();
    _lockRetryTimer?.cancel();
    _stopOnline?.call();
    _stopVisibility?.call();
    unawaited(_ownerSub?.cancel());
    _ownerChannel?.close();
    _ownerChannel = null;
    _db?.close();
    // While the database is still opening, the open path closes it and then releases the lock.
    if (!_opening) _releaseLock();
    super.dispose();
  }
}
