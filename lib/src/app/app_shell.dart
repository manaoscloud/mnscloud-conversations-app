import 'dart:async';

import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../auth/session.dart';
import '../brand/brand.dart';
import '../conversations/conversations_api.dart';
import '../conversations/inbox_controller.dart';
import '../conversations/inbox_page.dart';
import '../conversations/presence_controller.dart';
import '../conversations/presence_widgets.dart';
import '../core/browser.dart' as browser;
import '../embed/embed_bridge.dart';
import '../embed/embed_scope.dart';
import '../notifications/deep_link.dart';
import '../notifications/notifications_api.dart';
import '../notifications/notifications_controller.dart';
import '../notifications/notifications_page.dart';
import '../notifications/push_platform.dart';
import '../offline/db_lock.dart';
import '../offline/offline_api.dart';
import '../offline/offline_controller.dart';
import '../offline/offline_settings_page.dart';
import '../offline/offline_storage.dart';
import '../version/app_build_info.dart';
import '../pwa/install_app_button.dart';
import '../pwa/pwa.dart';
import 'app_locale.dart';

/// Chooses what the user sees: the session check, the redirect to the App sign-in, an error with
/// retry, or the workspace.
class SessionGate extends StatelessWidget {
  const SessionGate({
    super.key,
    required this.session,
    this.realtime = true,
    this.offlineBackend,
  });

  final SessionController session;

  /// Long-poll on (false in tests that do not need it).
  final bool realtime;

  /// Offline storage backend override (tests).
  final OfflineStorageBackend? offlineBackend;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    return ListenableBuilder(
      listenable: session,
      builder: (context, _) {
        switch (session.status) {
          case SessionStatus.loading:
            return _Splash(message: l.checkingSession, busy: true);
          case SessionStatus.signedOut:
            return _Splash(message: l.redirectingToSignIn, busy: true);
          case SessionStatus.failed:
            return _Splash(
              message: l.sessionError,
              action: FilledButton(
                key: const Key('retrySession'),
                onPressed: () => unawaited(session.start()),
                child: Text(l.retry),
              ),
            );
          case SessionStatus.ready:
            if (session.environment == null) {
              return _Splash(
                message: l.noEnvironment,
                action: OutlinedButton(
                  onPressed: () => unawaited(session.signOut()),
                  child: Text(l.signOut),
                ),
              );
            }
            return AppShell(
              session: session,
              realtime: realtime,
              offlineBackend: offlineBackend,
            );
        }
      },
    );
  }
}

class _Splash extends StatelessWidget {
  const _Splash({required this.message, this.busy = false, this.action});

  final String message;
  final bool busy;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (busy) const CircularProgressIndicator(),
              if (busy) const SizedBox(height: 16),
              Text(message, textAlign: TextAlign.center),
              if (action != null) ...[const SizedBox(height: 16), action!],
            ],
          ),
        ),
      ),
    );
  }
}

/// Header and workspace of a signed-in user in the selected environment. Changing the
/// environment starts a fresh inbox (lists, thread and long-poll cursor never cross tenants).
class AppShell extends StatefulWidget {
  const AppShell({
    super.key,
    required this.session,
    this.realtime = true,
    this.openInApp,
    this.embed,
    this.onNotificationClick,
    this.push,
    this.offlineBackend,
  });

  final SessionController session;
  final bool realtime;
  final void Function(String path)? openInApp;

  /// Bridge to the App (tests); by default the one of the page (`?embed=app|popout`), if any.
  final EmbedBridge? embed;

  /// Registers the listener of a notification clicked while the app is open (tests); by default
  /// the one of the PWA bridge.
  final void Function(void Function(String url) listener)? onNotificationClick;

  /// Web Push of the browser (tests); by default the PWA bridge.
  final PushPlatform? push;

  /// Encrypted offline storage backend (tests); defaults to the platform backend.
  final OfflineStorageBackend? offlineBackend;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  late OfflineController _offline;
  late InboxController _inbox;
  late PresenceController _presence;
  void Function()? _stopVisibility;
  late String _environmentUuid;
  int _badge = -1;
  EmbedBridge? _bridge;
  bool _ownsBridge = false;
  StreamSubscription<String>? _assignments;
  DeepLink? _pendingLink;
  bool _closed = false;
  late final BrowserDeviceSync _deviceSync;
  final GlobalKey<PopupMenuButtonState<EnvironmentAccess>> _environmentMenu =
      GlobalKey<PopupMenuButtonState<EnvironmentAccess>>();

  SessionController get _session => widget.session;

  OfflineController _createOffline(String environmentUuid) => OfflineController(
    userUuid: _session.user!.uuid,
    environmentUuid: environmentUuid,
    offlineApi: OfflineApi(_session.api),
    conversationsApi: ConversationsApi(_session.api),
    backend: widget.offlineBackend,
    // An offline boot already holds the database lock: take it over instead of asking again.
    acquireDbLock: (name) async =>
        _session.takeBootLock(name) ?? await acquireExclusiveDbLock(name),
    enablePeriodicFlush: widget.realtime,
    // The API client already points at the new environment when the old controller is still
    // alive: nothing of it may be sent there.
    environmentIsCurrent: () =>
        !_session.offlineBoot && _session.environment?.uuid == environmentUuid,
    // An unconfirmed offline boot talks to nobody until the same user is confirmed.
    networkBlocked: () => _session.offlineBoot,
  );

  InboxController _createInbox() => InboxController(
    api: ConversationsApi(_session.api),
    me: _session.user!,
    company: _session.environment?.name,
    offline: _offline,
    networkBlocked: () => _session.offlineBoot,
    realtime: widget.realtime,
  );

  PresenceController _createPresence() {
    final controller = PresenceController(api: ConversationsApi(_session.api));
    // Tests that do not need presence (realtime off) still load it once; the heartbeat only
    // fires every 60 s.
    if (!_session.offlineBoot) unawaited(controller.start());
    return controller;
  }

  @override
  void initState() {
    super.initState();
    _environmentUuid = _session.environment!.uuid;
    _wasOfflineBoot = _session.offlineBoot;
    _offline = _createOffline(_environmentUuid);
    _inbox = _createInbox();
    _presence = _createPresence();
    _stopVisibility = browser.listenVisibility(
      (visible) => _presence.visibilityChanged(visible),
    );
    _inbox.addListener(_syncBadge);
    _session.addListener(_onSession);
    _deviceSync = BrowserDeviceSync(
      api: NotificationsApi(_session.api),
      push: widget.push,
      locale: _pushLanguage(),
    );
    // Shared browser: the signed-in user takes this browser's endpoint over at once.
    if (!_session.offlineBoot) unawaited(_deviceSync.refresh());
    // A notification opened the app: its conversation opens once the inbox exists (after the
    // server confirmed the session when this is an offline boot).
    final link = _session.offlineBoot ? null : _session.takeDeepLink();
    if (link != null) unawaited(_inbox.openByUuid(link.conversationUuid));
    (widget.onNotificationClick ?? pwaOnNotificationClick)(_onNotificationClick);
    _bridge = widget.embed;
    if (_bridge == null) {
      _bridge = EmbedBridge.create();
      _ownsBridge = _bridge != null;
    }
    final bridge = _bridge;
    if (bridge != null) {
      bridge.commands = EmbedCommands(
        onOpenConversation: (uuid) => unawaited(_inbox.openByUuid(uuid)),
        onFocus: () => _inbox.requestFocus(),
        onEnvironment: _onEnvironmentCommand,
      );
      _listenAssignments();
      // Sent once, when the session and the environment are known.
      bridge.sendReady(
        version: appBuildInfo.version,
        environmentUuid: _environmentUuid,
      );
    }
  }

  @override
  void dispose() {
    _closed = true;
    unawaited(_assignments?.cancel());
    if (_ownsBridge) {
      _bridge?.dispose();
    } else {
      _bridge?.commands = const EmbedCommands();
    }
    _session.removeListener(_onSession);
    _inbox.removeListener(_syncBadge);
    _inbox.dispose();
    _offline.dispose();
    _stopVisibility?.call();
    _presence.dispose();
    browser.setAppBadge(0);
    super.dispose();
  }

  void _listenAssignments() {
    unawaited(_assignments?.cancel());
    _assignments = _inbox.assignments.listen(
      (uuid) => _bridge?.sendAssignment(uuid),
    );
  }

  /// The App switched environment: follow it when the user has access, otherwise show the normal
  /// environment selector.
  void _onEnvironmentCommand(String uuid) {
    for (final environment in _session.environments) {
      if (environment.uuid == uuid) {
        _session.selectEnvironment(environment);
        return;
      }
    }
    _environmentMenu.currentState?.showButtonMenu();
  }

  /// A notification was clicked while the app is open: switch environment when it names another
  /// one the user can reach, then open the conversation. Anything else is ignored.
  void _onNotificationClick(String url) {
    if (_closed) return;
    final link = DeepLink.parseUrl(url);
    if (link == null) return;
    final target = link.environmentUuid;
    if (target == null || target == _environmentUuid) {
      unawaited(_inbox.openByUuid(link.conversationUuid));
      return;
    }
    for (final environment in _session.environments) {
      if (environment.uuid == target) {
        // The new inbox opens it (see _onSession).
        _pendingLink = link;
        _session.selectEnvironment(environment);
        return;
      }
    }
  }

  /// The language of the notification texts: the chosen app language, or the browser language
  /// when the app follows the system.
  String _pushLanguage() => appLocale.value?.languageCode ?? browser.language();

  Future<void> _signOut() async {
    // A tab that does not own the database asks the owner tab for its unsent count.
    final unsent = await _offline.unsentCountForSignOut();
    if (unsent > 0 && mounted) {
      final l = AppLocalizations.of(context)!;
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          key: const Key('signOutUnsentDialog'),
          title: Text(l.signOutUnsentTitle),
          content: Text(l.signOutUnsentMessage(unsent)),
          actions: [
            TextButton(
              key: const Key('cancelSignOut'),
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(l.cancel),
            ),
            FilledButton(
              key: const Key('confirmSignOut'),
              onPressed: () => Navigator.of(context).pop(true),
              child: Text(l.signOut),
            ),
          ],
        ),
      );
      if (confirmed != true) return;
    }
    await _offline.prepareForSignOut();
    await _deviceSync.revokeForSignOut();
    await _session.signOut();
  }

  void _openOfflineDevices() {
    unawaited(
      Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (_) => OfflineSettingsPage(
            isOffline: _offline.isOffline,
            create: () => OfflineSettingsController(
              api: OfflineApi(_session.api),
              currentGrantUuid: _offline.grant?.uuid,
              currentDeviceId: _offline.deviceId,
              onCurrentGrantRevoked: _offline.handleLocalGrantRevoked,
              onPolicyUpdated: (_) =>
                  _offline.syncGrant(force: true, manual: true),
            ),
          ),
        ),
      ),
    );
  }

  void _openAlerts() {
    final language = _pushLanguage();
    unawaited(
      Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (_) => NotificationsPage(
            create: () => NotificationsController(
              api: NotificationsApi(_session.api),
              push: widget.push,
              locale: language,
            ),
          ),
        ),
      ),
    );
  }

  void _openPresence() {
    unawaited(
      Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (_) => PresenceScreen(controller: _presence),
        ),
      ),
    );
  }

  bool _wasOfflineBoot = false;

  void _onSession() {
    // The server answered after an offline boot: same user, so continue seamlessly; the
    // offline controller flushes the outbox and the inbox reloads.
    if (_wasOfflineBoot && !_session.offlineBoot) {
      _wasOfflineBoot = false;
      if (_session.status == SessionStatus.ready) {
        unawaited(_presence.start());
        unawaited(_deviceSync.refresh());
        unawaited(_offline.resumeAfterSessionConfirmed());
        // On an environment switch the old inbox is replaced: it must not load (or cache)
        // anything of the new environment.
        if (_session.environment?.uuid == _environmentUuid) {
          unawaited(_inbox.resumeAfterConfirmation());
        }
        final pending = _session.takeDeepLink();
        if (pending != null) {
          if (_session.environment?.uuid != _environmentUuid) {
            // The confirmation switches environment: the new inbox opens it (below).
            _pendingLink = pending;
          } else {
            unawaited(_inbox.openByUuid(pending.conversationUuid));
          }
        }
      }
    }
    final environment = _session.environment;
    if (environment == null || environment.uuid == _environmentUuid) return;
    final previous = _inbox;
    final previousOffline = _offline;
    final previousPresence = _presence;
    // Stop the old offline controller first: timers, listeners and any further send.
    previousOffline.halt();
    previous.removeListener(_syncBadge);
    setState(() {
      _presence = _createPresence();
      _environmentUuid = environment.uuid;
      _badge = -1;
      _offline = _createOffline(environment.uuid);
      _inbox = _createInbox();
      _inbox.addListener(_syncBadge);
      if (_bridge != null) _listenAssignments();
    });
    final link = _pendingLink;
    _pendingLink = null;
    if (link != null) unawaited(_inbox.openByUuid(link.conversationUuid));
    // The old page is gone after this frame: only then is its controller released.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      previous.dispose();
      previousOffline.dispose();
      previousPresence.dispose();
    });
  }

  /// The unread summary is the app badge (`navigator.setAppBadge` where the browser has it).
  void _syncBadge() {
    final unread = _inbox.unread;
    if (_inbox.unreadLoaded) {
      _bridge?.sendUnread(
        assignedUnread: unread.assignedUnread,
        unassignedOpen: unread.unassignedOpen,
        assignedOpen: unread.assignedOpen,
      );
    }
    final count = unread.assignedUnread;
    if (count == _badge) return;
    _badge = count;
    browser.setAppBadge(count);
  }

  @override
  Widget build(BuildContext context) {
    final bridge = _bridge;
    return EmbedScope(
      bridge: bridge,
      child: Scaffold(
        appBar: AppBar(
          // Embedded in the App dock: a compact header (no logo, smaller bar).
          toolbarHeight: bridge == null ? null : 48,
          titleSpacing: 12,
          title: _Title(session: _session, compact: bridge != null),
          actions: [
            ListenableBuilder(
              listenable: _offline,
              builder: (context, _) => PresenceChip(
                key: ValueKey('presence-$_environmentUuid'),
                controller: _presence,
                offline: _offline.isOffline,
                onTap: _openPresence,
              ),
            ),
            ListenableBuilder(
              listenable: _inbox,
              builder: (context, _) => _UnreadSummary(controller: _inbox),
            ),
            if (_session.canSwitchEnvironment)
              _EnvironmentMenu(
                key: const Key('environmentMenu'),
                menuKey: _environmentMenu,
                session: _session,
              ),
            if (bridge == null) const InstallAppButton(),
            _AccountMenu(
              session: _session,
              presence: _presence,
              onAlerts: _openAlerts,
              onOfflineDevices: _openOfflineDevices,
              onSignOut: _signOut,
            ),
            const SizedBox(width: 4),
          ],
        ),
        body: SafeArea(
          child: InboxPage(
            key: ValueKey('inbox-$_environmentUuid'),
            controller: _inbox,
            openInApp: widget.openInApp,
          ),
        ),
      ),
    );
  }
}

class _Title extends StatelessWidget {
  const _Title({required this.session, this.compact = false});

  final SessionController session;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    return ValueListenableBuilder<Brand?>(
      valueListenable: appBrand,
      builder: (context, brand, _) {
        final logo = compact ? null : brand?.logoUrl;
        return Row(
          children: [
            if (logo != null) ...[
              Image.network(
                logo,
                height: 28,
                errorBuilder: (_, _, _) => const SizedBox.shrink(),
              ),
              const SizedBox(width: 10),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    brand?.title ?? l.appName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    key: const Key('environmentName'),
                    session.environment?.name ?? '',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall,
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class _UnreadSummary extends StatelessWidget {
  const _UnreadSummary({required this.controller});

  final InboxController controller;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final unread = controller.unread;
    return Tooltip(
      message: l.unreadSummaryTooltip(unread.assignedUnread, unread.unassignedOpen),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Badge(
          key: const Key('unreadSummary'),
          label: Text('${unread.assignedUnread}'),
          isLabelVisible: unread.assignedUnread > 0,
          child: const Icon(Icons.inbox_outlined),
        ),
      ),
    );
  }
}

class _EnvironmentMenu extends StatelessWidget {
  const _EnvironmentMenu({
    super.key,
    required this.session,
    required this.menuKey,
  });

  final SessionController session;
  final GlobalKey<PopupMenuButtonState<EnvironmentAccess>> menuKey;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    return PopupMenuButton<EnvironmentAccess>(
      key: menuKey,
      tooltip: l.environment,
      icon: const Icon(Icons.business_outlined),
      onSelected: session.selectEnvironment,
      itemBuilder: (context) => [
        for (final environment in session.environments)
          CheckedPopupMenuItem<EnvironmentAccess>(
            key: Key('environment-${environment.uuid}'),
            value: environment,
            checked: environment.uuid == session.environment?.uuid,
            child: Text(environment.name),
          ),
      ],
    );
  }
}

class _AccountMenu extends StatelessWidget {
  const _AccountMenu({
    required this.session,
    required this.presence,
    required this.onAlerts,
    required this.onOfflineDevices,
    required this.onSignOut,
  });

  final SessionController session;
  final PresenceController presence;
  final VoidCallback onAlerts;
  final VoidCallback onOfflineDevices;
  final Future<void> Function() onSignOut;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final user = session.user!;
    return PopupMenuButton<String>(
      key: const Key('accountMenu'),
      tooltip: user.displayName,
      onSelected: (value) {
        if (value == 'signout') {
          unawaited(onSignOut());
        } else if (value == 'alerts') {
          onAlerts();
        } else if (value == 'offline_devices') {
          onOfflineDevices();
        } else {
          setAppLocale(value == 'system' ? null : Locale(value));
        }
      },
      itemBuilder: (context) => [
        PopupMenuItem<String>(
          enabled: false,
          child: Text(l.signedInAs(user.displayName)),
        ),
        const PopupMenuDivider(),
        PopupMenuItem<String>(
          key: const Key('alertsMenu'),
          value: 'alerts',
          child: Row(
            children: [
              const Icon(Icons.notifications_outlined, size: 18),
              const SizedBox(width: 8),
              Flexible(child: Text(l.alertsMenu, overflow: TextOverflow.ellipsis)),
            ],
          ),
        ),
        PopupMenuItem<String>(
          key: const Key('offlineDevicesMenu'),
          value: 'offline_devices',
          child: Row(
            children: [
              const Icon(Icons.devices_outlined, size: 18),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  l.offlineDevicesMenu,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
        const PopupMenuDivider(),
        PopupMenuItem<String>(value: 'system', child: Text(l.languageSystem)),
        PopupMenuItem<String>(value: 'pt', child: Text(l.languagePt)),
        PopupMenuItem<String>(value: 'en', child: Text(l.languageEn)),
        PopupMenuItem<String>(value: 'es', child: Text(l.languageEs)),
        const PopupMenuDivider(),
        PopupMenuItem<String>(
          key: const Key('signOut'),
          value: 'signout',
          child: Row(
            children: [
              const Icon(Icons.logout, size: 18),
              const SizedBox(width: 8),
              Flexible(child: Text(l.signOut, overflow: TextOverflow.ellipsis)),
            ],
          ),
        ),
      ],
      child: ListenableBuilder(
        listenable: presence,
        builder: (context, _) => Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
          child: Badge(
            key: const Key('accountPresenceDot'),
            smallSize: 10,
            backgroundColor: presenceColor(presence.status),
            child: CircleAvatar(
              radius: 16,
              child: Text(user.initials, style: const TextStyle(fontSize: 12)),
            ),
          ),
        ),
      ),
    );
  }
}
