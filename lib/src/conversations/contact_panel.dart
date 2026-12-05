import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../core/browser.dart' as browser;
import '../embed/embed_scope.dart';
import 'conversations_api.dart';
import 'models.dart';
import 'presentation.dart';

/// Contact data of the open conversation: name, channel, phone/e-mail, owner, the linked
/// customer / CRM records and the "Open in App" link of the customer. A side column on wide
/// screens, a bottom sheet on narrow ones ([showContactSheet]).
class ContactPanel extends StatelessWidget {
  const ContactPanel({
    super.key,
    required this.conversation,
    this.openInApp,
  });

  final ConversationItem conversation;

  /// Opens an App path in a new tab; the default uses the browser.
  final void Function(String path)? openInApp;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final c = conversation;
    final color = channelColor(c.channel, scheme);
    final open = openInApp ?? browser.openInNewTab;
    final bridge = EmbedScope.of(context);
    // Embedded in the App: the App opens the record in its main window (bridge `open-in-app`).
    final (String, String)? record = bridge == null
        ? null
        : c.customerUuid != null
        ? ('customer', c.customerUuid!)
        : c.crmContactUuid != null
        ? ('crm-contact', c.crmContactUuid!)
        : c.crmLeadUuid != null
        ? ('crm-lead', c.crmLeadUuid!)
        : null;

    Widget row(String label, String? value) {
      if (value == null || value.isEmpty) return const SizedBox.shrink();
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: theme.textTheme.labelSmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
            SelectableText(value, style: theme.textTheme.bodyMedium),
          ],
        ),
      );
    }

    return ListView(
      key: const Key('contactPanel'),
      padding: const EdgeInsets.all(16),
      children: [
        Center(
          child: CircleAvatar(
            radius: 30,
            backgroundColor: color.withValues(alpha: 0.16),
            foregroundColor: color,
            child: Text(
              initialsOf(c.contactLabel),
              style: theme.textTheme.titleLarge?.copyWith(color: color),
            ),
          ),
        ),
        const SizedBox(height: 12),
        Center(
          child: Text(
            contactTitle(l, c),
            textAlign: TextAlign.center,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        const SizedBox(height: 12),
        row(l.contactName, c.contactName),
        row(l.contactPhone, c.contactPhone),
        row(l.contactEmail, c.contactEmail),
        row(
          l.contactChannel,
          c.channelName == null
              ? channelLabel(l, c.channel)
              : '${c.channelName} · ${channelLabel(l, c.channel)}',
        ),
        row(l.contactAccount, c.accountName),
        row(l.contactAssignee, c.assignedName ?? l.contactUnassigned),
        const Divider(height: 24),
        if (!c.hasLinks)
          Text(
            l.contactNoLinks,
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        row(l.contactCustomer, c.customerName),
        row(l.contactCrmContact, c.crmContactName),
        row(l.contactCrmLead, c.crmLeadName),
        if (bridge != null ? record != null : c.customerUuid != null) ...[
          const SizedBox(height: 8),
          OutlinedButton.icon(
            key: const Key('openInApp'),
            icon: const Icon(Icons.open_in_new, size: 18),
            label: Text(l.openInApp),
            onPressed: () => record != null
                ? bridge!.sendOpenInApp(record.$1, record.$2)
                : open(appCustomerPath(c.customerUuid!)),
          ),
        ],
      ],
    );
  }
}

/// Narrow and medium layouts: the contact panel in a bottom sheet.
Future<void> showContactSheet(
  BuildContext context,
  ConversationItem conversation, {
  void Function(String path)? openInApp,
}) {
  final bridge = EmbedScope.of(context);
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    constraints: BoxConstraints(
      maxHeight: MediaQuery.sizeOf(context).height * 0.8,
    ),
    builder: (context) => EmbedScope(
      bridge: bridge,
      child: ContactPanel(conversation: conversation, openInApp: openInApp),
    ),
  );
}
