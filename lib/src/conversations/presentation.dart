import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import 'models.dart';

/// Short time like the App inbox: `HH:mm` today, `dd/MM HH:mm` otherwise.
String formatTime(DateTime? time, {DateTime? now}) {
  if (time == null) return '';
  final local = time.toLocal();
  final today = now ?? DateTime.now();
  String two(int v) => v.toString().padLeft(2, '0');
  final hm = '${two(local.hour)}:${two(local.minute)}';
  final sameDay =
      local.year == today.year &&
      local.month == today.month &&
      local.day == today.day;
  return sameDay ? hm : '${two(local.day)}/${two(local.month)} $hm';
}

/// Full date and time (`dd/MM/yyyy HH:mm`).
String formatDateTime(DateTime? time) {
  if (time == null) return '';
  final local = time.toLocal();
  String two(int v) => v.toString().padLeft(2, '0');
  return '${two(local.day)}/${two(local.month)}/${local.year} '
      '${two(local.hour)}:${two(local.minute)}';
}

/// `mm:ss` of a recording or an audio message.
String formatDuration(Duration value) {
  final seconds = value.inSeconds;
  String two(int v) => v.toString().padLeft(2, '0');
  return '${two(seconds ~/ 60)}:${two(seconds % 60)}';
}

/// Human size of an attachment (`1.2 MB`).
String formatBytes(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(0)} KB';
  return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}

IconData channelIcon(ChannelGroup group) => switch (group) {
  ChannelGroup.whatsapp => Icons.chat,
  ChannelGroup.webchat => Icons.language,
  ChannelGroup.instagram => Icons.photo_camera,
  ChannelGroup.messenger => Icons.sms,
  ChannelGroup.telegram => Icons.send,
  ChannelGroup.email => Icons.mail,
  ChannelGroup.internal => Icons.group,
  ChannelGroup.other => Icons.forum,
};

Color channelColor(ChannelGroup group, ColorScheme scheme) => switch (group) {
  ChannelGroup.whatsapp => const Color(0xFF1FA855),
  ChannelGroup.webchat => const Color(0xFF1264ED),
  ChannelGroup.instagram => const Color(0xFFC13584),
  ChannelGroup.messenger => const Color(0xFF0084FF),
  ChannelGroup.telegram => const Color(0xFF229ED9),
  ChannelGroup.email => const Color(0xFF6B7280),
  ChannelGroup.internal => const Color(0xFF7C3AED),
  ChannelGroup.other => scheme.primary,
};

String channelLabel(AppLocalizations l, ChannelGroup group) => switch (group) {
  ChannelGroup.whatsapp => l.channelWhatsapp,
  ChannelGroup.webchat => l.channelWebchat,
  ChannelGroup.instagram => l.channelInstagram,
  ChannelGroup.messenger => l.channelMessenger,
  ChannelGroup.telegram => l.channelTelegram,
  ChannelGroup.email => l.channelEmail,
  ChannelGroup.internal => l.channelInternal,
  ChannelGroup.other => l.channelOther,
};

String stateLabel(AppLocalizations l, ConversationState state) =>
    switch (state) {
      ConversationState.open => l.stateOpen,
      ConversationState.pending => l.statePending,
      ConversationState.snoozed => l.stateSnoozed,
      ConversationState.resolved => l.stateResolved,
    };

String closedByLabel(AppLocalizations l, String closedBy) => switch (closedBy) {
  'agent' => l.closedByAgent,
  'customer' => l.closedByCustomer,
  'inactivity' => l.closedByInactivity,
  'system' => l.closedBySystem,
  _ => closedBy,
};

String ticketStatusLabel(AppLocalizations l, String? status) =>
    switch (status) {
      'open' => l.ticketStatusOpen,
      'in_progress' => l.ticketStatusInProgress,
      'pending' => l.ticketStatusPending,
      'resolved' => l.ticketStatusResolved,
      'closed' => l.ticketStatusClosed,
      'canceled' => l.ticketStatusCanceled,
      _ => l.ticketLabel,
    };

String priorityLabel(AppLocalizations l, ConversationPriority priority) =>
    switch (priority) {
      ConversationPriority.low => l.priorityLow,
      ConversationPriority.normal => l.priorityNormal,
      ConversationPriority.high => l.priorityHigh,
      ConversationPriority.urgent => l.priorityUrgent,
    };

String deliveryLabel(AppLocalizations l, MessageDelivery delivery) =>
    switch (delivery) {
      MessageDelivery.received => l.deliveryReceived,
      MessageDelivery.queued => l.deliveryQueued,
      MessageDelivery.sent => l.deliverySent,
      MessageDelivery.delivered => l.deliveryDelivered,
      MessageDelivery.read => l.deliveryRead,
      MessageDelivery.failed => l.deliveryFailed,
    };

MessageDelivery deliveryForCapabilities(
  MessageDelivery delivery,
  ChannelCapabilities? capabilities,
) {
  // A missing descriptor means this client could not learn the channel's
  // capabilities. Keep the historical UI in that case; the API remains the
  // authority for whether the message can actually be delivered.
  if (capabilities == null) return delivery;
  if (delivery == MessageDelivery.read && !capabilities.readReceipts) {
    return capabilities.deliveryReceipts
        ? MessageDelivery.delivered
        : MessageDelivery.sent;
  }
  if (delivery == MessageDelivery.delivered && !capabilities.deliveryReceipts) {
    return MessageDelivery.sent;
  }
  return delivery;
}

IconData deliveryIcon(MessageDelivery delivery) => switch (delivery) {
  MessageDelivery.received => Icons.check,
  MessageDelivery.queued => Icons.schedule,
  MessageDelivery.sent => Icons.check,
  MessageDelivery.delivered => Icons.done_all,
  MessageDelivery.read => Icons.done_all,
  MessageDelivery.failed => Icons.error_outline,
};

String contactTitle(AppLocalizations l, ConversationItem conversation) =>
    conversation.contactLabel ?? l.visitor;

String initialsOf(String? name) {
  final parts = (name ?? '')
      .trim()
      .split(RegExp(r'\s+'))
      .where((p) => p.isNotEmpty)
      .toList();
  if (parts.isEmpty) return '?';
  if (parts.length == 1) {
    final word = parts.first;
    return word.substring(0, word.length < 2 ? word.length : 2).toUpperCase();
  }
  return (parts[0][0] + parts[1][0]).toUpperCase();
}
