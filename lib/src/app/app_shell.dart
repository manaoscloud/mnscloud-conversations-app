import 'dart:async';

import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../auth/session.dart';
import '../brand/brand.dart';
import '../conversations/conversations_api.dart';
import '../conversations/inbox_controller.dart';
import '../conversations/inbox_page.dart';
import '../core/browser.dart' as browser;
import '../pwa/install_app_button.dart';
import 'app_locale.dart';

/// Chooses what the user sees: the session check, the redirect to the App sign-in, an error with
/// retry, or the workspace.
class SessionGate extends StatelessWidget {
  const SessionGate({super.key, required this.session, this.realtime = true});

  final SessionController session;

  /// Long-poll on (false in tests that do not need it).
  final bool realtime;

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
            return AppShell(session: session, realtime: realtime);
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
  });

  final SessionController session;
  final bool realtime;
  final void Function(String path)? openInApp;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  late InboxController _inbox;
  late String _environmentUuid;
  int _badge = -1;

  SessionController get _session => widget.session;

  InboxController _createInbox() => InboxController(
    api: ConversationsApi(_session.api),
    me: _session.user!,
    company: _session.environment?.name,
    realtime: widget.realtime,
  );

  @override
  void initState() {
    super.initState();
    _environmentUuid = _session.environment!.uuid;
    _inbox = _createInbox();
    _inbox.addListener(_syncBadge);
    _session.addListener(_onSession);
  }

  @override
  void dispose() {
    _session.removeListener(_onSession);
    _inbox.removeListener(_syncBadge);
    _inbox.dispose();
    browser.setAppBadge(0);
    super.dispose();
  }

  void _onSession() {
    final environment = _session.environment;
    if (environment == null || environment.uuid == _environmentUuid) return;
    final previous = _inbox;
    previous.removeListener(_syncBadge);
    setState(() {
      _environmentUuid = environment.uuid;
      _badge = -1;
      _inbox = _createInbox();
      _inbox.addListener(_syncBadge);
    });
    // The old page is gone after this frame: only then is its controller released.
    WidgetsBinding.instance.addPostFrameCallback((_) => previous.dispose());
  }

  /// The unread summary is the app badge (`navigator.setAppBadge` where the browser has it).
  void _syncBadge() {
    final count = _inbox.unread.assignedUnread;
    if (count == _badge) return;
    _badge = count;
    browser.setAppBadge(count);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 12,
        title: _Title(session: _session),
        actions: [
          ListenableBuilder(
            listenable: _inbox,
            builder: (context, _) => _UnreadSummary(controller: _inbox),
          ),
          if (_session.canSwitchEnvironment)
            _EnvironmentMenu(session: _session),
          const InstallAppButton(),
          _AccountMenu(session: _session),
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
    );
  }
}

class _Title extends StatelessWidget {
  const _Title({required this.session});

  final SessionController session;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    return ValueListenableBuilder<Brand?>(
      valueListenable: appBrand,
      builder: (context, brand, _) {
        final logo = brand?.logoUrl;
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
  const _EnvironmentMenu({required this.session});

  final SessionController session;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    return PopupMenuButton<EnvironmentAccess>(
      key: const Key('environmentMenu'),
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
  const _AccountMenu({required this.session});

  final SessionController session;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final user = session.user!;
    return PopupMenuButton<String>(
      key: const Key('accountMenu'),
      tooltip: user.displayName,
      onSelected: (value) {
        if (value == 'signout') {
          unawaited(session.signOut());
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
              Text(l.signOut),
            ],
          ),
        ),
      ],
      // Presence arrives in a later phase: only a quiet, non-interactive dot for now.
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
        child: Badge(
          smallSize: 10,
          backgroundColor: Colors.grey,
          child: CircleAvatar(
            radius: 16,
            child: Text(user.initials, style: const TextStyle(fontSize: 12)),
          ),
        ),
      ),
    );
  }
}
