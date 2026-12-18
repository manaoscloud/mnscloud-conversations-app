import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../l10n/app_localizations.dart';
import '../core/composer_activity.dart';
import '../core/media_platform.dart';
import 'composer_media.dart';
import 'inbox_controller.dart';
import 'models.dart';
import 'presentation.dart';
import 'quick_replies.dart';

bool composerCanAttach(ChannelCapabilities? capabilities) =>
    capabilities == null || capabilities.media;

bool composerShowsInteractiveControls(ChannelCapabilities? capabilities) =>
    capabilities == null || capabilities.interactive;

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
  Timer? _draftDebounce;
  bool _draftDirty = false;
  bool _restoringDraft = false;
  bool _draftLoadedForCurrent = false;

  // Quick replies list: opened by `/query` before the caret or by the toolbar button.
  bool _quickOpen = false;
  String _quickQuery = '';
  int _quickIndex = 0;
  int _quickStart = -1;

  @override
  void initState() {
    super.initState();
    _conversationUuid = widget.controller.selected?.uuid;
    _restoreDraft(_conversationUuid);
    _text.addListener(_onTextChanged);
    widget.controller.addListener(_onControllerChanged);
    // The App's `focus` command.
    _focusRequests = widget.controller.focusRequests.listen(
      (_) => _focus.requestFocus(),
    );
  }

  StreamSubscription<void>? _focusRequests;

  // Voice note in progress (the encoder keeps recording until stop or cancel).
  VoiceRecording? _recording;
  bool _starting = false;
  bool _holdMode = false;
  // Finger lifted while the microphone was still starting (permission prompt, quick press).
  bool _releasedWhileStarting = false;
  final Stopwatch _press = Stopwatch();
  Timer? _ticker;
  final Stopwatch _clock = Stopwatch();
  Duration _elapsed = Duration.zero;

  @override
  void dispose() {
    _flushDraftNow();
    _draftDebounce?.cancel();
    _abandonRecording();
    unawaited(_focusRequests?.cancel());
    widget.controller.removeListener(_onControllerChanged);
    _text.removeListener(_onTextChanged);
    composerActive.value = false;
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _restoreDraft(String? uuid) {
    _draftDebounce?.cancel();
    _draftDirty = false;
    if (uuid == null) {
      _draftLoadedForCurrent = false;
      return;
    }
    final offlineReady = widget.controller.offline?.ready ?? true;
    final saved = widget.controller.readDraft(uuid);
    _draftLoadedForCurrent = offlineReady;
    _restoringDraft = true;
    try {
      final value = saved ?? '';
      _text.value = TextEditingValue(
        text: value,
        selection: TextSelection.collapsed(offset: value.length),
      );
      composerActive.value = value.trim().isNotEmpty;
    } finally {
      _restoringDraft = false;
    }
  }

  void _flushDraftNow() {
    _draftDebounce?.cancel();
    _draftDebounce = null;
    final uuid = _conversationUuid;
    if (!_draftDirty || uuid == null) return;
    _draftDirty = false;
    unawaited(widget.controller.saveDraft(uuid, _text.text));
  }

  /// Another conversation was opened: persist the previous draft and restore the new one.
  void _onControllerChanged() {
    final uuid = widget.controller.selected?.uuid;
    if (uuid != _conversationUuid) {
      _flushDraftNow();
      _conversationUuid = uuid;
      _restoreDraft(uuid);
      _closeQuick();
      _discardRecording();
    } else if (uuid != null &&
        !_draftLoadedForCurrent &&
        !_draftDirty &&
        (widget.controller.offline?.ready ?? false) &&
        _text.text.isEmpty) {
      _restoreDraft(uuid);
    }
  }

  String? _sentText;

  void _onTextChanged() {
    composerActive.value = _text.text.trim().isNotEmpty;
    final echo = _sentText != null && _text.text.trim() == _sentText;
    // Typing anything else ends the echo guard (an empty field after the clear keeps it).
    if (!echo && _text.text.trim().isNotEmpty) _sentText = null;
    if (!_restoringDraft && _conversationUuid != null && !echo) {
      _draftDirty = true;
      final uuid = _conversationUuid!;
      final body = _text.text;
      _draftDebounce?.cancel();
      _draftDebounce = Timer(const Duration(milliseconds: 500), () {
        if (_conversationUuid != uuid) return;
        _draftDirty = false;
        unawaited(widget.controller.saveDraft(uuid, body));
      });
    }
    final selection = _text.selection;
    final caret = selection.isValid ? selection.baseOffset : _text.text.length;
    final token = slashTokenAt(_text.text, caret);
    if (token != null &&
        composerShowsInteractiveControls(
          widget.controller.selected?.channelCapabilities,
        )) {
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
    if (!composerShowsInteractiveControls(
      widget.controller.selected?.channelCapabilities,
    )) {
      return;
    }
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
    if (controller.isOffline && !controller.canQueueOffline) return;
    // A closed window only takes internal notes (the API refuses the reply anyway).
    if (controller.selected?.isWindowClosed() ?? false) {
      controller.setReplyKind(ReplyKind.note);
    }
    // The draft is saved before an online send: a failed or interrupted send keeps the text.
    _draftDebounce?.cancel();
    _draftDebounce = null;
    final uuid = _conversationUuid;
    final body = _text.text;
    // Queueing offline stores the item and removes the draft in one transaction: no extra save.
    if (_draftDirty && uuid != null && !controller.isOffline) {
      _draftDirty = false;
      await controller.saveDraft(uuid, body);
    }
    _draftDirty = false;
    final sent = await controller.send(body);
    if (sent && mounted) {
      // The text field may echo the sent text back after the clear: that is no draft.
      _sentText = body.trim();
      _draftDirty = false;
      _restoringDraft = true;
      try {
        _text.clear();
        composerActive.value = false;
      } finally {
        _restoringDraft = false;
      }
    }
  }

  // ---- Media (C5) ---------------------------------------------------------------------------

  /// What the file picker offers: images, PDF, audio, video and office/text documents. The API
  /// checks the real content signature; this only narrows the picker.
  static const _accept =
      'image/*,audio/*,video/mp4,application/pdf,.docx,.xlsx,.odt,.ods,.txt,.csv';

  /// Must run synchronously from the tap: the picker only opens on a user gesture.
  Future<void> _attach({bool camera = false}) async {
    final picked = await mediaPlatform.pickFile(
      accept: camera ? 'image/*' : _accept,
      capture: camera,
    );
    if (picked == null || !mounted) return;
    final sent = await widget.controller.sendMedia(
      bytes: picked.bytes,
      fileName: picked.name,
      contentType: picked.contentType,
      caption: _text.text,
    );
    if (sent && mounted) _text.clear();
  }

  /// Starts a voice note from the tap (or the press) itself so the microphone permission prompt
  /// belongs to the gesture. [hold] means it ends when the finger lifts.
  final GlobalKey _voiceKey = GlobalKey();

  Future<void> _startVoice({bool hold = false}) async {
    if (_recording != null || _starting) return;
    _starting = true;
    _releasedWhileStarting = false;
    _press
      ..reset()
      ..start();
    final controller = widget.controller;
    try {
      final recording = await mediaPlatform.startRecording();
      if (!mounted) {
        await recording.cancel();
        return;
      }
      final released = hold && _releasedWhileStarting;
      if (released) {
        // The finger is already up: a quick press is dropped, a long one is sent (>= 1 s).
        if (_press.elapsed < const Duration(seconds: 1)) {
          await recording.cancel();
          return;
        }
        _recording = recording;
        _starting = false;
        unawaited(_finishVoice());
        return;
      }
      _clock
        ..reset()
        ..start();
      _ticker = Timer.periodic(const Duration(milliseconds: 250), (_) {
        if (mounted) setState(() => _elapsed = _clock.elapsed);
      });
      setState(() {
        _recording = recording;
        _holdMode = hold;
        _elapsed = Duration.zero;
      });
    } on MicrophoneDenied {
      controller.announce(InboxNotice.micDenied);
    } on VoiceUnsupported {
      controller.announce(InboxNotice.voiceUnsupported);
    } finally {
      _starting = false;
      _press.stop();
    }
  }

  void _resetRecording() {
    _ticker?.cancel();
    _ticker = null;
    _clock.stop();
    _recording = null;
    _holdMode = false;
  }

  /// Stops and drops a recording without touching state (dispose).
  void _abandonRecording() {
    final recording = _recording;
    _resetRecording();
    if (recording != null) unawaited(recording.cancel());
  }

  /// Throws the recording away (cancel button, another conversation).
  void _discardRecording() {
    if (_recording == null) return;
    _abandonRecording();
    if (mounted) setState(() {});
  }

  /// Ends the recording and sends it as a voice note (`voice=1`, `durationMs`).
  Future<void> _finishVoice() async {
    final recording = _recording;
    if (recording == null) return;
    setState(_resetRecording);
    final controller = widget.controller;
    final VoiceClip clip;
    try {
      clip = await recording.stop();
    } catch (_) {
      controller.announce(InboxNotice.voiceUnsupported);
      return;
    }
    // A tap by mistake is not a message.
    if (clip.durationMs < 600 || clip.bytes.isEmpty) return;
    final stamp = DateTime.now().millisecondsSinceEpoch;
    await controller.sendMedia(
      bytes: clip.bytes,
      fileName: 'voice-$stamp.ogg',
      contentType: 'audio/ogg',
      voice: true,
      durationMs: clip.durationMs,
    );
  }

  List<Widget> _attachButtons(
    AppLocalizations l,
    InboxController controller,
    bool blocked,
  ) {
    final offline = controller.isOffline;
    final disabled = blocked || offline || controller.uploading;
    if (!composerCanAttach(controller.selected?.channelCapabilities)) {
      return const [];
    }
    final narrow = MediaQuery.sizeOf(context).width < 600;
    final fileTip = offline
        ? l.offlineActionDisabled
        : blocked
        ? l.attachDisabled
        : l.attachFile;
    final photoTip = offline
        ? l.offlineActionDisabled
        : blocked
        ? l.attachDisabled
        : l.attachPhoto;
    return [
      IconButton(
        key: const Key('attachFile'),
        tooltip: fileTip,
        icon: const Icon(Icons.attach_file),
        onPressed: disabled ? null : () => unawaited(_attach()),
      ),
      // Phones: the camera through `capture`; desktops just get the image picker above.
      if (narrow)
        IconButton(
          key: const Key('attachPhoto'),
          tooltip: photoTip,
          icon: const Icon(Icons.photo_camera_outlined),
          onPressed: disabled ? null : () => unawaited(_attach(camera: true)),
        ),
    ];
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
                if (_quickOpen &&
                    composerShowsInteractiveControls(
                      conversation.channelCapabilities,
                    ))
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
                    if (composerShowsInteractiveControls(
                      conversation.channelCapabilities,
                    ))
                      IconButton(
                        key: const Key('quickReplies'),
                        tooltip: l.quickReplies,
                        icon: const Icon(Icons.bolt),
                        onPressed: _toggleQuick,
                      ),
                  ],
                ),
                const SizedBox(height: 4),
                if (controller.uploading)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Column(
                      key: const Key('uploadProgress'),
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(l.uploadingFile, style: theme.textTheme.bodySmall),
                        const SizedBox(height: 4),
                        const LinearProgressIndicator(),
                      ],
                    ),
                  ),
                Row(
                  crossAxisAlignment: _recording != null
                      ? CrossAxisAlignment.center
                      : CrossAxisAlignment.end,
                  children: [
                    if (_recording != null)
                      Expanded(
                        child: RecordingBar(
                          elapsed: _elapsed,
                          onCancel: _discardRecording,
                          onSend: () => unawaited(_finishVoice()),
                        ),
                      )
                    else ...[
                      ..._attachButtons(l, controller, closed || note),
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
                    ],
                    // The same element stays mounted while a hold-to-talk recording starts, or
                    // the release of the finger would never reach it.
                    if (mediaPlatform.canRecordVoice &&
                        composerCanAttach(conversation.channelCapabilities) &&
                        (_recording == null || _holdMode))
                      VoiceButton(
                        key: _voiceKey,
                        enabled:
                            !(closed || note || controller.isOffline) &&
                            !controller.uploading,
                        tooltip: controller.isOffline
                            ? l.offlineActionDisabled
                            : (closed || note)
                            ? l.attachDisabled
                            : l.voiceRecord,
                        onStart: ({required bool hold}) =>
                            unawaited(_startVoice(hold: hold)),
                        onRelease: () {
                          if (_holdMode) {
                            unawaited(_finishVoice());
                          } else if (_starting) {
                            _releasedWhileStarting = true;
                          }
                        },
                      ),
                    if (_recording == null)
                      IconButton.filled(
                        key: const Key('sendMessage'),
                        tooltip:
                            controller.isOffline && !controller.canQueueOffline
                            ? l.offlineActionDisabled
                            : l.send,
                        icon: controller.sending
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.send),
                        onPressed:
                            controller.sending ||
                                (controller.isOffline &&
                                    !controller.canQueueOffline)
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
