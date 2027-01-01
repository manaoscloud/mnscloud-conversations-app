import 'dart:async';

import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import 'conversations_api.dart';
import 'inbox_controller.dart';
import 'models.dart';
import 'presence_widgets.dart';

/// Moments offered by "Snooze": in 1 h, in 3 h, tomorrow 08:00 and next Monday 08:00.
({
  DateTime inOneHour,
  DateTime inThreeHours,
  DateTime tomorrow,
  DateTime nextWeek,
})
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

Future<void> transferTicket(
  BuildContext context,
  InboxController controller,
) async {
  final result = await showDialog<TicketTransferResult>(
    context: context,
    builder: (_) => TicketTransferDialog(
      api: controller.api,
      ticketRevision:
          controller.selected?.supportTicketRevision ??
          controller.selected?.revision,
    ),
  );
  if (result != null) {
    await controller.transferTicket(
      note: result.note,
      team: result.team,
      member: result.member,
    );
  }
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

Future<void> closeConversation(
  BuildContext context,
  InboxController controller,
) async {
  final result = await showDialog<CloseConversationResult>(
    context: context,
    builder: (_) => CloseConversationDialog(
      api: controller.api,
      accountUuid: controller.selected?.accountUuid,
      hasTicket: controller.selected?.supportTicketUuid != null,
    ),
  );
  if (result == null) return;
  await controller.closeConversation(
    reasonUuid: result.reasonUuid,
    note: result.note,
    resolveTicket: result.resolveTicket,
  );
}

class CloseConversationResult {
  const CloseConversationResult({
    this.reasonUuid,
    this.note,
    this.resolveTicket = false,
  });

  final String? reasonUuid;
  final String? note;
  final bool resolveTicket;
}

class CloseConversationDialog extends StatefulWidget {
  const CloseConversationDialog({
    super.key,
    required this.api,
    this.accountUuid,
    this.hasTicket = false,
  });

  final ConversationsApi api;
  final String? accountUuid;
  final bool hasTicket;

  @override
  State<CloseConversationDialog> createState() =>
      _CloseConversationDialogState();
}

class _CloseConversationDialogState extends State<CloseConversationDialog> {
  final _note = TextEditingController();
  List<ConversationCloseReason> _reasons = const [];
  String? _reasonUuid;
  bool _resolveTicket = false;

  @override
  void initState() {
    super.initState();
    unawaited(_loadReasons());
  }

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _loadReasons() async {
    try {
      final reasons = await widget.api.closeReasons(
        accountUuid: widget.accountUuid,
      );
      if (mounted) setState(() => _reasons = reasons);
    } on Object {
      // A close without a reason remains valid for older tenants/API versions.
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    return AlertDialog(
      key: const Key('closeDialog'),
      title: Text(l.actionClose),
      content: SizedBox(
        width: 380,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            DropdownButtonFormField<String>(
              key: const Key('closeReason'),
              initialValue: _reasonUuid,
              decoration: InputDecoration(labelText: _closeReasonLabel(l)),
              items: [
                for (final reason in _reasons)
                  DropdownMenuItem(
                    value: reason.uuid,
                    child: Text(reason.name),
                  ),
              ],
              onChanged: (value) => setState(() => _reasonUuid = value),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('closeNote'),
              controller: _note,
              maxLength: 500,
              minLines: 2,
              maxLines: 4,
              decoration: InputDecoration(labelText: _closeNoteLabel(l)),
            ),
            if (widget.hasTicket)
              CheckboxListTile(
                key: const Key('resolveTicket'),
                contentPadding: EdgeInsets.zero,
                value: _resolveTicket,
                onChanged: (value) =>
                    setState(() => _resolveTicket = value ?? false),
                title: Text(_resolveTicketLabel(l)),
                controlAffinity: ListTileControlAffinity.leading,
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l.cancel),
        ),
        FilledButton(
          key: const Key('confirmClose'),
          onPressed: () => Navigator.of(context).pop(
            CloseConversationResult(
              reasonUuid: _reasonUuid,
              note: _note.text.trim().isEmpty ? null : _note.text.trim(),
              resolveTicket: _resolveTicket,
            ),
          ),
          child: Text(l.actionClose),
        ),
      ],
    );
  }
}

String _closeReasonLabel(AppLocalizations l) => switch (l.localeName) {
  'en' => 'Reason',
  'es' => 'Motivo',
  _ => 'Motivo',
};

String _closeNoteLabel(AppLocalizations l) => switch (l.localeName) {
  'en' => 'Note (optional)',
  'es' => 'Nota (opcional)',
  _ => 'Nota (opcional)',
};

String _resolveTicketLabel(AppLocalizations l) => switch (l.localeName) {
  'en' => 'Also resolve the ticket',
  'es' => 'Resolver también el ticket',
  _ => 'Resolver também o chamado',
};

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
    Navigator.of(context)
        .pop(DateTime(date.year, date.month, date.day, time.hour, time.minute));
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
            option(
              const Key('snooze-tomorrow'),
              l.snoozeTomorrow,
              presets.tomorrow,
            ),
            option(
              const Key('snooze-week'),
              l.snoozeNextWeek,
              presets.nextWeek,
            ),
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

class TicketTransferResult {
  const TicketTransferResult({required this.note, this.team, this.member});

  final String note;
  final Assignee? team;
  final Assignee? member;
}

class TicketTransferDialog extends StatefulWidget {
  const TicketTransferDialog({
    super.key,
    required this.api,
    this.ticketRevision,
  });

  final ConversationsApi api;
  final int? ticketRevision;

  @override
  State<TicketTransferDialog> createState() => _TicketTransferDialogState();
}

class _TicketTransferDialogState extends State<TicketTransferDialog> {
  final _note = TextEditingController();
  List<Assignee> _teams = const [];
  List<Assignee> _members = const [];
  Assignee? _team;
  Assignee? _member;
  String? _error;
  bool _loading = true;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final values = await Future.wait([
        widget.api.teams(),
        widget.api.members(),
      ]);
      if (mounted) {
        setState(() {
          _teams = values[0];
          _members = values[1];
          _loading = false;
        });
      }
    } on Object {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _submit() {
    if (_submitting) return;
    if (_note.text.trim().isEmpty) {
      setState(() => _error = AppLocalizations.of(context)!.requiredNoteError);
      return;
    }
    if (_team == null && _member == null) return;
    _submitting = true;
    Navigator.of(context).pop(
      TicketTransferResult(
        note: _note.text.trim(),
        team: _team,
        member: _member,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    return AlertDialog(
      key: const Key('ticketTransferDialog'),
      title: Text(l.ticketTransferTitle),
      content: SizedBox(
        width: 400,
        child: _loading
            ? const SizedBox(
                height: 180,
                child: Center(child: CircularProgressIndicator()),
              )
            : Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DropdownButtonFormField<Assignee>(
                    key: const Key('ticketTransferTeam'),
                    initialValue: _team,
                    decoration: InputDecoration(labelText: l.destinationTeam),
                    items: [
                      for (final value in _teams)
                        DropdownMenuItem(value: value, child: Text(value.name)),
                    ],
                    onChanged: (value) => setState(() => _team = value),
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<Assignee>(
                    key: const Key('ticketTransferMember'),
                    initialValue: _member,
                    decoration: InputDecoration(labelText: l.optionalAttendant),
                    items: [
                      for (final value in _members)
                        DropdownMenuItem(value: value, child: Text(value.name)),
                    ],
                    onChanged: (value) => setState(() => _member = value),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    key: const Key('ticketTransferNote'),
                    controller: _note,
                    minLines: 2,
                    maxLines: 4,
                    maxLength: 2000,
                    decoration: InputDecoration(
                      labelText: l.requiredNote,
                      errorText: _error,
                    ),
                    onChanged: (_) {
                      if (_error != null) setState(() => _error = null);
                    },
                  ),
                ],
              ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l.cancel),
        ),
        FilledButton(
          key: const Key('confirmTicketTransfer'),
          onPressed: _submit,
          child: Text(l.transferTicket),
        ),
      ],
    );
  }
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
      final team = await widget.api.teamPresence(
        accountUuid: widget.accountUuid,
      );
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
    _debounce = Timer(
      const Duration(milliseconds: 300),
      () => unawaited(_load()),
    );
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
