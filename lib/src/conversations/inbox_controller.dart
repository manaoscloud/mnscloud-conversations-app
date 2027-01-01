import 'dart:async';

import 'package:flutter/foundation.dart';

import '../auth/session.dart';
import '../core/api_client.dart';
import '../core/ids.dart';
import '../offline/offline_controller.dart';
import '../offline/offline_models.dart';
import 'conversations_api.dart';
import 'events_watcher.dart';
import 'models.dart';

/// API code of a free-form reply after the channel window (WhatsApp 24 h) closed.
const windowClosedCode = 'CONVERSATION_WINDOW_CLOSED';

/// API code of a reused `clientMessageId` that belongs to another author.
const clientMessageConflictCode = 'CONVERSATION_CLIENT_MESSAGE_ID_CONFLICT';

/// API code when the tenant has no usable file storage (uploads and media are impossible).
const storageUnavailableCode = 'CONVERSATION_STORAGE_UNAVAILABLE';

/// File protection codes (antivirus policy): the upload is refused and nothing is stored, or the
/// attachment proxy blocks a file while/after asynchronous antivirus scanning.
const fileInfectedCode = 'FILE_SCAN_INFECTED';
const fileScanUnavailableCode = 'FILE_SCAN_UNAVAILABLE';
const fileScanPendingCode = 'FILE_SCAN_PENDING';
const fileScanTooLargeCode = 'FILE_SCAN_TOO_LARGE';
const fileScanRejectedCode = 'FILE_SCAN_REJECTED';
const scanUnavailableCode = 'DOCUMENT_SCAN_UNAVAILABLE';

enum ReplyKind { reply, note }

/// What the UI should tell the user (it owns the wording: pt-BR, en, es).
enum InboxNotice {
  loadListFailed,
  loadThreadFailed,
  sendFailed,
  windowClosed,
  conflict,
  actionFailed,
  taken,
  closed,
  reopened,
  snoozed,
  priorityChanged,
  transferred,
  accepted,
  offerNotYours,
  storageUnavailable,
  uploadFailed,
  mediaTooLarge,
  micDenied,
  voiceUnsupported,
  fileInfected,
  fileScanTooLarge,
  fileScanRejected,
  scanUnavailable,
  outboxFull,
}

class InboxEvent {
  const InboxEvent(this.notice, [this.detail]);

  final InboxNotice notice;
  final String? detail;
}

/// State and actions of the inbox: tabs, search, account filter, the open thread, the composer
/// side (pending message, reply/note) and the conversation actions.
class InboxController extends ChangeNotifier {
  InboxController({
    required this.api,
    required this.me,
    this.company,
    this.offline,
    this.networkBlocked,
    EventsFetcher? eventsFetcher,
    this.realtime = true,
    Future<void> Function(Duration)? eventsPause,
    Duration hiddenPause = const Duration(minutes: 5),
  }) {
    if (realtime) {
      _watcher = ConversationEventsWatcher(
        fetch: eventsFetcher ?? api.events,
        onChange: handleChanges,
        onResync: () => unawaited(resync()),
        pause: eventsPause,
        hiddenPause: hiddenPause,
      );
    }
    final offlineCtrl = offline;
    if (offlineCtrl != null) {
      offlineCtrl.addListener(_onOfflineChanged);
      offlineCtrl.onMessageSent = _onOutboxMessageSent;
      offlineCtrl.onCacheWiped = _onOfflineCacheWiped;
      offlineCtrl.onReconnected = _onOfflineReconnected;
    }
  }

  final ConversationsApi api;
  final SessionUser me;

  /// Environment name, for the `{{empresa.nome}}` quick reply variable.
  final String? company;
  final OfflineController? offline;
  final bool realtime;

  ConversationEventsWatcher? _watcher;
  final StreamController<InboxEvent> _events =
      StreamController<InboxEvent>.broadcast();
  bool _disposed = false;

  Stream<InboxEvent> get events => _events.stream;

  final StreamController<void> _focusRequests =
      StreamController<void>.broadcast();
  final StreamController<String> _assignments =
      StreamController<String>.broadcast();

  /// The App asked to focus the composer of the open conversation (or the search field).
  Stream<void> get focusRequests => _focusRequests.stream;

  /// A conversation was newly assigned to the current user (seen through the change feed).
  Stream<String> get assignments => _assignments.stream;

  /// Assignee of every conversation seen (uuid to user uuid) and the ones already announced.
  final Map<String, String?> _assignee = <String, String?>{};
  final Set<String> _announced = <String>{};

  // List side.
  InboxTab _tab = InboxTab.mine;
  String _search = '';
  String? _accountUuid;
  List<ConversationAccount> _accounts = const [];
  List<ConversationItem> _conversations = const [];
  bool _loadingList = false;
  bool _listFailed = false;
  UnreadSummary _unread = const UnreadSummary();
  List<QuickReply> _quickReplies = const [];
  int _listRequest = 0;

  // Thread side.
  ConversationItem? _selected;
  List<MessageItem> _messages = const [];
  String? _nextBefore;
  bool _loadingThread = false;
  bool _loadingOlder = false;
  bool _sending = false;
  bool _ticketMutating = false;
  String? _ticketActionError;
  ReplyKind _replyKind = ReplyKind.reply;
  int _threadRequest = 0;
  _PendingMessage? _pending;

  InboxTab get tab => _tab;
  String get search => _search;
  String? get accountUuid => _accountUuid;
  List<ConversationAccount> get accounts => _accounts;
  List<ConversationItem> get conversations => _conversations;
  bool get loadingList => _loadingList;
  bool get listFailed => _listFailed;
  UnreadSummary get unread => _unread;

  /// The unread summary was fetched at least once (before that [unread] is all zeros).
  bool unreadLoaded = false;
  List<QuickReply> get quickReplies => _quickReplies;
  ConversationItem? get selected => _selected;
  List<MessageItem> get messages => _messages;
  bool get hasOlder => _nextBefore != null;
  bool get loadingThread => _loadingThread;
  bool get loadingOlder => _loadingOlder;
  bool get sending => _sending;
  String? get ticketActionError => _ticketActionError;
  ReplyKind get replyKind => _replyKind;

  /// `clientMessageId` of the draft that failed to send: reused when the same draft is retried.
  String? get pendingClientMessageId => _pending?.clientMessageId;

  // ---- Offline state proxies ----------------------------------------------------------------

  bool get isOffline =>
      (networkBlocked?.call() ?? false) || (offline?.isOffline ?? false);

  /// True while the session is an unconfirmed offline boot: no call to the server whatever the
  /// state of the offline controller.
  final bool Function()? networkBlocked;
  bool get offlineDisabledByAdmin => offline?.offlineDisabledByAdmin ?? false;
  bool get isOfflineGrantExpired => offline?.isGrantExpired ?? false;
  bool get canUseOfflineCache => offline?.canUseOfflineCache ?? false;
  bool get canQueueOffline => offline?.canQueueOffline ?? false;

  /// Another tab/window owns the offline database (or its key is unreadable): online-only page.
  bool get offlineOnlyNotice => offline?.onlineOnlyNotice ?? false;
  bool get grantRevokedNotice => offline?.grantRevokedNotice ?? false;
  DateTime? get lastSyncedAt => offline?.syncedAt;
  bool get isSyncedDataOld => offline?.isSyncedDataOld ?? false;
  int get unsentOutboxCount => offline?.unsentOutboxCount ?? 0;

  /// Local outbox items of the open conversation, excluding any already returned by the server
  /// (deduped by `clientMessageId` so a sent item never renders twice).
  List<OutboxItem> get selectedOutbox {
    final open = _selected;
    final offlineCtrl = offline;
    if (open == null || offlineCtrl == null) return const [];
    final serverClientIds = <String>{
      for (final m in _messages)
        if (m.clientMessageId != null && m.clientMessageId!.isNotEmpty)
          m.clientMessageId!,
    };
    return [
      for (final item in offlineCtrl.outboxFor(open.uuid))
        if (!serverClientIds.contains(item.clientMessageId)) item,
    ];
  }

  void _onOfflineChanged() {
    if (_disposed) return;
    final offlineCtrl = offline;
    if (offlineCtrl != null && isOffline) {
      if (offlineCtrl.canUseOfflineCache) {
        _conversations = offlineCtrl.readCachedConversations(
          tab: _tab,
          meUuid: me.uuid,
          search: _search,
          accountUuid: _accountUuid,
        );
        final open = _selected;
        if (open != null) {
          _messages = offlineCtrl.readCachedMessages(open.uuid);
        }
      } else {
        // Grant expired or offline disabled while offline: stop showing cached content.
        _conversations = const [];
        _messages = const [];
      }
    }
    notifyListeners();
  }

  void _onOfflineCacheWiped() {
    if (_disposed) return;
    if (isOffline) {
      _conversations = const [];
      _messages = const [];
    }
    notifyListeners();
  }

  /// The connection came back and the outbox was flushed: refresh the list and the open thread.
  /// The server confirmed the session after an offline boot: release the remote loads.
  Future<void> resumeAfterConfirmation() => _onOfflineReconnected();

  Future<void> _onOfflineReconnected() async {
    if (_disposed) return;
    await _initRemote(list: false);
    await Future.wait([
      loadList(silent: true),
      if (_selected != null) loadThread(silent: true),
    ]);
  }

  Future<void> _onOutboxMessageSent(String conversationUuid) async {
    if (_disposed) return;
    if (_selected?.uuid == conversationUuid) {
      await loadThread(silent: true);
    } else {
      // Refresh that conversation's messages or reconcile `sent` outbox item cleanly.
      try {
        final page = await api.messages(conversationUuid);
        await offline?.cacheMessages(conversationUuid, page.items);
        await offline?.reconcileThreadMessages(conversationUuid, page.items);
      } on ApiException {
        // Keep the sent item until the conversation is loaded cleanly.
      }
    }
    await loadList(silent: true);
  }

  void dismissGrantRevokedNotice() => offline?.dismissGrantRevokedNotice();

  String? readDraft(String conversationUuid) =>
      offline?.readDraft(conversationUuid);

  Future<void> saveDraft(String conversationUuid, String body) =>
      offline?.saveDraft(conversationUuid, body) ?? Future<void>.value();

  Future<void> deleteDraft(String conversationUuid) =>
      offline?.deleteDraft(conversationUuid) ?? Future<void>.value();

  Future<void> retryOutboxItem(String clientMessageId) async {
    await offline?.retryOutboxItem(clientMessageId);
  }

  Future<void> dismissOutboxItem(String clientMessageId) async {
    await offline?.dismissOutboxItem(clientMessageId);
  }

  final Set<String> _noteInFlight = <String>{};

  /// True while "send as note" of this rejected item runs (the button is disabled).
  bool isSendingRejectedAsNote(String clientMessageId) =>
      _noteInFlight.contains(clientMessageId);

  Future<void> sendRejectedAsNote(String clientMessageId) async {
    if (!_noteInFlight.add(clientMessageId)) return;
    notifyListeners();
    try {
      await offline?.sendRejectedAsNote(clientMessageId);
    } on OutboxFullException catch (error) {
      _emit(InboxNotice.outboxFull, '${error.limit}');
    } on ApiException catch (error) {
      if (!error.isUnauthorized) _emit(InboxNotice.sendFailed);
    } finally {
      _noteInFlight.remove(clientMessageId);
      notifyListeners();
    }
  }

  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  void _emit(InboxNotice notice, [String? detail]) {
    if (!_disposed) _events.add(InboxEvent(notice, detail));
  }

  /// Lets the composer report a client-side problem (microphone denied, no encoder).
  void announce(InboxNotice notice) => _emit(notice);

  bool _remoteStarted = false;

  Future<void> init() async {
    await offline?.start();
    if (isOffline) {
      // Offline (or an unconfirmed offline boot): the cache only, no call to the server. The
      // rest loads once the connection is confirmed.
      await loadList();
      return;
    }
    await _initRemote(list: true);
  }

  Future<void> _initRemote({required bool list}) async {
    if (_remoteStarted) return;
    _remoteStarted = true;
    _watcher?.start();
    await Future.wait([
      if (list) loadList(),
      loadAccounts(),
      loadQuickReplies(),
      refreshUnread(),
    ]);
  }

  /// Page visibility, forwarded to the long-poll (paused after 5 hidden minutes).
  void visibilityChanged(bool visible) => _watcher?.visibilityChanged(visible);

  // ---- List ---------------------------------------------------------------------------------

  Future<void> setTab(InboxTab tab) async {
    if (tab == _tab) return;
    _tab = tab;
    notifyListeners();
    await loadList();
  }

  Future<void> setSearch(String value) async {
    final next = value.trim();
    if (next == _search) return;
    _search = next;
    notifyListeners();
    await loadList();
  }

  Future<void> setAccount(String? uuid) async {
    if (uuid == _accountUuid) return;
    _accountUuid = uuid;
    notifyListeners();
    await loadList();
  }

  Future<void> loadList({bool silent = false}) async {
    final request = ++_listRequest;
    final offlineCtrl = offline;
    if (offlineCtrl != null && isOffline) {
      if (offlineCtrl.canUseOfflineCache) {
        _conversations = offlineCtrl.readCachedConversations(
          tab: _tab,
          meUuid: me.uuid,
          search: _search,
          accountUuid: _accountUuid,
        );
        _listFailed = false;
      } else {
        _conversations = const [];
        _listFailed = true;
      }
      _loadingList = false;
      notifyListeners();
      return;
    }
    if (!silent) {
      _loadingList = true;
      _listFailed = false;
      notifyListeners();
    }
    try {
      final items = await api.list(
        tab: _tab,
        search: _search,
        accountUuid: _accountUuid,
      );
      // Only the newest request may replace the list.
      if (request != _listRequest) return;
      offlineCtrl?.markNetworkOnline();
      _conversations = items;
      for (final item in items) {
        _noteAssignee(item);
      }
      unawaited(
        offlineCtrl?.cacheConversations(
          items,
          replace:
              _tab == InboxTab.all &&
              _search.isEmpty &&
              (_accountUuid == null || _accountUuid!.isEmpty),
          protectUuid: _selected?.uuid,
        ),
      );
      final open = _selected;
      if (open != null) {
        for (final item in items) {
          if (item.uuid == open.uuid) {
            _selected = item;
            break;
          }
        }
      }
    } on ApiException catch (error) {
      if (request == _listRequest && error.isNetwork && offlineCtrl != null) {
        offlineCtrl.markNetworkOffline();
        if (offlineCtrl.canUseOfflineCache) {
          _conversations = offlineCtrl.readCachedConversations(
            tab: _tab,
            meUuid: me.uuid,
            search: _search,
            accountUuid: _accountUuid,
          );
          _listFailed = false;
        } else {
          _conversations = const [];
          _listFailed = true;
          if (!silent) _emit(InboxNotice.loadListFailed);
        }
      } else if (!silent && request == _listRequest && !error.isUnauthorized) {
        _listFailed = true;
        _emit(InboxNotice.loadListFailed);
      }
    } finally {
      if (request == _listRequest) {
        _loadingList = false;
        notifyListeners();
      }
    }
  }

  /// Remembers who owns [item]. With [quiet] (an action of this user, a conversation opened by
  /// the App) a conversation that is mine is never announced as newly assigned.
  void _noteAssignee(ConversationItem item, {bool quiet = false}) {
    _assignee[item.uuid] = item.assignedUserUuid;
    if (item.assignedUserUuid != me.uuid) {
      _announced.remove(item.uuid);
    } else if (quiet) {
      _announced.add(item.uuid);
    }
  }

  Future<void> loadAccounts() async {
    try {
      _accounts = await api.accounts();
      notifyListeners();
    } on ApiException {
      // Without the account list the filter is simply not offered.
    }
  }

  Future<void> loadQuickReplies() async {
    try {
      _quickReplies = await api.quickReplies();
      notifyListeners();
    } on ApiException {
      // The composer works without quick replies.
    }
  }

  Future<void> refreshUnread() async {
    try {
      _unread = await api.unreadSummary();
      unreadLoaded = true;
      notifyListeners();
    } on ApiException {
      // Keep the last counters.
    }
  }

  // ---- Thread -------------------------------------------------------------------------------

  Future<void> select(ConversationItem conversation) async {
    _pending = null;
    _selected = conversation;
    _messages = const [];
    _nextBefore = null;
    _replyKind = conversation.isWindowClosed()
        ? ReplyKind.note
        : ReplyKind.reply;
    notifyListeners();
    await loadThread();
    if (_selected?.uuid == conversation.uuid &&
        conversation.unreadCount > 0 &&
        (conversation.channelCapabilities == null ||
            conversation.channelCapabilities!.markRead)) {
      await markRead(conversation.uuid);
    }
  }

  /// Opens a conversation by uuid (App command `open-conversation`): the tab that contains it is
  /// chosen from the conversation itself (mine, queue or all), then it is selected.
  Future<void> openByUuid(String uuid) async {
    if (isOffline) return;
    ConversationItem? target;
    try {
      target = await api.get(uuid);
    } on ApiException {
      return;
    }
    if (target == null || _disposed) return;
    _noteAssignee(target, quiet: true);
    final tab = target.assignedUserUuid == me.uuid
        ? InboxTab.mine
        : target.assignedUserUuid == null &&
              target.state == ConversationState.open
        ? InboxTab.queue
        : InboxTab.all;
    if (tab != _tab || _search.isNotEmpty) {
      _tab = tab;
      _search = '';
      notifyListeners();
      await loadList();
    }
    final listed = _conversations.where((c) => c.uuid == uuid);
    await select(listed.isEmpty ? target : listed.first);
  }

  /// App command `focus`.
  void requestFocus() {
    if (!_disposed) _focusRequests.add(null);
  }

  void closeThread() {
    _pending = null;
    _threadRequest++;
    _selected = null;
    _messages = const [];
    _nextBefore = null;
    notifyListeners();
  }

  void setReplyKind(ReplyKind kind) {
    if (kind == _replyKind) return;
    _replyKind = kind;
    notifyListeners();
  }

  Future<void> loadThread({bool silent = false}) async {
    final target = _selected;
    if (target == null) return;
    final request = ++_threadRequest;
    final offlineCtrl = offline;
    if (offlineCtrl != null && isOffline) {
      _messages = offlineCtrl.canUseOfflineCache
          ? offlineCtrl.readCachedMessages(target.uuid)
          : const [];
      _nextBefore = null;
      _loadingThread = false;
      notifyListeners();
      return;
    }
    if (!silent) {
      _loadingThread = true;
      notifyListeners();
    }
    try {
      final page = await api.messages(target.uuid);
      if (request != _threadRequest || _selected?.uuid != target.uuid) return;
      offlineCtrl?.markNetworkOnline();
      if (silent && _messages.isNotEmpty) {
        _messages = mergeNewest(_messages, page.items);
      } else {
        _messages = page.items;
        _nextBefore = page.nextBefore;
      }
      unawaited(offlineCtrl?.cacheMessages(target.uuid, _messages));
      await offlineCtrl?.reconcileThreadMessages(target.uuid, _messages);
    } on ApiException catch (error) {
      if (request == _threadRequest && error.isNetwork && offlineCtrl != null) {
        offlineCtrl.markNetworkOffline();
        if (offlineCtrl.canUseOfflineCache) {
          _messages = offlineCtrl.readCachedMessages(target.uuid);
          _nextBefore = null;
        } else if (!silent) {
          _emit(InboxNotice.loadThreadFailed);
        }
      } else if (!silent && !error.isUnauthorized) {
        _emit(InboxNotice.loadThreadFailed);
      }
      // Gone or no longer visible: the cached row, messages and draft go too.
      if (error.status == 403 || error.status == 404) {
        unawaited(offlineCtrl?.discardConversation(target.uuid));
      }
    } finally {
      if (request == _threadRequest) {
        _loadingThread = false;
        notifyListeners();
      }
    }
  }

  /// Pages back with the `nextBefore` cursor of the oldest loaded message.
  Future<void> loadOlder() async {
    final target = _selected;
    final before = _nextBefore;
    if (target == null || before == null || _loadingOlder) return;
    _loadingOlder = true;
    notifyListeners();
    try {
      final page = await api.messages(target.uuid, before: before);
      if (_selected?.uuid != target.uuid) return;
      final known = {for (final m in _messages) m.uuid};
      _messages = [
        ...page.items.where((m) => !known.contains(m.uuid)),
        ..._messages,
      ];
      _nextBefore = page.nextBefore;
    } on ApiException catch (error) {
      if (!error.isUnauthorized) _emit(InboxNotice.loadThreadFailed);
    } finally {
      _loadingOlder = false;
      notifyListeners();
    }
  }

  /// The newest page replaces the same messages (their delivery state may have changed) and the
  /// older pages already loaded stay.
  @visibleForTesting
  static List<MessageItem> mergeNewest(
    List<MessageItem> existing,
    List<MessageItem> newest,
  ) {
    if (newest.isEmpty) return existing;
    final first = newest.first;
    final index = existing.indexWhere((m) => m.uuid == first.uuid);
    final List<MessageItem> head;
    if (index >= 0) {
      head = existing.sublist(0, index);
    } else {
      final at = first.sentAt;
      head = at == null
          ? existing
          : [
              for (final m in existing)
                if (m.sentAt != null && m.sentAt!.isBefore(at)) m,
            ];
    }
    return [...head, ...newest];
  }

  Future<void> markRead(String uuid) async {
    if (isOffline) return;
    try {
      await api.markRead(uuid);
    } on ApiException {
      return;
    }
    _conversations = [
      for (final item in _conversations)
        item.uuid == uuid ? item.copyWith(unreadCount: 0) : item,
    ];
    final open = _selected;
    if (open != null && open.uuid == uuid) {
      _selected = open.copyWith(unreadCount: 0);
    }
    notifyListeners();
    await refreshUnread();
  }

  // ---- Composer -----------------------------------------------------------------------------

  /// Sends [text] as a reply or an internal note. The draft keeps one `clientMessageId` until it
  /// is accepted, so retrying after a failure (or a lost answer) never duplicates the message.
  /// While offline (or on a network failure with an active offline grant), enqueues into the
  /// encrypted outbox and clears the draft atomically.
  Future<bool> send(String text) async {
    final conversation = _selected;
    final body = text.trim();
    if (conversation == null || body.isEmpty || _sending) return false;
    final note = _replyKind == ReplyKind.note;
    final offlineCtrl = offline;

    final pending = _pending;
    final draft =
        pending != null &&
            pending.conversationUuid == conversation.uuid &&
            pending.body == body &&
            pending.note == note
        ? pending
        : _PendingMessage(conversation.uuid, body, note, newUuidV4());

    if (offlineCtrl != null && isOffline) {
      if (!offlineCtrl.canQueueOffline) {
        _emit(InboxNotice.sendFailed);
        return false;
      }
      // Same guard and same clientMessageId as the online path: a double tap or a repeating
      // Enter can never enqueue the message twice.
      _pending = draft;
      _sending = true;
      notifyListeners();
      try {
        await offlineCtrl.enqueue(
          conversationUuid: conversation.uuid,
          note: note,
          body: body,
          clientMessageId: draft.clientMessageId,
        );
        if (identical(_pending, draft)) _pending = null;
        return true;
      } on OutboxFullException catch (error) {
        _emit(InboxNotice.outboxFull, '${error.limit}');
        return false;
      } catch (_) {
        // The item could not be made durable (storage failed): it was not queued.
        _emit(InboxNotice.sendFailed);
        return false;
      } finally {
        _sending = false;
        notifyListeners();
      }
    }

    _pending = draft;
    _sending = true;
    notifyListeners();
    try {
      await api.sendMessage(
        conversation.uuid,
        note: note,
        body: body,
        clientMessageId: draft.clientMessageId,
      );
      offlineCtrl?.markNetworkOnline();
      if (identical(_pending, draft)) _pending = null;
      unawaited(offlineCtrl?.deleteDraft(conversation.uuid));
      // A reply by the assignee accepts an offer (the server clears it).
      final open = _selected;
      if (!note &&
          open != null &&
          open.uuid == conversation.uuid &&
          open.offerExpiresAt != null &&
          open.assignedUserUuid == me.uuid) {
        _selected = open.copyWith(clearOffer: true);
      }
      await Future.wait([loadThread(silent: true), loadList(silent: true)]);
      return true;
    } on ApiException catch (error) {
      if (error.isNetwork && offlineCtrl != null) {
        offlineCtrl.markNetworkOffline();
        if (offlineCtrl.canQueueOffline) {
          try {
            await offlineCtrl.enqueue(
              conversationUuid: conversation.uuid,
              note: note,
              body: body,
              clientMessageId: draft.clientMessageId,
            );
            if (identical(_pending, draft)) _pending = null;
            return true;
          } on OutboxFullException catch (full) {
            _emit(InboxNotice.outboxFull, '${full.limit}');
            return false;
          }
        }
      }
      if (error.code == windowClosedCode) {
        // The API decides the window: switch the composer to internal notes.
        _replyKind = ReplyKind.note;
        _emit(InboxNotice.windowClosed);
        if (identical(_pending, draft)) _pending = null;
      } else if (error.code == clientMessageConflictCode) {
        _pending = null;
        _emit(InboxNotice.sendFailed);
      } else if (!error.isUnauthorized) {
        _emit(InboxNotice.sendFailed);
      }
      return false;
    } finally {
      _sending = false;
      notifyListeners();
    }
  }

  // ---- Media (C5) ---------------------------------------------------------------------------

  bool _uploading = false;
  _PendingMedia? _pendingMedia;
  final Map<String, ({Uint8List bytes, String? contentType})> _attachments = {};
  final Map<String, Future<({Uint8List bytes, String? contentType})>> _loading =
      {};

  /// A file is being uploaded or its media message is being sent.
  bool get uploading => _uploading;

  /// Largest file the API accepts (16 MiB); checked here only to spare a useless upload.
  static const maxUploadBytes = 16 * 1024 * 1024;

  /// Uploads [bytes] and sends them as a media reply. One `clientMessageId` per picked file, so
  /// a retry after a lost answer never duplicates the message. Returns true when sent.
  Future<bool> sendMedia({
    required Uint8List bytes,
    required String fileName,
    required String contentType,
    String? caption,
    bool voice = false,
    int? durationMs,
  }) async {
    final conversation = _selected;
    if (conversation == null || _uploading || _sending || isOffline) {
      return false;
    }
    final capabilities = conversation.channelCapabilities;
    // A missing descriptor is an unavailable capability lookup, not a
    // statement that the channel cannot receive media. Preserve the legacy
    // behavior and let the API reject unsupported content.
    if (capabilities != null && !capabilities.media) return false;
    // The client/platform cap always applies. A known channel descriptor may
    // narrow it further, but it must never widen the platform limit.
    final channelMaxBytes = capabilities?.maxMediaBytes;
    final maxBytes = channelMaxBytes == null
        ? maxUploadBytes
        : channelMaxBytes < maxUploadBytes
        ? channelMaxBytes
        : maxUploadBytes;
    if (bytes.isEmpty || bytes.length > maxBytes) {
      _emit(InboxNotice.mediaTooLarge, _formatByteLimit(maxBytes));
      return false;
    }
    final conversationUuid = conversation.uuid;
    final pending = _pendingMedia;
    final draft =
        pending != null &&
            pending.conversationUuid == conversationUuid &&
            pending.fileName == fileName &&
            pending.size == bytes.length
        ? pending
        : _PendingMedia(conversationUuid, fileName, bytes.length, newUuidV4());
    _pendingMedia = draft;
    _uploading = true;
    notifyListeners();
    try {
      // The upload is kept when only the send failed: no second upload on retry.
      final media =
          draft.media ??
          await api.uploadAttachment(
            conversationUuid,
            bytes: bytes,
            fileName: fileName,
            contentType: contentType,
            voice: voice,
            durationMs: durationMs,
          );
      draft.media = media;
      await api.sendMedia(
        conversationUuid,
        kind: media.kind,
        media: media,
        body: caption,
        clientMessageId: draft.clientMessageId,
      );
      if (identical(_pendingMedia, draft)) _pendingMedia = null;
      await Future.wait([loadThread(silent: true), loadList(silent: true)]);
      return true;
    } on ApiException catch (error) {
      if (error.isUnauthorized) return false;
      if (error.code == windowClosedCode) {
        _replyKind = ReplyKind.note;
        _pendingMedia = null;
        _emit(InboxNotice.windowClosed);
      } else if (error.code == storageUnavailableCode) {
        _pendingMedia = null;
        _emit(InboxNotice.storageUnavailable);
      } else if (error.code == fileInfectedCode) {
        _pendingMedia = null;
        _emit(InboxNotice.fileInfected);
      } else if (error.code == fileScanTooLargeCode) {
        _pendingMedia = null;
        _emit(InboxNotice.fileScanTooLarge);
      } else if (error.code == fileScanRejectedCode) {
        _pendingMedia = null;
        _emit(InboxNotice.fileScanRejected);
      } else if (error.code == scanUnavailableCode) {
        _emit(InboxNotice.scanUnavailable);
      } else if (error.status == 413) {
        _pendingMedia = null;
        _emit(InboxNotice.mediaTooLarge, _formatByteLimit(maxBytes));
      } else if (error.code == clientMessageConflictCode) {
        _pendingMedia = null;
        _emit(InboxNotice.sendFailed);
      } else {
        _emit(
          draft.media == null
              ? InboxNotice.uploadFailed
              : InboxNotice.sendFailed,
        );
      }
      return false;
    } finally {
      _uploading = false;
      notifyListeners();
    }
  }

  static String _formatByteLimit(int? bytes) {
    final value = bytes ?? maxUploadBytes;
    if (value % (1024 * 1024) == 0) return '${value ~/ (1024 * 1024)} MB';
    if (value % 1024 == 0) return '${value ~/ 1024} KB';
    return '$value B';
  }

  /// Bytes of a message attachment through the authenticated proxy, cached for this session
  /// (memory only: nothing is persisted). Throws [ApiException] when it cannot be fetched.
  Future<({Uint8List bytes, String? contentType})> attachmentOf(
    String messageUuid,
  ) {
    final conversation = _selected;
    if (conversation == null) return Future.error(const ApiException(404));
    final key = '${conversation.uuid}/$messageUuid';
    final cached = _attachments[key];
    if (cached != null) return Future.value(cached);
    return _loading[key] ??= api
        .attachment(conversation.uuid, messageUuid)
        .then((value) {
          if (_attachments.length >= 40) {
            _attachments.remove(_attachments.keys.first);
          }
          return _attachments[key] = value;
        })
        .whenComplete(() {
          _loading.remove(key);
        });
  }

  // ---- Actions ------------------------------------------------------------------------------

  Future<bool> take() => _update({
    'AssignedUserUsrUUID': me.uuid,
    'CnvState': 'open',
  }, InboxNotice.taken);

  /// Accepts an offered conversation (`POST /conversations/:uuid/accept`); a reply does it too.
  Future<bool> accept(ConversationItem conversation) async {
    if (isOffline) return false;
    try {
      final updated = await api.accept(conversation.uuid);
      if (updated != null) {
        _noteAssignee(updated, quiet: true);
        if (_selected?.uuid == conversation.uuid) _selected = updated;
      }
      _emit(InboxNotice.accepted);
      notifyListeners();
      await Future.wait([
        loadList(silent: true),
        if (updated == null) refreshSelected(),
      ]);
      return true;
    } on ApiException catch (error) {
      if (error.isUnauthorized) return false;
      if (error.isConflict) {
        _emit(InboxNotice.offerNotYours);
        await reloadOpen();
      } else {
        _emit(InboxNotice.actionFailed);
      }
      return false;
    }
  }

  Future<bool> resolve() =>
      _update({'CnvState': 'resolved'}, InboxNotice.closed);

  Future<bool> closeConversation({
    String? reasonUuid,
    String? note,
    bool resolveTicket = false,
  }) async {
    final conversation = _selected;
    if (conversation == null || isOffline) return false;
    try {
      final updated = await api.close(
        conversation.uuid,
        revision: conversation.revision,
        reasonUuid: reasonUuid,
        note: note,
        resolveTicket: resolveTicket,
      );
      if (updated != null) {
        _noteAssignee(updated, quiet: true);
        if (_selected?.uuid == conversation.uuid) _selected = updated;
        notifyListeners();
      }
      _emit(InboxNotice.closed);
      await Future.wait([loadList(silent: true), refreshUnread()]);
      return true;
    } on ApiException catch (error) {
      if (error.isUnauthorized) return false;
      if (error.isConflict) {
        _emit(InboxNotice.conflict);
        await reloadOpen();
      } else {
        _emit(InboxNotice.actionFailed);
      }
      return false;
    }
  }

  Future<bool> reopen() => _update({'CnvState': 'open'}, InboxNotice.reopened);

  Future<bool> snooze(DateTime until) => _update({
    'CnvState': 'snoozed',
    'CnvSnoozedUntil': until.toUtc().toIso8601String(),
  }, InboxNotice.snoozed);

  Future<bool> setPriority(ConversationPriority priority) =>
      _update({'CnvPriority': priority.name}, InboxNotice.priorityChanged);

  /// Assigns to a member, or to a support team (which clears the person).
  Future<bool> transfer(Assignee target) => _update(
    target.isTeam
        ? {'SupportTeamStmUUID': target.uuid, 'AssignedUserUsrUUID': null}
        : {'AssignedUserUsrUUID': target.uuid},
    InboxNotice.transferred,
    detail: target.name,
  );

  Future<bool> transferTicket({
    required String note,
    Assignee? team,
    Assignee? member,
  }) async {
    final conversation = _selected;
    final ticketUuid = conversation?.supportTicketUuid;
    if (conversation == null ||
        ticketUuid == null ||
        isOffline ||
        _ticketMutating) {
      return false;
    }
    _ticketMutating = true;
    _ticketActionError = null;
    try {
      final result = await api.transferTicket(
        ticketUuid,
        targetTeamUuid: team?.uuid,
        targetAssignedToUserUuid: member?.uuid,
        note: note,
        expectedRevision:
            conversation.supportTicketRevision ?? conversation.revision,
        idempotencyKey: newUuidV4(),
      );
      if (result.conversation != null) {
        _selected = result.conversation;
      } else if (result.ticket != null) {
        _selected = conversation.withTicketResult(result.ticket!);
      }
      notifyListeners();
      await loadList(silent: true);
      return true;
    } on ApiException catch (error) {
      if (error.status == 404) {
        _ticketActionError = 'notFound';
      } else if (error.isConflict) {
        _ticketActionError = 'conflict';
        _emit(InboxNotice.conflict);
      } else if (!error.isUnauthorized) {
        _emit(InboxNotice.actionFailed);
      }
      notifyListeners();
      return false;
    } finally {
      _ticketMutating = false;
    }
  }

  Future<bool> resolveTicket() async {
    final conversation = _selected;
    final ticketUuid = conversation?.supportTicketUuid;
    if (conversation == null ||
        ticketUuid == null ||
        isOffline ||
        _ticketMutating) {
      return false;
    }
    _ticketMutating = true;
    _ticketActionError = null;
    try {
      final result = await api.resolveTicket(
        ticketUuid,
        expectedRevision:
            conversation.supportTicketRevision ?? conversation.revision,
        idempotencyKey: newUuidV4(),
      );
      if (result.conversation != null) {
        _selected = result.conversation;
      } else if (result.ticket != null) {
        _selected = conversation.withTicketResult(result.ticket!);
      }
      notifyListeners();
      return true;
    } on ApiException catch (error) {
      if (error.status == 404) {
        _ticketActionError = 'notFound';
      } else if (error.isConflict) {
        _ticketActionError = 'conflict';
        _emit(InboxNotice.conflict);
      } else if (!error.isUnauthorized) {
        _emit(InboxNotice.actionFailed);
      }
      notifyListeners();
      return false;
    } finally {
      _ticketMutating = false;
    }
  }

  Future<bool> _update(
    Map<String, Object?> changes,
    InboxNotice success, {
    String? detail,
  }) async {
    final conversation = _selected;
    if (conversation == null || isOffline) return false;
    try {
      final updated = await api.update(
        conversation.uuid,
        revision: conversation.revision,
        changes: changes,
      );
      if (updated != null) _noteAssignee(updated, quiet: true);
      if (updated != null && _selected?.uuid == conversation.uuid) {
        _selected = updated;
        notifyListeners();
      }
      _emit(success, detail);
      await Future.wait([
        loadList(silent: true),
        refreshUnread(),
        if (updated == null) refreshSelected(),
      ]);
      return true;
    } on ApiException catch (error) {
      if (error.isUnauthorized) return false;
      if (error.isConflict) {
        // Someone else changed it: show what the server has now and say so.
        _emit(InboxNotice.conflict);
        await reloadOpen();
      } else {
        _emit(InboxNotice.actionFailed);
      }
      return false;
    }
  }

  Future<void> refreshSelected() async {
    final open = _selected;
    if (open == null) return;
    try {
      final fresh = await api.get(open.uuid);
      if (_selected?.uuid != open.uuid) return;
      if (fresh != null) {
        _selected = fresh;
        notifyListeners();
      }
    } on ApiException catch (error) {
      if (error.status == 404 && _selected?.uuid == open.uuid) closeThread();
    }
  }

  /// Reloads the lists, the open conversation and its newest messages.
  Future<void> reloadOpen() async {
    await Future.wait([
      loadList(silent: true),
      refreshSelected(),
      loadThread(silent: true),
      refreshUnread(),
    ]);
  }

  // ---- Real time ----------------------------------------------------------------------------

  /// A push gateway batch: reload the lists; reload the thread when it is one of the changes.
  void handleChanges(List<ConversationChange> changes) {
    final open = _selected;
    final affected =
        open != null && changes.any((c) => c.conversationUuid == open.uuid);
    final before = Map<String, String?>.of(_assignee);
    unawaited(
      loadList(silent: true).then((_) => _detectAssignments(changes, before)),
    );
    unawaited(refreshUnread());
    if (affected) {
      unawaited(_refreshOpenAfterChange());
    }
  }

  /// A conversation of the feed that is mine now and was not before is a new assignment. Plain
  /// messages of conversations never seen are not checked (no request per message).
  Future<void> _detectAssignments(
    List<ConversationChange> changes,
    Map<String, String?> before,
  ) async {
    final candidates = <String>{
      for (final change in changes)
        if (!change.isMessage || before.containsKey(change.conversationUuid))
          change.conversationUuid,
    }.take(10);
    for (final uuid in candidates) {
      if (_disposed) return;
      if (before[uuid] == me.uuid || _announced.contains(uuid)) continue;
      if (_assignee[uuid] != me.uuid) {
        // Not in the list that was refreshed (another tab): ask for it.
        try {
          final item = await api.get(uuid);
          if (item != null) _noteAssignee(item);
        } on ApiException {
          continue;
        }
      }
      if (_assignee[uuid] == me.uuid) {
        _announced.add(uuid);
        _assignments.add(uuid);
      }
    }
  }

  Future<void> _refreshOpenAfterChange() async {
    await Future.wait([refreshSelected(), loadThread(silent: true)]);
    final open = _selected;
    if (open != null && open.unreadCount > 0) await markRead(open.uuid);
  }

  /// The cursor expired (or the tab came back): reload the lists and the open thread.
  Future<void> resync() => reloadOpen();

  @override
  void dispose() {
    _disposed = true;
    final offlineCtrl = offline;
    if (offlineCtrl != null) {
      offlineCtrl.removeListener(_onOfflineChanged);
      if (identical(offlineCtrl.onMessageSent, _onOutboxMessageSent)) {
        offlineCtrl.onMessageSent = null;
      }
      if (identical(offlineCtrl.onCacheWiped, _onOfflineCacheWiped)) {
        offlineCtrl.onCacheWiped = null;
      }
      if (identical(offlineCtrl.onReconnected, _onOfflineReconnected)) {
        offlineCtrl.onReconnected = null;
      }
    }
    _watcher?.dispose();
    unawaited(_events.close());
    unawaited(_focusRequests.close());
    unawaited(_assignments.close());
    super.dispose();
  }
}

class _PendingMessage {
  const _PendingMessage(
    this.conversationUuid,
    this.body,
    this.note,
    this.clientMessageId,
  );

  final String conversationUuid;
  final String body;
  final bool note;
  final String clientMessageId;
}

/// An upload kept between attempts: the stored media is not uploaded twice on a retry.
class _PendingMedia {
  _PendingMedia(
    this.conversationUuid,
    this.fileName,
    this.size,
    this.clientMessageId,
  );

  final String conversationUuid;
  final String fileName;
  final int size;
  final String clientMessageId;
  MediaInfo? media;
}
