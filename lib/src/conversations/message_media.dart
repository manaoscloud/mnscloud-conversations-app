import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../core/api_client.dart';
import '../core/media_platform.dart';
import 'inbox_controller.dart';
import 'models.dart';
import 'presentation.dart';

typedef AttachmentLoader =
    Future<({Uint8List bytes, String? contentType})> Function(
      String messageUuid,
    );

/// Antivirus status reported by the attachment proxy (`409 FILE_SCAN_PENDING` /
/// `422 FILE_SCAN_INFECTED`).
enum MediaScanError { pending, infected, unavailable }

/// Maps a proxy [ApiException] to its antivirus state, or null for any other error.
MediaScanError? mediaScanErrorOf(Object? error) {
  if (error is! ApiException) return null;
  if (error.code == fileScanPendingCode ||
      (error.status == 409 && error.code == null)) {
    return MediaScanError.pending;
  }
  if (error.code == fileScanUnavailableCode) {
    return MediaScanError.unavailable;
  }
  if (error.code == fileInfectedCode ||
      (error.status == 422 && error.code == null)) {
    return MediaScanError.infected;
  }
  return null;
}

/// The media part of a message bubble: image thumbnail, audio player, file chip, antivirus scan
/// states ("Verificando antivírus…", "Arquivo bloqueado pelo antivírus"), or the import states
/// ("Baixando mídia…", "Mídia indisponível"). Bytes come through the authenticated proxy
/// ([AttachmentLoader]); nothing is stored outside memory.
class MessageMedia extends StatelessWidget {
  const MessageMedia({
    super.key,
    required this.message,
    required this.load,
    required this.color,
  });

  final MessageItem message;
  final AttachmentLoader load;
  final Color color;

  /// Whether the bubble still shows the text body next to the media: a caption yes, the fallback
  /// label of audio, of an import in progress, of a failed import, or of a scan-blocked media no.
  static bool showsBody(MessageItem message) {
    if (!message.isMediaKind) return true;
    final media = message.media;
    // Inbound bodies of media are the driver's label ("[image]"), a fallback for text-only views:
    // the media itself is shown instead. Only an attendant's caption stays visible.
    if (media != null) {
      return message.direction == MessageDirection.outbound &&
          !media.isAudio &&
          message.body.trim().isNotEmpty;
    }
    return !(message.mediaImporting ||
        message.mediaUnavailable ||
        message.mediaScanPending ||
        message.mediaScanInfected ||
        message.mediaScanUnavailable);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    if (message.mediaImporting) {
      return _StateRow(
        key: Key('mediaPending-${message.uuid}'),
        icon: const SizedBox(
          width: 16,
          height: 16,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
        text: l.mediaDownloading,
        color: color,
      );
    }
    if (message.mediaScanPending) {
      return _ScanPendingRow(
        key: Key('mediaScanPending-${message.uuid}'),
        color: color,
      );
    }
    if (message.mediaScanInfected) {
      return _ScanInfectedRow(key: Key('mediaScanInfected-${message.uuid}'));
    }
    if (message.mediaScanUnavailable) {
      return _ScanInfectedRow(
        key: Key('mediaScanUnavailable-${message.uuid}'),
        unavailable: true,
      );
    }
    final media = message.media;
    if (media == null) {
      if (message.mediaUnavailable) {
        return _StateRow(
          key: Key('mediaFailed-${message.uuid}'),
          icon: Icon(Icons.broken_image_outlined, size: 18, color: color),
          text: switch (message.error) {
            'file_too_large' || 'media_too_large' => l.noticeFileScanTooLarge,
            'infected' => l.noticeFileInfected,
            'media_infected' => l.mediaScanInfected,
            'rejected' || 'media_invalid' => l.noticeFileScanRejected,
            _ => l.mediaUnavailable,
          },
          color: color,
        );
      }
      return const SizedBox.shrink();
    }
    if (media.isImage) {
      return _ImageThumb(
        message: message,
        media: media,
        load: load,
        color: color,
      );
    }
    if (media.isAudio) {
      return AudioMessage(
        key: Key('audio-${message.uuid}'),
        message: message,
        media: media,
        load: load,
        color: color,
      );
    }
    return _FileChip(
      key: Key('file-${message.uuid}'),
      message: message,
      media: media,
      load: load,
      color: color,
      textStyle: theme.textTheme.bodyMedium?.copyWith(color: color),
    );
  }
}

class _StateRow extends StatelessWidget {
  const _StateRow({
    super.key,
    required this.icon,
    required this.text,
    required this.color,
  });

  final Widget icon;
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          icon,
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              text,
              style: Theme.of(context).textTheme.bodyMedium
                  ?.copyWith(color: color, fontStyle: FontStyle.italic),
            ),
          ),
        ],
      ),
    );
  }
}

class _ScanPendingRow extends StatelessWidget {
  const _ScanPendingRow({super.key, required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    return _StateRow(
      icon: const SizedBox(
        width: 16,
        height: 16,
        child: CircularProgressIndicator(strokeWidth: 2),
      ),
      text: l.mediaScanPending,
      color: color,
    );
  }
}

class _ScanInfectedRow extends StatelessWidget {
  const _ScanInfectedRow({super.key, this.unavailable = false});

  final bool unavailable;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 4),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: scheme.errorContainer,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: scheme.error.withValues(alpha: 0.4)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.warning_amber_rounded,
            size: 18,
            color: scheme.onErrorContainer,
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              unavailable ? l.mediaScanUnavailable : l.mediaScanInfected,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: scheme.onErrorContainer,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Thumbnail of an image message; a tap opens the full-size viewer.
class _ImageThumb extends StatefulWidget {
  const _ImageThumb({
    required this.message,
    required this.media,
    required this.load,
    required this.color,
  });

  final MessageItem message;
  final MediaInfo media;
  final AttachmentLoader load;
  final Color color;

  @override
  State<_ImageThumb> createState() => _ImageThumbState();
}

class _ImageThumbState extends State<_ImageThumb> {
  late Future<({Uint8List bytes, String? contentType})> _bytes = widget.load(
    widget.message.uuid,
  );

  @override
  void didUpdateWidget(_ImageThumb oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.message.uuid != widget.message.uuid ||
        oldWidget.message.mediaScanState != widget.message.mediaScanState) {
      _bytes = widget.load(widget.message.uuid);
    }
  }

  void _retry() => setState(() => _bytes = widget.load(widget.message.uuid));

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    return FutureBuilder<({Uint8List bytes, String? contentType})>(
      future: _bytes,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          final scanError = mediaScanErrorOf(snapshot.error);
          if (scanError == MediaScanError.pending) {
            return _ScanPendingRow(
              key: Key('mediaScanPending-${widget.message.uuid}'),
              color: widget.color,
            );
          }
          if (scanError == MediaScanError.infected) {
            return _ScanInfectedRow(
              key: Key('mediaScanInfected-${widget.message.uuid}'),
            );
          }
          if (scanError == MediaScanError.unavailable) {
            return _ScanInfectedRow(
              key: Key('mediaScanUnavailable-${widget.message.uuid}'),
              unavailable: true,
            );
          }
          return InkWell(
            key: Key('imageRetry-${widget.message.uuid}'),
            onTap: _retry,
            child: _StateRow(
              icon: Icon(
                Icons.broken_image_outlined,
                size: 18,
                color: widget.color,
              ),
              text: l.mediaLoadFailed,
              color: widget.color,
            ),
          );
        }
        final data = snapshot.data;
        if (data == null) {
          return const SizedBox(
            width: 220,
            height: 140,
            child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
          );
        }
        return GestureDetector(
          key: Key('image-${widget.message.uuid}'),
          onTap: () => unawaited(
            showImageViewer(context, bytes: data.bytes, media: widget.media),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 260, maxHeight: 260),
              child: Image.memory(
                data.bytes,
                fit: BoxFit.cover,
                semanticLabel: widget.media.fileName,
                errorBuilder: (context, error, stack) => _StateRow(
                  icon: Icon(
                    Icons.broken_image_outlined,
                    size: 18,
                    color: widget.color,
                  ),
                  text: l.mediaLoadFailed,
                  color: widget.color,
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Full-size image with zoom, download and close.
Future<void> showImageViewer(
  BuildContext context, {
  required Uint8List bytes,
  required MediaInfo media,
}) {
  final l = AppLocalizations.of(context)!;
  return showDialog<void>(
    context: context,
    builder: (context) => Dialog.fullscreen(
      key: const Key('imageViewer'),
      backgroundColor: Colors.black,
      child: Stack(
        children: [
          Positioned.fill(
            child: InteractiveViewer(
              maxScale: 6,
              child: Center(
                child: Image.memory(bytes, semanticLabel: media.fileName),
              ),
            ),
          ),
          Positioned(
            top: 8,
            right: 8,
            child: Row(
              children: [
                IconButton(
                  key: const Key('imageDownload'),
                  tooltip: l.mediaDownload,
                  color: Colors.white,
                  icon: const Icon(Icons.download),
                  onPressed: () => mediaPlatform.saveFile(
                    bytes,
                    media.fileName,
                    media.contentType,
                  ),
                ),
                IconButton(
                  key: const Key('imageClose'),
                  tooltip: l.mediaClose,
                  color: Colors.white,
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

/// File chip (document, video, anything that is not image or audio): name and size; a tap
/// downloads through the proxy.
class _FileChip extends StatefulWidget {
  const _FileChip({
    super.key,
    required this.message,
    required this.media,
    required this.load,
    required this.color,
    this.textStyle,
  });

  final MessageItem message;
  final MediaInfo media;
  final AttachmentLoader load;
  final Color color;
  final TextStyle? textStyle;

  @override
  State<_FileChip> createState() => _FileChipState();
}

class _FileChipState extends State<_FileChip> {
  bool _busy = false;
  bool _failed = false;
  MediaScanError? _scanError;

  @override
  void didUpdateWidget(_FileChip oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.message.uuid != widget.message.uuid ||
        oldWidget.message.mediaScanState != widget.message.mediaScanState) {
      _scanError = null;
      _failed = false;
    }
  }

  Future<void> _download() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _failed = false;
      _scanError = null;
    });
    try {
      final data = await widget.load(widget.message.uuid);
      mediaPlatform.saveFile(
        data.bytes,
        widget.media.fileName,
        widget.media.contentType,
      );
    } catch (error) {
      if (mounted) {
        final scanError = mediaScanErrorOf(error);
        setState(() {
          _scanError = scanError;
          _failed = scanError == null;
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_scanError == MediaScanError.pending) {
      return _ScanPendingRow(
        key: Key('mediaScanPending-${widget.message.uuid}'),
        color: widget.color,
      );
    }
    if (_scanError == MediaScanError.infected) {
      return _ScanInfectedRow(
        key: Key('mediaScanInfected-${widget.message.uuid}'),
      );
    }
    if (_scanError == MediaScanError.unavailable) {
      return _ScanInfectedRow(
        key: Key('mediaScanUnavailable-${widget.message.uuid}'),
        unavailable: true,
      );
    }
    final l = AppLocalizations.of(context)!;
    final media = widget.media;
    final icon = media.isVideo
        ? Icons.videocam_outlined
        : media.contentType == 'application/pdf'
        ? Icons.picture_as_pdf_outlined
        : Icons.insert_drive_file_outlined;
    return InkWell(
      key: Key('fileChip-${widget.message.uuid}'),
      borderRadius: BorderRadius.circular(8),
      onTap: () => unawaited(_download()),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: widget.color),
            const SizedBox(width: 8),
            Flexible(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    media.fileName,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: widget.textStyle,
                  ),
                  Text(
                    _failed ? l.mediaLoadFailed : formatBytes(media.size),
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: _failed
                          ? Theme.of(context).colorScheme.error
                          : widget.color.withValues(alpha: 0.7),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            _busy
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Icon(Icons.download, size: 18, color: widget.color),
          ],
        ),
      ),
    );
  }
}

/// Audio player of a voice note or audio file: play/pause, progress and duration. The bytes are
/// fetched on the first play, not for every audio message in the thread.
class AudioMessage extends StatefulWidget {
  const AudioMessage({
    super.key,
    required this.message,
    required this.media,
    required this.load,
    required this.color,
  });

  final MessageItem message;
  final MediaInfo media;
  final AttachmentLoader load;
  final Color color;

  @override
  State<AudioMessage> createState() => _AudioMessageState();
}

class _AudioMessageState extends State<AudioMessage> {
  AudioClip? _clip;
  StreamSubscription<void>? _sub;
  bool _loading = false;
  bool _failed = false;
  MediaScanError? _scanError;

  @override
  void didUpdateWidget(AudioMessage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.message.uuid != widget.message.uuid ||
        oldWidget.message.mediaScanState != widget.message.mediaScanState) {
      _scanError = null;
      _failed = false;
    }
  }

  @override
  void dispose() {
    unawaited(_sub?.cancel());
    _clip?.dispose();
    super.dispose();
  }

  Future<void> _toggle() async {
    final clip = _clip;
    if (clip != null) {
      if (clip.playing) {
        clip.pause();
      } else {
        await clip.play();
      }
      return;
    }
    if (_loading) return;
    setState(() {
      _loading = true;
      _failed = false;
      _scanError = null;
    });
    try {
      final data = await widget.load(widget.message.uuid);
      if (!mounted) return;
      final opened = mediaPlatform.openAudio(
        data.bytes,
        data.contentType ?? widget.media.contentType,
      );
      _clip = opened;
      _sub = opened.changes.listen((_) {
        if (mounted) setState(() {});
      });
      setState(() => _loading = false);
      await opened.play();
    } catch (error) {
      if (mounted) {
        final scanError = mediaScanErrorOf(error);
        setState(() {
          _loading = false;
          _scanError = scanError;
          _failed = scanError == null;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_scanError == MediaScanError.pending) {
      return _ScanPendingRow(
        key: Key('mediaScanPending-${widget.message.uuid}'),
        color: widget.color,
      );
    }
    if (_scanError == MediaScanError.infected) {
      return _ScanInfectedRow(
        key: Key('mediaScanInfected-${widget.message.uuid}'),
      );
    }
    if (_scanError == MediaScanError.unavailable) {
      return _ScanInfectedRow(
        key: Key('mediaScanUnavailable-${widget.message.uuid}'),
        unavailable: true,
      );
    }
    final l = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final clip = _clip;
    final known = widget.media.durationMs == null
        ? null
        : Duration(milliseconds: widget.media.durationMs!);
    final total = clip?.duration ?? known;
    final position = clip?.position ?? Duration.zero;
    final progress = total == null || total.inMilliseconds == 0
        ? 0.0
        : (position.inMilliseconds / total.inMilliseconds).clamp(0.0, 1.0);
    final playing = clip?.playing ?? false;
    final failed = _failed || (clip?.failed ?? false);
    return ConstrainedBox(
      constraints: const BoxConstraints(minWidth: 200, maxWidth: 280),
      child: Row(
        children: [
          IconButton(
            key: Key('audioToggle-${widget.message.uuid}'),
            tooltip: playing ? l.mediaPause : l.mediaPlay,
            color: widget.color,
            icon: _loading
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Icon(playing ? Icons.pause_circle : Icons.play_circle),
            onPressed: () => unawaited(_toggle()),
          ),
          Expanded(
            child: failed
                ? Text(
                    l.mediaLoadFailed,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.error,
                    ),
                  )
                : LinearProgressIndicator(
                    key: Key('audioProgress-${widget.message.uuid}'),
                    value: progress,
                    color: widget.color,
                    backgroundColor: widget.color.withValues(alpha: 0.2),
                  ),
          ),
          const SizedBox(width: 8),
          Text(
            total == null
                ? '--:--'
                : formatDuration(
                    playing || position > Duration.zero ? position : total,
                  ),
            key: Key('audioTime-${widget.message.uuid}'),
            style: theme.textTheme.labelSmall?.copyWith(color: widget.color),
          ),
        ],
      ),
    );
  }
}

/// Binds [MessageMedia] to the controller's attachment cache.
AttachmentLoader attachmentLoaderOf(InboxController controller) =>
    controller.attachmentOf;
