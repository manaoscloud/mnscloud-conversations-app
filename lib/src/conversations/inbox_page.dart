import 'dart:async';

import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../core/browser.dart' as browser;
import '../offline/offline_widgets.dart';
import 'contact_panel.dart';
import 'conversation_list.dart';
import 'inbox_controller.dart';
import 'thread_pane.dart';

/// Width classes of the inbox (the width of the page, not of the window):
/// narrow < 720 px (one pane), medium < 1100 px (list and thread), wide (list, thread, contact).
enum InboxLayout { narrow, medium, wide }

InboxLayout inboxLayoutFor(double width) {
  if (width < 720) return InboxLayout.narrow;
  if (width < 1100) return InboxLayout.medium;
  return InboxLayout.wide;
}

/// The attendant's workspace. On a phone one pane at a time (list, then thread with the contact
/// in a bottom sheet); on a desktop three panes side by side.
class InboxPage extends StatefulWidget {
  const InboxPage({super.key, required this.controller, this.openInApp});

  final InboxController controller;

  /// Opens an App path in a new tab (the contact panel link); default: the browser.
  final void Function(String path)? openInApp;

  @override
  State<InboxPage> createState() => _InboxPageState();
}

class _InboxPageState extends State<InboxPage> {
  StreamSubscription<InboxEvent>? _events;
  void Function()? _stopVisibility;

  @override
  void initState() {
    super.initState();
    _events = widget.controller.events.listen(_showNotice);
    _stopVisibility = browser.listenVisibility(
      widget.controller.visibilityChanged,
    );
    unawaited(widget.controller.init());
  }

  @override
  void dispose() {
    _stopVisibility?.call();
    unawaited(_events?.cancel());
    super.dispose();
  }

  void _showNotice(InboxEvent event) {
    if (!mounted) return;
    final l = AppLocalizations.of(context)!;
    final text = switch (event.notice) {
      InboxNotice.loadListFailed => l.loadListFailed,
      InboxNotice.loadThreadFailed => l.loadThreadFailed,
      InboxNotice.sendFailed => l.sendFailed,
      InboxNotice.windowClosed => l.windowClosedError,
      InboxNotice.conflict => l.conflictReloaded,
      InboxNotice.actionFailed => l.actionFailed,
      InboxNotice.taken => l.toastTaken,
      InboxNotice.closed => l.toastClosed,
      InboxNotice.reopened => l.toastReopened,
      InboxNotice.snoozed => l.toastSnoozed,
      InboxNotice.priorityChanged => l.toastPriority,
      InboxNotice.transferred => l.toastTransferred(event.detail ?? ''),
      InboxNotice.accepted => l.toastAccepted,
      InboxNotice.offerNotYours => l.toastOfferNotYours,
      InboxNotice.storageUnavailable => l.noticeStorageUnavailable,
      InboxNotice.uploadFailed => l.noticeUploadFailed,
      InboxNotice.mediaTooLarge => l.noticeMediaTooLarge(
        event.detail ?? '16 MB',
      ),
      InboxNotice.micDenied => l.noticeMicDenied,
      InboxNotice.voiceUnsupported => l.noticeVoiceUnsupported,
      InboxNotice.fileInfected => l.noticeFileInfected,
      InboxNotice.fileScanTooLarge => l.noticeFileScanTooLarge,
      InboxNotice.fileScanRejected => l.noticeFileScanRejected,
      InboxNotice.scanUnavailable => l.noticeScanUnavailable,
      InboxNotice.outboxFull => l.noticeOutboxFull(
        int.tryParse(event.detail ?? '') ?? 50,
      ),
    };
    final messenger = ScaffoldMessenger.maybeOf(context);
    messenger
      ?..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _openContactSheet() async {
    final conversation = widget.controller.selected;
    if (conversation == null) return;
    await showContactSheet(context, conversation, openInApp: widget.openInApp);
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    return LayoutBuilder(
      builder: (context, constraints) {
        final layout = inboxLayoutFor(constraints.maxWidth);
        return ListenableBuilder(
          listenable: controller,
          builder: (context, _) {
            final selected = controller.selected;
            final Widget content;
            switch (layout) {
              case InboxLayout.narrow:
                content = PopScope(
                  canPop: selected == null,
                  onPopInvokedWithResult: (didPop, _) {
                    if (!didPop) controller.closeThread();
                  },
                  child: selected == null
                      ? ConversationListPane(controller: controller)
                      : ThreadPane(
                          controller: controller,
                          onBack: controller.closeThread,
                          onShowContact: () => unawaited(_openContactSheet()),
                        ),
                );
              case InboxLayout.medium:
                content = Row(
                  children: [
                    SizedBox(
                      width: 340,
                      child: ConversationListPane(controller: controller),
                    ),
                    const VerticalDivider(width: 1),
                    Expanded(
                      child: ThreadPane(
                        controller: controller,
                        onShowContact: selected == null
                            ? null
                            : () => unawaited(_openContactSheet()),
                      ),
                    ),
                  ],
                );
              case InboxLayout.wide:
                content = Row(
                  children: [
                    SizedBox(
                      width: 360,
                      child: ConversationListPane(controller: controller),
                    ),
                    const VerticalDivider(width: 1),
                    Expanded(child: ThreadPane(controller: controller)),
                    if (selected != null) ...[
                      const VerticalDivider(width: 1),
                      SizedBox(
                        width: 320,
                        child: ContactPanel(
                          conversation: selected,
                          openInApp: widget.openInApp,
                        ),
                      ),
                    ],
                  ],
                );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                OfflineStatusBanner(controller: controller),
                Expanded(child: content),
              ],
            );
          },
        );
      },
    );
  }
}
