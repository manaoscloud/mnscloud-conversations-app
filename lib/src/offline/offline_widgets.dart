import 'dart:async';

import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../conversations/inbox_controller.dart';
import '../conversations/presentation.dart';
import 'offline_models.dart';

/// Persistent banner(s) for offline state, stale sync warning, admin disable and grant revocation.
class OfflineStatusBanner extends StatelessWidget {
  const OfflineStatusBanner({super.key, required this.controller});

  final InboxController controller;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final banners = <Widget>[];

    if (controller.offlineOnlyNotice) {
      banners.add(
        _BannerRow(
          key: const Key('offlineOtherTabBanner'),
          icon: Icons.tab_outlined,
          background: scheme.secondaryContainer,
          foreground: scheme.onSecondaryContainer,
          text: l.offlineOtherTabNotice,
        ),
      );
    }

    if (controller.offlineDisabledByAdmin) {
      banners.add(
        _BannerRow(
          key: const Key('offlineDisabledBanner'),
          icon: Icons.cloud_off,
          background: scheme.errorContainer,
          foreground: scheme.onErrorContainer,
          text: l.offlineDisabledByAdmin,
        ),
      );
    } else if (controller.isOffline && controller.isOfflineGrantExpired) {
      banners.add(
        _BannerRow(
          key: const Key('offlineExpiredBanner'),
          icon: Icons.timer_off_outlined,
          background: scheme.errorContainer,
          foreground: scheme.onErrorContainer,
          text: l.offlineGrantExpired,
        ),
      );
    } else if (controller.isOffline) {
      final syncedAt = controller.lastSyncedAt;
      final old = controller.isSyncedDataOld;
      final text = syncedAt == null
          ? l.offlineBannerNoSync
          : l.offlineBannerSynced(_formatSyncTime(syncedAt, includeDate: old));
      banners.add(
        _BannerRow(
          key: const Key('offlineBanner'),
          icon: old ? Icons.warning_amber_rounded : Icons.wifi_off,
          background: old
              ? const Color(0xFFFEF3C7)
              : scheme.secondaryContainer,
          foreground: old
              ? const Color(0xFF92400E)
              : scheme.onSecondaryContainer,
          text: text,
          trailing: old
              ? Container(
                  key: const Key('offlineOldDataBadge'),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFB45309).withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    l.offlineOldData,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: const Color(0xFF92400E),
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                )
              : null,
        ),
      );
    }

    if (controller.grantRevokedNotice) {
      banners.add(
        _BannerRow(
          key: const Key('offlineRevokedBanner'),
          icon: Icons.gpp_maybe_outlined,
          background: scheme.errorContainer,
          foreground: scheme.onErrorContainer,
          text: l.offlineGrantRevokedNotice,
          trailing: IconButton(
            key: const Key('dismissOfflineRevoked'),
            tooltip: l.outboxDismiss,
            visualDensity: VisualDensity.compact,
            icon: Icon(Icons.close, size: 18, color: scheme.onErrorContainer),
            onPressed: controller.dismissGrantRevokedNotice,
          ),
        ),
      );
    }

    if (banners.isEmpty) return const SizedBox.shrink();
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: banners,
    );
  }

  static String _formatSyncTime(DateTime syncedAt, {required bool includeDate}) {
    final local = syncedAt.toLocal();
    String two(int v) => v.toString().padLeft(2, '0');
    final hm = '${two(local.hour)}:${two(local.minute)}';
    if (!includeDate) return hm;
    return '${two(local.day)}/${two(local.month)} $hm';
  }
}

class _BannerRow extends StatelessWidget {
  const _BannerRow({
    super.key,
    required this.icon,
    required this.background,
    required this.foreground,
    required this.text,
    this.trailing,
  });

  final IconData icon;
  final Color background;
  final Color foreground;
  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: background,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Row(
          children: [
            Icon(icon, size: 18, color: foreground),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                text,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: foreground,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            if (trailing != null) ...[const SizedBox(width: 8), trailing!],
          ],
        ),
      ),
    );
  }
}

/// Human-readable label for a local outbox state (distinct from channel delivery receipts).
String outboxStateLabel(AppLocalizations l, OutboxState state) =>
    switch (state) {
      OutboxState.queued => l.outboxQueued,
      OutboxState.sending => l.outboxSending,
      OutboxState.sent => l.outboxSent,
      OutboxState.failed => l.outboxFailed,
      OutboxState.rejected => l.outboxRejected,
    };

/// Human-readable reason for a rejected outbox item.
String outboxRejectionReason(AppLocalizations l, OutboxItem item) =>
    switch (item.lastCode) {
      'CONVERSATION_WINDOW_CLOSED' => l.outboxWindowClosedReason,
      offlineGrantRevokedCode => l.outboxReasonGrantRevoked,
      offlineGrantExpiredCode => l.outboxReasonGrantExpired,
      offlineGrantInvalidCode => l.outboxReasonGrantInvalid,
      authorInvalidCode || 'HTTP_403' => l.outboxReasonForbidden,
      'HTTP_404' => l.outboxReasonNotFound,
      _ => (item.lastMessage != null && item.lastMessage!.trim().isNotEmpty)
          ? item.lastMessage!.trim()
          : l.outboxReasonGeneric,
    };

/// One locally queued/sending/sent/failed/rejected message bubble rendered in the thread,
/// separate from server channel delivery receipts.
class OutboxMessageBubble extends StatelessWidget {
  const OutboxMessageBubble({
    super.key,
    required this.item,
    required this.controller,
  });

  final OutboxItem item;
  final InboxController controller;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final note = item.isNote;
    final rejected = item.state == OutboxState.rejected;
    final failed = item.state == OutboxState.failed;
    final background = rejected
        ? scheme.errorContainer.withValues(alpha: 0.7)
        : note
        ? scheme.tertiaryContainer
        : scheme.primaryContainer;
    final foreground = rejected
        ? scheme.onErrorContainer
        : note
        ? scheme.onTertiaryContainer
        : scheme.onPrimaryContainer;
    final statusColor = rejected || failed ? scheme.error : foreground;

    return Align(
      alignment: Alignment.centerRight,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: (MediaQuery.sizeOf(context).width * 0.8)
              .clamp(240.0, 560.0)
              .toDouble(),
        ),
        child: Container(
          key: Key('outbox-${item.clientMessageId}'),
          margin: const EdgeInsets.symmetric(vertical: 3),
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
          decoration: BoxDecoration(
            color: background,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: rejected
                  ? scheme.error
                  : note
                  ? scheme.tertiary.withValues(alpha: 0.5)
                  : scheme.primary.withValues(alpha: 0.35),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (note)
                Padding(
                  padding: const EdgeInsets.only(bottom: 2),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.sticky_note_2_outlined,
                        size: 14,
                        color: foreground,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        l.internalNote,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: foreground,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              Text(
                item.body,
                style: theme.textTheme.bodyMedium?.copyWith(color: foreground),
              ),
              const SizedBox(height: 4),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    formatTime(item.queuedAt),
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: foreground.withValues(alpha: 0.7),
                    ),
                  ),
                  const SizedBox(width: 6),
                  _StateChip(
                    key: Key('outbox-state-${item.clientMessageId}'),
                    state: item.state,
                    label: outboxStateLabel(l, item.state),
                    color: statusColor,
                  ),
                ],
              ),
              if (rejected) ...[
                const SizedBox(height: 4),
                Text(
                  outboxRejectionReason(l, item),
                  key: Key('outbox-reason-${item.clientMessageId}'),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.error,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    if (item.isWindowClosed)
                      FilledButton.tonal(
                        key: Key('outboxSendAsNote-${item.clientMessageId}'),
                        style: FilledButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                        ),
                        onPressed:
                            controller.isSendingRejectedAsNote(
                              item.clientMessageId,
                            )
                            ? null
                            : () => unawaited(
                                controller.sendRejectedAsNote(
                                  item.clientMessageId,
                                ),
                              ),
                        child: Text(l.outboxSendAsNote),
                      ),
                    TextButton(
                      key: Key('outboxDismiss-${item.clientMessageId}'),
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                      ),
                      onPressed: () => unawaited(
                        controller.dismissOutboxItem(item.clientMessageId),
                      ),
                      child: Text(l.outboxDismiss),
                    ),
                  ],
                ),
              ] else if (failed && !controller.isOffline) ...[
                const SizedBox(height: 4),
                TextButton.icon(
                  key: Key('outboxRetry-${item.clientMessageId}'),
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                  ),
                  icon: const Icon(Icons.refresh, size: 16),
                  label: Text(l.outboxRetry),
                  onPressed: () => unawaited(
                    controller.retryOutboxItem(item.clientMessageId),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _StateChip extends StatelessWidget {
  const _StateChip({
    super.key,
    required this.state,
    required this.label,
    required this.color,
  });

  final OutboxState state;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final Widget icon = switch (state) {
      OutboxState.queued => Icon(Icons.schedule, size: 13, color: color),
      OutboxState.sending => SizedBox(
        width: 12,
        height: 12,
        child: CircularProgressIndicator(strokeWidth: 1.8, color: color),
      ),
      OutboxState.sent => Icon(Icons.check, size: 13, color: color),
      OutboxState.failed => Icon(
        Icons.warning_amber_outlined,
        size: 13,
        color: color,
      ),
      OutboxState.rejected => Icon(Icons.error_outline, size: 13, color: color),
    };
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        icon,
        const SizedBox(width: 4),
        Text(
          label,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
            color: color,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }
}
