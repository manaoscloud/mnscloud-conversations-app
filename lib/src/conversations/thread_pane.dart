import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../l10n/app_localizations.dart';
import '../embed/embed_scope.dart';
import '../offline/offline_widgets.dart';
import 'action_dialogs.dart';
import 'composer.dart';
import 'inbox_controller.dart';
import 'message_media.dart';
import 'models.dart';
import 'presence_widgets.dart';
import 'presentation.dart';

/// Middle pane: conversation header, actions, messages (newest at the bottom) and composer.
class ThreadPane extends StatelessWidget {
  const ThreadPane({
    super.key,
    required this.controller,
    this.onBack,
    this.onShowContact,
  });

  final InboxController controller;

  /// Narrow layouts: back to the list.
  final VoidCallback? onBack;

  /// Narrow and medium layouts: open the contact panel (bottom sheet).
  final VoidCallback? onShowContact;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final conversation = controller.selected;
        if (conversation == null) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                l.selectConversation,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyLarge,
              ),
            ),
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _ThreadHeader(
              controller: controller,
              conversation: conversation,
              onBack: onBack,
              onShowContact: onShowContact,
            ),
            const Divider(height: 1),
            Expanded(child: _Messages(controller: controller)),
            const Divider(height: 1),
            Composer(controller: controller),
          ],
        );
      },
    );
  }
}

class _ThreadHeader extends StatelessWidget {
  const _ThreadHeader({
    required this.controller,
    required this.conversation,
    this.onBack,
    this.onShowContact,
  });

  final InboxController controller;
  final ConversationItem conversation;
  final VoidCallback? onBack;
  final VoidCallback? onShowContact;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final mine = conversation.assignedUserUuid == controller.me.uuid;
    final resolved = conversation.resolved;
    final color = channelColor(conversation.channel, scheme);
    // Click-to-call goes through the App's phone dock: only when embedded and the contact has one.
    final bridge = EmbedScope.of(context);
    final contactPhone = conversation.contactPhone?.trim();
    final phone =
        bridge != null && contactPhone != null && contactPhone.isNotEmpty
        ? contactPhone
        : null;
    final subtitle = [
      conversation.channelName ?? channelLabel(l, conversation.channel),
      stateLabel(l, conversation.state),
      if (conversation.state == ConversationState.snoozed &&
          conversation.snoozedUntil != null)
        l.snoozedUntil(formatDateTime(conversation.snoozedUntil)),
    ].join(' · ');
    final closeDetails =
        conversation.resolved &&
            (conversation.closedBy != null ||
                conversation.closeReasonName != null)
        ? [
            if (conversation.closedBy != null)
              closedByLabel(l, conversation.closedBy!),
            if (conversation.closeReasonName != null)
              conversation.closeReasonName!,
            if (conversation.reopenCount > 0)
              l.reopenCount(conversation.reopenCount),
          ].join(' · ')
        : null;

    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              if (onBack != null)
                IconButton(
                  key: const Key('backToList'),
                  tooltip: l.backToList,
                  icon: const Icon(Icons.arrow_back),
                  onPressed: onBack,
                ),
              CircleAvatar(
                radius: 18,
                backgroundColor: color.withValues(alpha: 0.16),
                foregroundColor: color,
                child: Icon(channelIcon(conversation.channel), size: 18),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      contactTitle(l, conversation),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    InkWell(
                      onTap: conversation.supportTicketProtocol == null
                          ? null
                          : () async {
                              await Clipboard.setData(
                                ClipboardData(
                                  text: conversation.supportTicketProtocol!,
                                ),
                              );
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(l.ticketProtocolCopied),
                                  ),
                                );
                              }
                            },
                      child: Text(
                        [
                          if (conversation.supportTicketProtocol != null)
                            conversation.supportTicketProtocol!,
                          subtitle,
                        ].join(' · '),
                        key: conversation.supportTicketProtocol == null
                            ? null
                            : const Key('ticketProtocol'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (phone != null)
                IconButton(
                  key: const Key('callContact'),
                  tooltip: l.callContact,
                  icon: const Icon(Icons.phone_outlined),
                  onPressed: () => bridge?.sendCall(phone),
                ),
              if (onShowContact != null)
                IconButton(
                  key: const Key('showContact'),
                  tooltip: l.actionContact,
                  icon: const Icon(Icons.info_outline),
                  onPressed: onShowContact,
                ),
            ],
          ),
          if (conversation.offerExpiresAt != null && mine)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Align(
                alignment: Alignment.centerLeft,
                child: OfferBanner(
                  key: const Key('threadOffer'),
                  conversation: conversation,
                  controller: controller,
                ),
              ),
            ),
          const SizedBox(height: 6),
          if (closeDetails != null)
            Text(closeDetails, key: const Key('closedMetadata')),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              if (!mine && !resolved)
                Tooltip(
                  message: controller.isOffline ? l.offlineActionDisabled : '',
                  child: FilledButton.tonalIcon(
                    key: const Key('actionTake'),
                    icon: const Icon(Icons.how_to_reg, size: 18),
                    label: Text(l.actionTake),
                    onPressed: controller.isOffline
                        ? null
                        : () => unawaited(controller.take()),
                  ),
                ),
              if (!resolved)
                Tooltip(
                  message: controller.isOffline ? l.offlineActionDisabled : '',
                  child: OutlinedButton.icon(
                    key: const Key('actionTransfer'),
                    icon: const Icon(Icons.swap_horiz, size: 18),
                    label: Text(l.actionTransfer),
                    onPressed: controller.isOffline
                        ? null
                        : () => unawaited(
                            transferConversation(context, controller),
                          ),
                  ),
                ),
              if (!resolved)
                Tooltip(
                  message: controller.isOffline ? l.offlineActionDisabled : '',
                  child: OutlinedButton.icon(
                    key: const Key('actionSnooze'),
                    icon: const Icon(Icons.snooze, size: 18),
                    label: Text(l.actionSnooze),
                    onPressed: controller.isOffline
                        ? null
                        : () => unawaited(
                            snoozeConversation(context, controller),
                          ),
                  ),
                ),
              _PriorityMenu(controller: controller, conversation: conversation),
              if (resolved)
                Tooltip(
                  message: controller.isOffline ? l.offlineActionDisabled : '',
                  child: FilledButton.icon(
                    key: const Key('actionReopen'),
                    icon: const Icon(Icons.replay, size: 18),
                    label: Text(l.actionReopen),
                    onPressed: controller.isOffline
                        ? null
                        : () => unawaited(controller.reopen()),
                  ),
                )
              else
                Tooltip(
                  message: controller.isOffline ? l.offlineActionDisabled : '',
                  child: FilledButton.icon(
                    key: const Key('actionResolve'),
                    icon: const Icon(Icons.check_circle_outline, size: 18),
                    label: Text(l.actionClose),
                    onPressed: controller.isOffline
                        ? null
                        : () =>
                              unawaited(closeConversation(context, controller)),
                  ),
                ),
            ],
          ),
          if (conversation.supportTicketUuid != null)
            _TicketSection(controller: controller, conversation: conversation),
        ],
      ),
    );
  }
}

class _TicketSection extends StatelessWidget {
  const _TicketSection({required this.controller, required this.conversation});

  final InboxController controller;
  final ConversationItem conversation;

  bool get _terminal =>
      const {'closed', 'canceled'}.contains(conversation.supportTicketStatus);

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final status = conversation.supportTicketStatus == 'resolved'
        ? l.ticketResolved
        : ticketStatusLabel(l, conversation.supportTicketStatus);
    return Card(
      key: const Key('linkedTicketSection'),
      margin: const EdgeInsets.only(top: 10),
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    conversation.supportTicketProtocol ?? l.ticketLabel,
                    style: theme.textTheme.titleSmall,
                  ),
                ),
                Text(status, key: const Key('ticketState')),
              ],
            ),
            if (conversation.state == ConversationState.resolved)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  l.conversationClosed,
                  key: const Key('conversationClosed'),
                ),
              ),
            if (conversation.ticketSnapshotPresent)
              ListTile(
                key: const Key('ticketSnapshotIndicator'),
                contentPadding: EdgeInsets.zero,
                dense: true,
                leading: const Icon(Icons.lock_outline),
                title: Text(l.snapshotSaved),
                subtitle: Text(
                  conversation.ticketSnapshotAt == null
                      ? l.snapshotAvailable
                      : formatDateTime(conversation.ticketSnapshotAt),
                ),
              ),
            if (controller.ticketActionError != null)
              Text(
                controller.ticketActionError == 'notFound'
                    ? l.ticketNotFound
                    : l.versionConflict,
                key: const Key('ticketActionError'),
                style: TextStyle(color: theme.colorScheme.error),
              ),
            for (final event in conversation.ticketTimeline)
              ListTile(
                key: Key(
                  'ticket-event-${event.kind}-${event.createdAt?.millisecondsSinceEpoch ?? 0}',
                ),
                contentPadding: EdgeInsets.zero,
                dense: true,
                leading: const Icon(Icons.forward_to_inbox_outlined),
                title: Text(
                  event.message?.trim().isNotEmpty == true
                      ? event.message!
                      : l.ticketForwarded(event.sector),
                ),
                subtitle: event.note == null
                    ? null
                    : Text('${l.internalNote}: ${event.note}'),
              ),
            Wrap(
              spacing: 8,
              children: [
                if (!_terminal)
                  OutlinedButton.icon(
                    key: const Key('ticketTransferAction'),
                    icon: const Icon(Icons.swap_horiz),
                    label: Text(l.transferTicket),
                    onPressed: controller.isOffline
                        ? null
                        : () => unawaited(transferTicket(context, controller)),
                  ),
                if (!_terminal)
                  FilledButton.tonalIcon(
                    key: const Key('ticketResolveAction'),
                    icon: const Icon(Icons.check_circle_outline),
                    label: Text(l.resolveTicketAction),
                    onPressed: controller.isOffline
                        ? null
                        : () => unawaited(controller.resolveTicket()),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _PriorityMenu extends StatelessWidget {
  const _PriorityMenu({required this.controller, required this.conversation});

  final InboxController controller;
  final ConversationItem conversation;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final offline = controller.isOffline;
    return PopupMenuButton<ConversationPriority>(
      key: const Key('actionPriority'),
      enabled: !offline,
      tooltip: offline ? l.offlineActionDisabled : l.priorityLabel,
      onSelected: (value) => unawaited(controller.setPriority(value)),
      itemBuilder: (context) => [
        for (final priority in ConversationPriority.values)
          CheckedPopupMenuItem<ConversationPriority>(
            key: Key('priority-${priority.name}'),
            value: priority,
            checked: priority == conversation.priority,
            child: Text(priorityLabel(l, priority)),
          ),
      ],
      child: Opacity(
        opacity: offline ? 0.5 : 1,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.flag_outlined, size: 18),
              const SizedBox(width: 6),
              Text(priorityLabel(l, conversation.priority)),
              const Icon(Icons.arrow_drop_down, size: 18),
            ],
          ),
        ),
      ),
    );
  }
}

class _Messages extends StatelessWidget {
  const _Messages({required this.controller});

  final InboxController controller;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final messages = controller.messages;
    final outbox = controller.selectedOutbox;
    final total = messages.length + outbox.length;
    if (controller.loadingThread && total == 0) {
      return const Center(child: CircularProgressIndicator());
    }
    if (total == 0) {
      return Center(child: Text(l.noMessages));
    }
    final extra = controller.hasOlder && !controller.isOffline ? 1 : 0;
    // Reversed list: index 0 is the newest item (local outbox at the bottom, then server
    // messages). The area keeps the text selectable (copy a phone number, a protocol).
    return SelectionArea(
      child: ListView.builder(
        key: const Key('messageList'),
        reverse: true,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        itemCount: total + extra,
        itemBuilder: (context, index) {
          if (index == total) {
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Center(
                child: controller.loadingOlder
                    ? const CircularProgressIndicator()
                    : TextButton.icon(
                        key: const Key('loadOlder'),
                        icon: const Icon(Icons.history),
                        label: Text(l.loadOlder),
                        onPressed: () => unawaited(controller.loadOlder()),
                      ),
              ),
            );
          }
          final forward = total - 1 - index;
          if (forward >= messages.length) {
            final item = outbox[forward - messages.length];
            return OutboxMessageBubble(item: item, controller: controller);
          }
          return MessageBubble(
            message: messages[forward],
            load: attachmentLoaderOf(controller),
            capabilities: controller.selected?.channelCapabilities,
          );
        },
      ),
    );
  }
}

/// One message: inbound (left), outbound (right, with delivery state) or internal note.
class MessageBubble extends StatelessWidget {
  const MessageBubble({
    super.key,
    required this.message,
    this.load,
    this.capabilities,
  });

  final MessageItem message;

  /// Fetches an attachment through the authenticated proxy; without it media is not drawn.
  final AttachmentLoader? load;
  final ChannelCapabilities? capabilities;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final note = message.isNote;
    final outbound = message.direction == MessageDirection.outbound;
    final background = note
        ? scheme.tertiaryContainer
        : outbound
        ? scheme.primaryContainer
        : scheme.surfaceContainerHighest;
    final foreground = note
        ? scheme.onTertiaryContainer
        : outbound
        ? scheme.onPrimaryContainer
        : scheme.onSurface;
    final failed = message.delivery == MessageDelivery.failed;
    final delivery = deliveryForCapabilities(message.delivery, capabilities);
    return Align(
      alignment: outbound || note
          ? Alignment.centerRight
          : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: (MediaQuery.sizeOf(context).width * 0.8)
              .clamp(240.0, 560.0)
              .toDouble(),
        ),
        child: Container(
          key: Key('message-${message.uuid}'),
          margin: const EdgeInsets.symmetric(vertical: 3),
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
          decoration: BoxDecoration(
            color: background,
            borderRadius: BorderRadius.circular(14),
            border: note
                ? Border.all(color: scheme.tertiary.withValues(alpha: 0.5))
                : null,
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
              if (message.authorName != null && (note || outbound))
                Text(
                  message.authorName!,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: foreground.withValues(alpha: 0.75),
                  ),
                ),
              if (load != null && message.isMediaKind)
                MessageMedia(message: message, load: load!, color: foreground),
              if (MessageMedia.showsBody(message) && message.body.isNotEmpty)
                Text(
                  message.body,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: foreground,
                  ),
                ),
              const SizedBox(height: 2),
              Row(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Text(
                    formatTime(message.sentAt),
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: foreground.withValues(alpha: 0.7),
                    ),
                  ),
                  if (outbound) ...[
                    const SizedBox(width: 4),
                    Tooltip(
                      message: deliveryLabel(l, delivery),
                      child: Icon(
                        deliveryIcon(delivery),
                        key: Key('delivery-${message.uuid}'),
                        size: 14,
                        color: failed ? scheme.error : foreground,
                        semanticLabel: deliveryLabel(l, delivery),
                      ),
                    ),
                  ],
                ],
              ),
              if (failed &&
                  message.error != null &&
                  !(message.mediaScanInfected &&
                      message.error == 'media_infected'))
                Text(
                  message.error!,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: scheme.error,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
