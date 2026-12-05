import 'dart:async';

import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import 'notifications_api.dart';
import 'notifications_controller.dart';

/// "Alertas": notification onboarding for this browser, my devices and what to be notified about.
class NotificationsPage extends StatefulWidget {
  const NotificationsPage({super.key, required this.create});

  /// Builds the controller (owned and disposed by this page).
  final NotificationsController Function() create;

  @override
  State<NotificationsPage> createState() => _NotificationsPageState();
}

class _NotificationsPageState extends State<NotificationsPage> {
  late final NotificationsController _controller = widget.create();

  @override
  void initState() {
    super.initState();
    unawaited(_controller.load());
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    return Scaffold(
      appBar: AppBar(title: Text(l.alertsTitle)),
      body: SafeArea(
        child: ListenableBuilder(
          listenable: _controller,
          builder: (context, _) => Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: ListView(
                key: const Key('notificationsList'),
                padding: const EdgeInsets.all(16),
                children: [
                  if (_controller.problem != null)
                    _ProblemBanner(problem: _controller.problem!),
                  _StatusCard(controller: _controller),
                  const SizedBox(height: 16),
                  _DevicesSection(controller: _controller),
                  const SizedBox(height: 16),
                  _PreferencesSection(controller: _controller),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

String problemText(AppLocalizations l, NotificationProblem problem) =>
    switch (problem) {
      NotificationProblem.loadFailed => l.notifProblemLoad,
      NotificationProblem.enableFailed => l.notifProblemEnable,
      NotificationProblem.disableFailed => l.notifProblemDisable,
      NotificationProblem.revokeFailed => l.notifProblemRevoke,
      NotificationProblem.preferencesFailed => l.notifProblemPreferences,
      NotificationProblem.deviceRevokedByAdmin => l.notifProblemRevokedByAdmin,
      NotificationProblem.deviceLimit => l.notifProblemDeviceLimit,
    };

class _ProblemBanner extends StatelessWidget {
  const _ProblemBanner({required this.problem});

  final NotificationProblem problem;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    return Card(
      key: const Key('notificationsProblem'),
      color: scheme.errorContainer,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Text(
          problemText(l, problem),
          style: TextStyle(color: scheme.onErrorContainer),
        ),
      ),
    );
  }
}

class _StatusCard extends StatelessWidget {
  const _StatusCard({required this.controller});

  final NotificationsController controller;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final status = controller.status;
    final (icon, message) = switch (status) {
      NotificationStatus.loading => (
        Icons.notifications_none,
        l.checkingSession,
      ),
      NotificationStatus.unsupported => (
        Icons.notifications_off_outlined,
        l.notifStatusUnsupported,
      ),
      NotificationStatus.needsInstall => (
        Icons.ios_share,
        l.notifStatusNeedsInstall,
      ),
      NotificationStatus.denied => (
        Icons.block,
        l.notifStatusDenied,
      ),
      NotificationStatus.off => (
        Icons.notifications_off_outlined,
        l.notifStatusOff,
      ),
      NotificationStatus.enabling => (
        Icons.notifications_none,
        l.notifStatusEnabling,
      ),
      NotificationStatus.active => (
        Icons.notifications_active,
        l.notifStatusActive,
      ),
    };
    final Widget? action = switch (status) {
      NotificationStatus.off => FilledButton.icon(
        key: const Key('notifEnable'),
        icon: const Icon(Icons.notifications_active_outlined),
        label: Text(l.notifEnable),
        onPressed: () => unawaited(controller.enable()),
      ),
      NotificationStatus.active => OutlinedButton.icon(
        key: const Key('notifDisable'),
        icon: const Icon(Icons.notifications_off_outlined),
        label: Text(l.notifDisable),
        onPressed: () => unawaited(controller.disable()),
      ),
      NotificationStatus.denied || NotificationStatus.needsInstall =>
        OutlinedButton(
          key: const Key('notifRecheck'),
          onPressed: () => unawaited(controller.load()),
          child: Text(l.notifRecheck),
        ),
      _ => null,
    };
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(icon),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(message, key: const Key('notificationsStatus')),
                ),
              ],
            ),
            if (status == NotificationStatus.loading ||
                status == NotificationStatus.enabling) ...[
              const SizedBox(height: 12),
              const LinearProgressIndicator(),
            ],
            if (action != null) ...[const SizedBox(height: 12), action],
          ],
        ),
      ),
    );
  }
}

class _DevicesSection extends StatelessWidget {
  const _DevicesSection({required this.controller});

  final NotificationsController controller;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final material = MaterialLocalizations.of(context);
    final devices = controller.devices;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l.notifDevices, style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 4),
        if (devices.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text(l.notifNoDevices, key: const Key('noDevices')),
          ),
        for (final device in devices)
          ListTile(
            key: Key('device-${device.uuid}'),
            contentPadding: EdgeInsets.zero,
            leading: Icon(_platformIcon(device.platform)),
            title: Text(
              device.uuid == controller.currentDeviceUuid
                  ? '${device.label} · ${l.notifThisDevice}'
                  : device.label,
            ),
            subtitle: device.lastSeenAt == null
                ? null
                : Text(
                    l.notifLastSeen(
                      material.formatShortDate(device.lastSeenAt!),
                    ),
                  ),
            trailing: IconButton(
              key: Key('revoke-${device.uuid}'),
              tooltip: l.notifRevoke,
              icon: const Icon(Icons.delete_outline),
              onPressed: () => unawaited(controller.revoke(device)),
            ),
          ),
      ],
    );
  }

  IconData _platformIcon(String platform) => switch (platform) {
    'android' || 'ios' => Icons.smartphone,
    _ => Icons.computer,
  };
}

class _PreferencesSection extends StatelessWidget {
  const _PreferencesSection({required this.controller});

  final NotificationsController controller;

  Future<void> _pickTime(
    BuildContext context,
    QuietTime? current,
    NotificationPreferences Function(
      NotificationPreferences preferences,
      QuietTime time,
    )
    apply,
  ) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(
        hour: current?.hour ?? 22,
        minute: current?.minute ?? 0,
      ),
    );
    if (picked == null) return;
    final time = QuietTime(picked.hour, picked.minute);
    unawaited(controller.updatePreferences((p) => apply(p, time)));
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final preferences = controller.preferences;
    if (preferences == null) return const SizedBox.shrink();
    final busy = controller.savingPreferences;
    Widget toggle(
      String key,
      String title,
      bool value,
      NotificationPreferences Function(NotificationPreferences, bool) apply, {
      String? subtitle,
    }) => SwitchListTile(
      key: Key(key),
      contentPadding: EdgeInsets.zero,
      title: Text(title),
      subtitle: subtitle == null ? null : Text(subtitle),
      value: value,
      onChanged: busy || key == 'prefMentions'
          ? null
          : (next) => unawaited(
              controller.updatePreferences((p) => apply(p, next)),
            ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l.notifPreferences,
          style: Theme.of(context).textTheme.titleMedium,
        ),
        toggle(
          'prefAssigned',
          l.notifPrefAssigned,
          preferences.assigned,
          (p, v) => p.copyWith(assigned: v),
        ),
        // Mentions arrive with a later phase: shown, never changeable.
        toggle(
          'prefMentions',
          l.notifPrefMentions,
          preferences.mentions,
          (p, v) => p.copyWith(mentions: v),
          subtitle: l.notifSoon,
        ),
        toggle(
          'prefTransfers',
          l.notifPrefTransfers,
          preferences.transfers,
          (p, v) => p.copyWith(transfers: v),
        ),
        toggle(
          'prefTeamQueue',
          l.notifPrefTeamQueue,
          preferences.teamQueue,
          (p, v) => p.copyWith(teamQueue: v),
        ),
        toggle(
          'prefQuiet',
          l.notifQuietHours,
          preferences.quietEnabled,
          (p, v) => v
              ? p.copyWith(
                  quietStart: const QuietTime(22, 0),
                  quietEnd: const QuietTime(7, 0),
                )
              : p.copyWith(clearQuiet: true),
        ),
        if (preferences.quietEnabled)
          Row(
            children: [
              Expanded(
                child: ListTile(
                  key: const Key('quietStart'),
                  contentPadding: EdgeInsets.zero,
                  title: Text(l.notifQuietStart),
                  subtitle: Text(preferences.quietStart!.text),
                  onTap: busy
                      ? null
                      : () => unawaited(
                          _pickTime(
                            context,
                            preferences.quietStart,
                            (p, t) => p.copyWith(quietStart: t),
                          ),
                        ),
                ),
              ),
              Expanded(
                child: ListTile(
                  key: const Key('quietEnd'),
                  contentPadding: EdgeInsets.zero,
                  title: Text(l.notifQuietEnd),
                  subtitle: Text(preferences.quietEnd!.text),
                  onTap: busy
                      ? null
                      : () => unawaited(
                          _pickTime(
                            context,
                            preferences.quietEnd,
                            (p, t) => p.copyWith(quietEnd: t),
                          ),
                        ),
                ),
              ),
            ],
          ),
        if (preferences.quietEnabled)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: DropdownButtonFormField<String>(
              key: const Key('quietTimeZone'),
              isExpanded: true,
              decoration: InputDecoration(labelText: l.notifTimeZone),
              initialValue: notificationTimeZones.contains(preferences.timeZone)
                  ? preferences.timeZone
                  : defaultNotificationTimeZone,
              items: [
                for (final zone in notificationTimeZones)
                  DropdownMenuItem(value: zone, child: Text(zone)),
              ],
              onChanged: busy
                  ? null
                  : (zone) {
                      if (zone == null) return;
                      unawaited(
                        controller.updatePreferences(
                          (p) => p.copyWith(timeZone: zone),
                        ),
                      );
                    },
            ),
          ),
      ],
    );
  }
}
