import 'dart:async';

import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import 'conversations_api.dart';
import 'inbox_controller.dart';
import 'models.dart';
import 'presence_widgets.dart';

/// Moments offered by "Snooze": in 1 h, in 3 h, tomorrow 08:00 and next Monday 08:00.
({DateTime inOneHour, DateTime inThreeHours, DateTime tomorrow, DateTime nextWeek})
snoozePresets(DateTime now) {
  final tomorrow = DateTime(now.year, now.month, now.day + 1, 8);
  final daysToMonday = (DateTime.monday - now.weekday + 7) % 7;
  final nextMonday = DateTime(
    now.year,
    now.month,
    now.day + (daysToMonday == 0 ? 7 : daysToMonday),
    8,
  );
  return (
    inOneHour: now.add(const Duration(hours: 1)),
    inThreeHours: now.add(const Duration(hours: 3)),
    tomorrow: tomorrow,
    nextWeek: nextMonday,
  );
}

/// Asks who gets the conversation (a member or a support team) and transfers it.
Future<void> transferConversation(
  BuildContext context,
  InboxController controller,
) async {
  final target = await showDialog<Assignee>(
    context: context,
    builder: (_) => TransferDialog(
      api: controller.api,
      accountUuid: controller.selected?.accountUuid,
    ),
  );
  if (target != null) await controller.transfer(target);
}

/// Asks until when and snoozes the conversation.
Future<void> snoozeConversation(
  BuildContext context,
  InboxController controller,
) async {
  final until = await showDialog<DateTime>(
    context: context,
    builder: (_) => const SnoozeDialog(),
  );
  if (until != null) await controller.snooze(until);
}

class SnoozeDialog extends StatelessWidget {
  const SnoozeDialog({super.key, this.now});

  /// Fixed clock for tests.
  final DateTime? now;

  Future<void> _pick(BuildContext context) async {
    final base = now ?? DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: base,
      firstDate: base,
      lastDate: base.add(const Duration(days: 365)),
    );
    if (date == null || !context.mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: const TimeOfDay(hour: 8, minute: 0),
    );
    if (time == null || !context.mounted) return;
    Navigator.of(
      context,
    ).pop(DateTime(date.year, date.month, date.day, time.hour, time.minute));
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final presets = snoozePresets(now ?? DateTime.now());
    Widget option(Key key, String label, DateTime value) => ListTile(
      key: key,
      leading: const Icon(Icons.schedule),
      title: Text(label),
      onTap: () => Navigator.of(context).pop(value),
    );
    return AlertDialog(
      title: Text(l.snoozeTitle),
      contentPadding: const EdgeInsets.symmetric(vertical: 8),
      content: SizedBox(
        width: 360,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            option(const Key('snooze-1h'), l.snooze1h, presets.inOneHour),
            option(const Key('snooze-3h'), l.snooze3h, presets.inThreeHours),
            option(const Key('snooze-tomorrow'), l.snoozeTomorrow, presets.tomorrow),
            option(const Key('snooze-week'), l.snoozeNextWeek, presets.nextWeek),
            ListTile(
              key: const Key('snooze-pick'),
              leading: const Icon(Icons.edit_calendar),
              title: Text(l.snoozePick),
              onTap: () => unawaited(_pick(context)),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l.cancel),
        ),
      ],
    );
  }
}

class TransferDialog extends StatefulWidget {
  const TransferDialog({super.key, required this.api, this.accountUuid});

  final ConversationsApi api;

  /// Account of the conversation: presence of the members who can reach it.
  final String? accountUuid;

  @override
  State<TransferDialog> createState() => _TransferDialogState();
}

class _TransferDialogState extends State<TransferDialog> {
  final TextEditingController _query = TextEditingController();
  Timer? _debounce;
  List<Assignee> _members = const [];
  List<Assignee> _teams = const [];
  Map<String, PresenceStatus> _presence = const {};
  bool _loading = true;
  int _request = 0;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
    unawaited(_loadPresence());
  }

  Future<void> _loadPresence() async {
    try {
      final team = await widget.api.teamPresence(accountUuid: widget.accountUuid);
      if (!mounted) return;
      setState(() => _presence = {for (final t in team) t.uuid: t.status});
    } on Object {
      // Without presence the list simply shows no dots.
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _query.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final request = ++_request;
    final search = _query.text;
    try {
      final results = await Future.wait([
        widget.api.members(search: search),
        widget.api.teams(search: search),
      ]);
      if (!mounted || request != _request) return;
      setState(() {
        _members = results[0];
        _teams = results[1];
        _loading = false;
      });
    } on Object {
      if (!mounted || request != _request) return;
      setState(() => _loading = false);
    }
  }

  void _onChanged(String _) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), () => unawaited(_load()));
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    Widget section(String title, List<Assignee> items, IconData icon) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: Text(title, style: theme.textTheme.labelLarge),
        ),
        for (final item in items)
          ListTile(
            key: Key('assignee-${item.uuid}'),
            leading: Icon(icon),
            title: Text(item.name),
            trailing: !item.isTeam && _presence.containsKey(item.uuid)
                ? PresenceDot(
                    key: Key('presence-${item.uuid}'),
                    status: _presence[item.uuid]!,
                  )
                : null,
            onTap: () => Navigator.of(context).pop(item),
          ),
      ],
    );
    return AlertDialog(
      title: Text(l.transferTitle),
      contentPadding: EdgeInsets.zero,
      content: SizedBox(
        width: 400,
        height: 420,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: TextField(
                key: const Key('transferSearch'),
                controller: _query,
                onChanged: _onChanged,
                decoration: InputDecoration(
                  hintText: l.transferSearch,
                  prefixIcon: const Icon(Icons.search),
                  isDense: true,
                  border: const OutlineInputBorder(),
                ),
              ),
            ),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : (_members.isEmpty && _teams.isEmpty)
                  ? Center(child: Text(l.noResults))
                  : ListView(
                      children: [
                        if (_members.isNotEmpty)
                          section(l.transferMembers, _members, Icons.person),
                        if (_teams.isNotEmpty)
                          section(l.transferTeams, _teams, Icons.groups),
                      ],
                    ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l.cancel),
        ),
      ],
    );
  }
}
