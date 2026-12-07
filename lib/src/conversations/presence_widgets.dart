import 'dart:async';

import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import 'inbox_controller.dart';
import 'models.dart';
import 'presence_controller.dart';

Color presenceColor(PresenceStatus status) => switch (status) {
  PresenceStatus.available => const Color(0xFF16A34A),
  PresenceStatus.busy => const Color(0xFFDC2626),
  PresenceStatus.away => const Color(0xFFD97706),
  PresenceStatus.offline => const Color(0xFF9CA3AF),
};

String presenceLabel(AppLocalizations l, PresenceStatus status) =>
    switch (status) {
      PresenceStatus.available => l.presenceAvailable,
      PresenceStatus.busy => l.presenceBusy,
      PresenceStatus.away => l.presenceAway,
      PresenceStatus.offline => l.presenceOffline,
    };

/// `m:ss` of the time left until [expiresAt] (never negative).
String offerCountdown(DateTime expiresAt, DateTime now) {
  final left = expiresAt.difference(now);
  final seconds = left.isNegative ? 0 : left.inSeconds;
  final rest = (seconds % 60).toString().padLeft(2, '0');
  return '${seconds ~/ 60}:$rest';
}

/// The moment of the next occurrence of [time] (today, or tomorrow when it already passed), local.
DateTime shiftEndFor(TimeOfDay time, DateTime now) {
  final today = DateTime(now.year, now.month, now.day, time.hour, time.minute);
  return today.isAfter(now)
      ? today
      : DateTime(now.year, now.month, now.day + 1, time.hour, time.minute);
}

class PresenceDot extends StatelessWidget {
  const PresenceDot({super.key, required this.status, this.size = 10});

  final PresenceStatus status;
  final double size;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    return Semantics(
      label: l.presenceDotLabel(presenceLabel(l, status)),
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: presenceColor(status),
          shape: BoxShape.circle,
        ),
      ),
    );
  }
}

/// Header chip with the attendant's own status; tapping it opens the status screen.
class PresenceChip extends StatelessWidget {
  const PresenceChip({
    super.key,
    required this.controller,
    required this.onTap,
    this.offline = false,
  });

  final PresenceController controller;
  final VoidCallback onTap;
  final bool offline;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final narrow = MediaQuery.sizeOf(context).width < 480;
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final status = controller.status;
        final label = presenceLabel(l, status);
        return Tooltip(
          message: offline
              ? l.offlineActionDisabled
              : l.presenceStatusChip(label),
          child: Opacity(
            opacity: offline ? 0.5 : 1,
            child: InkWell(
              key: const Key('presenceChip'),
              borderRadius: BorderRadius.circular(16),
              onTap: offline ? null : onTap,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    PresenceDot(status: status, size: 12),
                    if (!narrow) ...[
                      const SizedBox(width: 6),
                      Text(
                        label,
                        key: const Key('presenceChipLabel'),
                        style: Theme.of(context).textTheme.labelMedium,
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// "Aguardando aceite · 1:45" with the "Aceitar" button, for a conversation offered to me.
/// Renders nothing when there is no pending offer for the signed-in user.
class OfferBanner extends StatefulWidget {
  const OfferBanner({
    super.key,
    required this.conversation,
    required this.controller,
    this.now,
  });

  final ConversationItem conversation;
  final InboxController controller;

  /// Clock (tests).
  final DateTime Function()? now;

  @override
  State<OfferBanner> createState() => _OfferBannerState();
}

class _OfferBannerState extends State<OfferBanner> {
  Timer? _timer;
  DateTime? _firstRefreshAt;
  bool _secondRefreshDone = false;

  /// The server sweep of expired offers runs every 15 s; one more refresh after it.
  static const _sweepDelay = Duration(seconds: 20);

  DateTime _now() => (widget.now ?? DateTime.now)();

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      final expires = widget.conversation.offerExpiresAt;
      if (!mounted) return;
      if (expires != null && !_now().isBefore(expires)) {
        final now = _now();
        if (_firstRefreshAt == null) {
          // The offer ran out: refresh now, and once more after the server sweep.
          _firstRefreshAt = now;
          unawaited(widget.controller.loadList(silent: true));
        } else if (!_secondRefreshDone &&
            now.difference(_firstRefreshAt!) >= _sweepDelay) {
          _secondRefreshDone = true;
          unawaited(widget.controller.loadList(silent: true));
        }
      }
      setState(() {});
    });
  }

  @override
  void didUpdateWidget(OfferBanner old) {
    super.didUpdateWidget(old);
    // A reused State must not carry the expiry bookkeeping of another offer.
    if (old.conversation.uuid != widget.conversation.uuid ||
        old.conversation.offerExpiresAt != widget.conversation.offerExpiresAt) {
      _firstRefreshAt = null;
      _secondRefreshDone = false;
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final expires = widget.conversation.offerExpiresAt;
    if (expires == null ||
        widget.conversation.assignedUserUuid != widget.controller.me.uuid) {
      return const SizedBox.shrink();
    }
    final l = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final uuid = widget.conversation.uuid;
    final expired = !_now().isBefore(expires);
    return Container(
      key: Key('offer-$uuid'),
      padding: const EdgeInsets.only(left: 8),
      decoration: BoxDecoration(
        color: scheme.tertiaryContainer,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.hourglass_top,
            size: 14,
            color: scheme.onTertiaryContainer,
          ),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              expired
                  ? l.offerExpired
                  : l.offerWaiting(offerCountdown(expires, _now())),
              key: Key('offerTime-$uuid'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: scheme.onTertiaryContainer,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          if (!expired)
            Tooltip(
              message: widget.controller.isOffline
                  ? l.offlineActionDisabled
                  : '',
              child: TextButton(
                key: Key('offerAccept-$uuid'),
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  minimumSize: const Size(0, 32),
                ),
                onPressed: widget.controller.isOffline
                    ? null
                    : () => unawaited(
                        widget.controller.accept(widget.conversation),
                      ),
                child: Text(l.offerAccept),
              ),
            ),
        ],
      ),
    );
  }
}

/// "Status e preferências": status buttons, mobile duty, capacity and shift end.
class PresenceScreen extends StatefulWidget {
  const PresenceScreen({super.key, required this.controller, this.now});

  final PresenceController controller;

  /// Clock (tests).
  final DateTime Function()? now;

  @override
  State<PresenceScreen> createState() => _PresenceScreenState();
}

class _PresenceScreenState extends State<PresenceScreen> {
  PresenceController get _c => widget.controller;

  Future<void> _pickShift() async {
    final current = _c.presence.shiftEndsAt?.toLocal();
    final time = await showTimePicker(
      context: context,
      initialTime: current != null
          ? TimeOfDay(hour: current.hour, minute: current.minute)
          : const TimeOfDay(hour: 18, minute: 0),
    );
    if (time == null) return;
    await _c.save(
      shiftEndsAt: shiftEndFor(time, (widget.now ?? DateTime.now)()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l.presenceTitle)),
      body: ListenableBuilder(
        listenable: _c,
        builder: (context, _) {
          if (!_c.loaded) {
            return Center(
              child: _c.failed
                  ? Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(l.presenceLoadFailed),
                        const SizedBox(height: 8),
                        OutlinedButton(
                          key: const Key('presenceRetry'),
                          onPressed: () => unawaited(_c.load()),
                          child: Text(l.retry),
                        ),
                      ],
                    )
                  : const CircularProgressIndicator(),
            );
          }
          final p = _c.presence;
          final rawShift = p.shiftEndsAt;
          final shift =
              rawShift != null &&
                  rawShift.isAfter((widget.now ?? DateTime.now)())
              ? rawShift.toLocal()
              : null;
          final media = MaterialLocalizations.of(context);
          return Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  if (_c.failed)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Text(
                        l.presenceSaveFailed,
                        key: const Key('presenceError'),
                        style: TextStyle(color: theme.colorScheme.error),
                      ),
                    ),
                  Text(
                    l.presenceStatusSection,
                    style: theme.textTheme.titleSmall,
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final status in PresenceStatus.values)
                        ChoiceChip(
                          key: Key('presence-status-${status.name}'),
                          avatar: PresenceDot(status: status),
                          label: Text(presenceLabel(l, status)),
                          selected: p.status == status,
                          onSelected: _c.saving
                              ? null
                              : (_) => unawaited(_c.save(status: status)),
                        ),
                    ],
                  ),
                  const Divider(height: 32),
                  SwitchListTile(
                    key: const Key('mobileDutyToggle'),
                    contentPadding: EdgeInsets.zero,
                    title: Text(l.mobileDuty),
                    subtitle: Text(l.mobileDutyHelp),
                    value: p.mobileDuty,
                    onChanged: _c.saving
                        ? null
                        : (value) => unawaited(_c.save(mobileDuty: value)),
                  ),
                  const Divider(height: 32),
                  Text(l.capacityLabel, style: theme.textTheme.titleSmall),
                  const SizedBox(height: 4),
                  Text(
                    l.capacityHelp(p.openAssigned),
                    style: theme.textTheme.bodySmall,
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      IconButton.outlined(
                        key: const Key('capacityMinus'),
                        tooltip: l.capacityDecrease,
                        icon: const Icon(Icons.remove),
                        onPressed: _c.saving || p.capacity <= 1
                            ? null
                            : () =>
                                  unawaited(_c.save(capacity: p.capacity - 1)),
                      ),
                      SizedBox(
                        width: 56,
                        child: Text(
                          '${p.capacity}',
                          key: const Key('capacityValue'),
                          textAlign: TextAlign.center,
                          style: theme.textTheme.titleLarge,
                        ),
                      ),
                      IconButton.outlined(
                        key: const Key('capacityPlus'),
                        tooltip: l.capacityIncrease,
                        icon: const Icon(Icons.add),
                        onPressed: _c.saving || p.capacity >= 50
                            ? null
                            : () =>
                                  unawaited(_c.save(capacity: p.capacity + 1)),
                      ),
                    ],
                  ),
                  const Divider(height: 32),
                  Text(l.shiftEnds, style: theme.textTheme.titleSmall),
                  const SizedBox(height: 4),
                  Text(l.shiftEndsHelp, style: theme.textTheme.bodySmall),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        shift == null
                            ? l.shiftNone
                            : media.formatTimeOfDay(
                                TimeOfDay(
                                  hour: shift.hour,
                                  minute: shift.minute,
                                ),
                                alwaysUse24HourFormat: true,
                              ),
                        key: const Key('shiftValue'),
                        style: theme.textTheme.titleMedium,
                      ),
                      OutlinedButton.icon(
                        key: const Key('shiftPick'),
                        icon: const Icon(Icons.schedule, size: 18),
                        label: Text(l.shiftPick),
                        onPressed: _c.saving
                            ? null
                            : () => unawaited(_pickShift()),
                      ),
                      if (shift != null)
                        TextButton(
                          key: const Key('shiftClear'),
                          onPressed: _c.saving
                              ? null
                              : () => unawaited(_c.save(clearShift: true)),
                          child: Text(l.shiftClear),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
