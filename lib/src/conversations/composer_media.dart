import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import 'presentation.dart';

/// Voice button: tap to start (then send from the bar), or hold to talk and release to send.
class VoiceButton extends StatelessWidget {
  const VoiceButton({
    super.key,
    required this.enabled,
    required this.tooltip,
    required this.onStart,
    required this.onRelease,
  });

  final bool enabled;
  final String tooltip;
  final void Function({required bool hold}) onStart;
  final VoidCallback onRelease;

  @override
  Widget build(BuildContext context) {
    // The tooltip is hover-only: its own long-press recognizer would win the hold gesture.
    return GestureDetector(
      onLongPressStart: enabled ? (_) => onStart(hold: true) : null,
      onLongPressEnd: enabled ? (_) => onRelease() : null,
      child: Tooltip(
        message: tooltip,
        triggerMode: TooltipTriggerMode.manual,
        child: IconButton(
          key: const Key('voiceRecord'),
          icon: const Icon(Icons.mic_none),
          onPressed: enabled ? () => onStart(hold: false) : null,
        ),
      ),
    );
  }
}

/// Replaces the text row while recording: cancel, timer and send.
class RecordingBar extends StatelessWidget {
  const RecordingBar({
    super.key,
    required this.elapsed,
    required this.onCancel,
    required this.onSend,
  });

  final Duration elapsed;
  final VoidCallback onCancel;
  final VoidCallback onSend;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    return Row(
      key: const Key('recordingBar'),
      children: [
        IconButton(
          key: const Key('voiceCancel'),
          tooltip: l.voiceCancel,
          icon: const Icon(Icons.delete_outline),
          onPressed: onCancel,
        ),
        Icon(Icons.fiber_manual_record, size: 14, color: scheme.error),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            '${l.voiceRecording} ${formatDuration(elapsed)}',
            key: const Key('recordingTimer'),
          ),
        ),
        IconButton.filled(
          key: const Key('voiceSend'),
          tooltip: l.voiceSend,
          icon: const Icon(Icons.send),
          onPressed: onSend,
        ),
      ],
    );
  }
}
