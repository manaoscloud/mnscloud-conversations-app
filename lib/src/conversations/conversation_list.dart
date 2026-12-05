import 'dart:async';

import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import 'conversations_api.dart';
import 'inbox_controller.dart';
import 'models.dart';
import 'presence_widgets.dart';
import 'presentation.dart';

/// Left pane: tabs (Minhas, Fila, Todas), search, account filter and the conversation list.
class ConversationListPane extends StatefulWidget {
  const ConversationListPane({
    super.key,
    required this.controller,
    this.onOpen,
  });

  final InboxController controller;

  /// Called after a conversation was chosen (narrow layouts switch to the thread).
  final VoidCallback? onOpen;

  @override
  State<ConversationListPane> createState() => _ConversationListPaneState();
}

class _ConversationListPaneState extends State<ConversationListPane> {
  final TextEditingController _search = TextEditingController();
  final FocusNode _searchFocus = FocusNode();
  Timer? _debounce;
  StreamSubscription<void>? _focusRequests;

  @override
  void initState() {
    super.initState();
    _search.text = widget.controller.search;
    // The App's `focus` command: the search field when no conversation is open.
    _focusRequests = widget.controller.focusRequests.listen((_) {
      if (widget.controller.selected == null) _searchFocus.requestFocus();
    });
  }

  @override
  void dispose() {
    unawaited(_focusRequests?.cancel());
    _searchFocus.dispose();
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  void _onSearchChanged(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () {
      unawaited(widget.controller.setSearch(value));
    });
    setState(() {});
  }

  void _clearSearch() {
    _search.clear();
    _debounce?.cancel();
    unawaited(widget.controller.setSearch(''));
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final controller = widget.controller;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
              child: TextField(
                key: const Key('inboxSearch'),
                controller: _search,
                focusNode: _searchFocus,
                onChanged: _onSearchChanged,
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  hintText: l.searchHint,
                  prefixIcon: const Icon(Icons.search),
                  isDense: true,
                  border: const OutlineInputBorder(),
                  suffixIcon: _search.text.isEmpty
                      ? null
                      : IconButton(
                          tooltip: l.clearSearch,
                          icon: const Icon(Icons.close),
                          onPressed: _clearSearch,
                        ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: _Tabs(controller: controller),
            ),
            if (controller.accounts.length > 1)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                child: _AccountFilter(controller: controller),
              ),
            const SizedBox(height: 4),
            Expanded(child: _ListBody(widget: widget)),
          ],
        );
      },
    );
  }
}

class _Tabs extends StatelessWidget {
  const _Tabs({required this.controller});

  final InboxController controller;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final unread = controller.unread;
    Widget label(String text, int count) => Badge(
      label: Text('$count'),
      isLabelVisible: count > 0,
      offset: const Offset(10, -8),
      child: Text(text, overflow: TextOverflow.ellipsis),
    );
    return SizedBox(
      width: double.infinity,
      child: SegmentedButton<InboxTab>(
        key: const Key('inboxTabs'),
        showSelectedIcon: false,
        segments: [
          ButtonSegment(
            value: InboxTab.mine,
            label: label(l.tabMine, unread.assignedUnread),
          ),
          ButtonSegment(
            value: InboxTab.queue,
            label: label(l.tabQueue, unread.unassignedOpen),
          ),
          ButtonSegment(value: InboxTab.all, label: Text(l.tabAll)),
        ],
        selected: {controller.tab},
        onSelectionChanged: (value) => unawaited(controller.setTab(value.first)),
      ),
    );
  }
}

class _AccountFilter extends StatelessWidget {
  const _AccountFilter({required this.controller});

  final InboxController controller;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    return InputDecorator(
      decoration: InputDecoration(
        labelText: l.account,
        isDense: true,
        border: const OutlineInputBorder(),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String?>(
          key: const Key('accountFilter'),
          isExpanded: true,
          isDense: true,
          value: controller.accountUuid,
          items: [
            DropdownMenuItem<String?>(value: null, child: Text(l.allAccounts)),
            for (final account in controller.accounts)
              DropdownMenuItem<String?>(
                value: account.uuid,
                child: Text(account.name, overflow: TextOverflow.ellipsis),
              ),
          ],
          onChanged: (value) => unawaited(controller.setAccount(value)),
        ),
      ),
    );
  }
}

class _ListBody extends StatelessWidget {
  const _ListBody({required this.widget});

  final ConversationListPane widget;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final controller = widget.controller;
    final items = controller.conversations;
    if (controller.loadingList && items.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (controller.listFailed && items.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(l.loadListFailed),
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: () => unawaited(controller.loadList()),
              child: Text(l.retry),
            ),
          ],
        ),
      );
    }
    if (items.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(l.emptyList, textAlign: TextAlign.center),
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: controller.loadList,
      child: ListView.separated(
        key: const Key('conversationList'),
        physics: const AlwaysScrollableScrollPhysics(),
        itemCount: items.length,
        separatorBuilder: (_, _) => const Divider(height: 1),
        itemBuilder: (context, index) {
          final item = items[index];
          return ConversationTile(
            conversation: item,
            controller: controller,
            selected: controller.selected?.uuid == item.uuid,
            onTap: () {
              unawaited(controller.select(item));
              widget.onOpen?.call();
            },
          );
        },
      ),
    );
  }
}

/// One row of the inbox: channel badge, contact, last message, time, window warning, unread.
class ConversationTile extends StatelessWidget {
  const ConversationTile({
    super.key,
    required this.conversation,
    required this.selected,
    required this.onTap,
    this.controller,
  });

  /// Needed for the offer countdown and its "Aceitar" button.
  final InboxController? controller;
  final ConversationItem conversation;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final unread = conversation.unreadCount;
    final color = channelColor(conversation.channel, scheme);
    final closed = conversation.isWindowClosed();
    final closing = !closed && conversation.isWindowClosing();
    return Material(
      key: Key('conversation-${conversation.uuid}'),
      color: selected ? scheme.secondaryContainer : Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CircleAvatar(
                backgroundColor: color.withValues(alpha: 0.16),
                foregroundColor: color,
                child: Icon(channelIcon(conversation.channel), size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            contactTitle(l, conversation),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: unread > 0
                                  ? FontWeight.w800
                                  : FontWeight.w600,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          formatTime(conversation.lastMessageAt),
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            conversation.lastMessage ?? '',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                        if (unread > 0) ...[
                          const SizedBox(width: 8),
                          Badge(
                            key: Key('unread-${conversation.uuid}'),
                            label: Text(unread > 99 ? '99+' : '$unread'),
                          ),
                        ],
                      ],
                    ),
                    if (controller != null &&
                        conversation.offerExpiresAt != null &&
                        conversation.assignedUserUuid == controller!.me.uuid) ...[
                      const SizedBox(height: 4),
                      OfferBanner(
                        conversation: conversation,
                        controller: controller!,
                      ),
                    ],
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 8,
                      runSpacing: 2,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        _MiniLabel(
                          text:
                              conversation.channelName ??
                              channelLabel(l, conversation.channel),
                          color: color,
                        ),
                        if (closed)
                          _WindowFlag(
                            key: Key('window-closed-${conversation.uuid}'),
                            text: l.windowClosedBadge,
                            color: scheme.error,
                          )
                        else if (closing)
                          _WindowFlag(
                            key: Key('window-closing-${conversation.uuid}'),
                            text: l.windowWarning,
                            color: const Color(0xFFB45309),
                          ),
                        if (conversation.priority ==
                                ConversationPriority.high ||
                            conversation.priority ==
                                ConversationPriority.urgent)
                          _MiniLabel(
                            text: priorityLabel(l, conversation.priority),
                            color: scheme.error,
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MiniLabel extends StatelessWidget {
  const _MiniLabel({required this.text, required this.color});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Text(
    text,
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
    style: Theme.of(
      context,
    ).textTheme.labelSmall?.copyWith(color: color, fontWeight: FontWeight.w700),
  );
}

class _WindowFlag extends StatelessWidget {
  const _WindowFlag({super.key, required this.text, required this.color});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(Icons.timer_outlined, size: 14, color: color),
      const SizedBox(width: 2),
      Flexible(
        child: Text(
          text,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(color: color),
        ),
      ),
    ],
  );
}
