import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../l10n/app_localizations.dart';
import '../core/composer_activity.dart';
import 'inbox_controller.dart';
import 'models.dart';
import 'presentation.dart';
import 'quick_replies.dart';

/// Reply / internal note composer with `/` quick replies. Enter sends, Shift+Enter adds a line.
/// While there is text the app never reloads for an update ([composerActive]).
class Composer extends StatefulWidget {
  const Composer({super.key, required this.controller});

  final InboxController controller;

  @override
  State<Composer> createState() => _ComposerState();
}

class _ComposerState extends State<Composer> {
  final TextEditingController _text = TextEditingController();
  final FocusNode _focus = FocusNode();
  String? _conversationUuid;

  // Quick replies list: opened by `/query` before the caret or by the toolbar button.
  bool _quickOpen = false;
  String _quickQuery = '';
  int _quickIndex = 0;
  int _quickStart = -1;

  @override
  void initState() {
    super.initState();
    _conversationUuid = widget.controller.selected?.uuid;
    _text.addListener(_onTextChanged);
    widget.controller.addListener(_onControllerChanged);
    // The App's `focus` command.
    _focusRequests = widget.controller.focusRequests.listen(
      (_) => _focus.requestFocus(),
    );
  }

  StreamSubscription<void>? _focusRequests;

  @override
  void dispose() {
    unawaited(_focusRequests?.cancel());
    widget.controller.removeListener(_onControllerChanged);
    _text.removeListener(_onTextChanged);
    composerActive.value = false;
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  /// Another conversation was opened: the draft of the previous one does not follow.
  void _onControllerChanged() {
    final uuid = widget.controller.selected?.uuid;
    if (uuid != _conversationUuid) {
      _conversationUuid = uuid;
      _text.clear();
      _closeQuick();
    }
  }

  void _onTextChanged() {
    composerActive.value = _text.text.trim().isNotEmpty;
    final selection = _text.selection;
    final caret = selection.isValid ? selection.baseOffset : _text.text.length;
    final token = slashTokenAt(_text.text, caret);
    if (token != null) {
      setState(() {
        if (!_quickOpen || token.query != _quickQuery) _quickIndex = 0;
        _quickStart = token.start;
        _quickQuery = token.query;
        _quickOpen = true;
      });
    } else if (_quickOpen && _quickStart >= 0) {
      _closeQuick();
    }
  }

  void _closeQuick() {
    if (!_quickOpen && _quickStart < 0 && _quickQuery.isEmpty) return;
    setState(() {
      _quickOpen = false;
      _quickQuery = '';
      _quickStart = -1;
      _quickIndex = 0;
    });
  }

  void _toggleQuick() {
    if (_quickOpen) {
      _closeQuick();
      return;
    }
    setState(() {
      _quickStart = -1;
      _quickQuery = '';
      _quickIndex = 0;
      _quickOpen = true;
    });
  }

  List<QuickReply> _matches() => matchQuickReplies(
    widget.controller.quickReplies,
    accountUuid: widget.controller.selected?.accountUuid,
    query: _quickQuery,
  );

  void _insert(QuickReply reply) {
    final controller = widget.controller;
    final filled = fillQuickReply(
      reply.body,
      contact: firstName(controller.selected?.contactName),
      agent: firstName(controller.me.firstName),
      company: controller.company ?? '',
    );
    final current = _text.text;
    final String next;
    final int caret;
    if (_quickStart >= 0) {
      final selection = _text.selection;
      final raw = selection.isValid ? selection.baseOffset : current.length;
      final end = raw < _quickStart
          ? _quickStart
          : (raw > current.length ? current.length : raw);
      next =
          current.substring(0, _quickStart) + filled + current.substring(end);
      caret = _quickStart + filled.length;
    } else {
      next = current.trim().isEmpty
          ? filled
          : '${current.replaceFirst(RegExp(r'\s+$'), '')} $filled';
      caret = next.length;
    }
    setState(() {
      _quickOpen = false;
      _quickQuery = '';
      _quickStart = -1;
    });
    _text.value = TextEditingValue(
      text: next,
      selection: TextSelection.collapsed(offset: caret),
    );
    _focus.requestFocus();
  }

  Future<void> _send() async {
    final controller = widget.controller;
    // A closed window only takes internal notes (the API refuses the reply anyway).
    if (controller.selected?.isWindowClosed() ?? false) {
      controller.setReplyKind(ReplyKind.note);
    }
    final sent = await controller.send(_text.text);
    if (sent && mounted) _text.clear();
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    if (_quickOpen) {
      final items = _matches();
      if (key == LogicalKeyboardKey.arrowDown ||
          key == LogicalKeyboardKey.arrowUp) {
        if (items.isNotEmpty) {
          final step = key == LogicalKeyboardKey.arrowDown
              ? 1
              : items.length - 1;
          setState(() => _quickIndex = (_quickIndex + step) % items.length);
        }
        return KeyEventResult.handled;
      }
      if ((key == LogicalKeyboardKey.enter || key == LogicalKeyboardKey.tab) &&
          items.isNotEmpty) {
        _insert(items[_quickIndex >= items.length ? 0 : _quickIndex]);
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.escape) {
        _closeQuick();
        return KeyEventResult.handled;
      }
    }
    if (key == LogicalKeyboardKey.enter &&
        !HardwareKeyboard.instance.isShiftPressed &&
        !_text.value.composing.isValid) {
      unawaited(_send());
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final controller = widget.controller;
        final conversation = controller.selected;
        if (conversation == null) return const SizedBox.shrink();
        final closed = conversation.isWindowClosed();
        final note = controller.replyKind == ReplyKind.note;
        final theme = Theme.of(context);
        final scheme = theme.colorScheme;
        final matches = _quickOpen ? _matches() : const <QuickReply>[];
        return Material(
          color: note ? scheme.tertiaryContainer.withValues(alpha: 0.4) : null,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (closed)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      key: const Key('windowClosedBanner'),
                      children: [
                        Icon(
                          Icons.timer_off_outlined,
                          size: 18,
                          color: scheme.error,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            l.windowClosed,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: scheme.error,
                            ),
                          ),
                        ),
                      ],
                    ),
                  )
                else if (conversation.serviceWindowEndsAt != null &&
                    !note &&
                    conversation.isWindowClosing())
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(
                      l.windowClosesAt(
                        formatTime(conversation.serviceWindowEndsAt),
                      ),
                      key: const Key('windowClosingBanner'),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: const Color(0xFFB45309),
                      ),
                    ),
                  ),
                if (_quickOpen)
                  _QuickReplyList(
                    matches: matches,
                    index: _quickIndex,
                    onPick: _insert,
                  ),
                Row(
                  children: [
                    // Shrinks on narrow phones instead of overflowing the row.
                    Expanded(
                      child: Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: SegmentedButton<ReplyKind>(
                            key: const Key('replyKind'),
                            showSelectedIcon: false,
                            style: const ButtonStyle(
                              visualDensity: VisualDensity.compact,
                            ),
                            segments: [
                              ButtonSegment(
                                value: ReplyKind.reply,
                                enabled: !closed,
                                icon: const Icon(Icons.reply, size: 16),
                                label: Text(l.modeReply),
                              ),
                              ButtonSegment(
                                value: ReplyKind.note,
                                icon: const Icon(
                                  Icons.sticky_note_2_outlined,
                                  size: 16,
                                ),
                                label: Text(l.modeNote),
                              ),
                            ],
                            selected: {
                              note || closed ? ReplyKind.note : ReplyKind.reply,
                            },
                            onSelectionChanged: (value) =>
                                controller.setReplyKind(value.first),
                          ),
                        ),
                      ),
                    ),
                    IconButton(
                      key: const Key('quickReplies'),
                      tooltip: l.quickReplies,
                      icon: const Icon(Icons.bolt),
                      onPressed: _toggleQuick,
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: Focus(
                        onKeyEvent: _onKey,
                        child: TextField(
                          key: const Key('composerField'),
                          controller: _text,
                          focusNode: _focus,
                          minLines: 1,
                          maxLines: 6,
                          keyboardType: TextInputType.multiline,
                          textCapitalization: TextCapitalization.sentences,
                          decoration: InputDecoration(
                            hintText: note
                                ? l.composerHintNote
                                : l.composerHintReply,
                            isDense: true,
                            border: const OutlineInputBorder(),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton.filled(
                      key: const Key('sendMessage'),
                      tooltip: l.send,
                      icon: controller.sending
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.send),
                      onPressed: controller.sending
                          ? null
                          : () => unawaited(_send()),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _QuickReplyList extends StatelessWidget {
  const _QuickReplyList({
    required this.matches,
    required this.index,
    required this.onPick,
  });

  final List<QuickReply> matches;
  final int index;
  final void Function(QuickReply reply) onPick;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    return Card(
      key: const Key('quickReplyList'),
      margin: const EdgeInsets.only(bottom: 8),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 180),
        child: matches.isEmpty
            ? Padding(
                padding: const EdgeInsets.all(12),
                child: Text(l.noQuickReplies),
              )
            : ListView.builder(
                shrinkWrap: true,
                itemCount: matches.length,
                itemBuilder: (context, i) {
                  final reply = matches[i];
                  return ListTile(
                    key: Key('quickReply-${reply.shortcut}'),
                    dense: true,
                    selected: i == index,
                    leading: Text(
                      '/${reply.shortcut}',
                      style: theme.textTheme.labelLarge,
                    ),
                    title: Text(
                      reply.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(
                      reply.body,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    onTap: () => onPick(reply),
                  );
                },
              ),
      ),
    );
  }
}
