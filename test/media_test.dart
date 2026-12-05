import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mnscloud_conversations_app/src/conversations/conversations_api.dart';
import 'package:mnscloud_conversations_app/src/conversations/inbox_controller.dart';
import 'package:mnscloud_conversations_app/src/conversations/models.dart';
import 'package:mnscloud_conversations_app/src/core/api_client.dart';
import 'package:mnscloud_conversations_app/src/core/media_platform.dart';

import 'support/fake_backend.dart';
import 'support/fake_media.dart';
import 'support/test_app.dart';

const phone = Size(390, 844);
const desktop = Size(1280, 800);

// 1x1 transparent PNG.
final pngBytes = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
);

Map<String, Object?> mediaJson({
  String key = 'tenants/t1/conversations/messages/attachments/2026/12/u-v1.png',
  String fileName = 'foto.png',
  String contentType = 'image/png',
  int size = 68,
  int? durationMs,
  int voice = 0,
}) => {
  'storageBucketUUID': 'b1',
  'key': key,
  'fileName': fileName,
  'contentType': contentType,
  'size': size,
  'sha256': 'abc',
  'durationMs': durationMs,
  'voice': voice,
};

Map<String, Object?> mediaMessage(
  String uuid,
  String kind, {
  Map<String, Object?>? media,
  String importState = 'none',
  String direction = 'inbound',
  String delivery = 'received',
  String body = '[mídia]',
  String sentAt = '2026-12-04T15:10:00Z',
}) => {
  ...messageJson(
    uuid,
    body,
    kind: kind,
    direction: direction,
    delivery: delivery,
    sentAt: sentAt,
  ),
  'CnmMediaJson': media,
  'CnmMediaImportState': importState,
};

FakeBackend mediaBackend(List<Object?> messages) {
  final backend = inboxBackend();
  backend.json('GET', 'conversations/c1/messages', listBody(messages));
  return backend;
}

Future<void> openC1(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('conversation-c1')));
  // Not pumpAndSettle: a pending media row keeps a spinner running forever.
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  late FakeMediaPlatform platform;
  late MediaPlatform original;

  setUp(() {
    original = mediaPlatform;
    platform = FakeMediaPlatform();
    mediaPlatform = platform;
  });
  tearDown(() => mediaPlatform = original);

  group('MediaInfo and message parsing', () {
    test('reads the CnmMediaJson object, voice flag included', () {
      final media = MediaInfo.fromJson(
        mediaJson(
          contentType: 'audio/ogg',
          fileName: 'voice.ogg',
          durationMs: 4200,
          voice: 1,
        ),
      )!;
      expect(media.key, startsWith('tenants/t1/conversations/'));
      expect(media.voice, isTrue);
      expect(media.durationMs, 4200);
      expect(media.kind, 'audio');
      expect(media.toJson()['voice'], 1);
      expect(media.toJson()['storageBucketUUID'], 'b1');
    });

    test('accepts the column as JSON text and ignores garbage', () {
      expect(MediaInfo.fromJson(jsonEncode(mediaJson()))?.fileName, 'foto.png');
      expect(MediaInfo.fromJson('not json'), isNull);
      expect(MediaInfo.fromJson(null), isNull);
      expect(MediaInfo.fromJson({'fileName': 'x'}), isNull);
    });

    test('maps content types to the message kinds', () {
      MediaInfo of(String type) =>
          MediaInfo.fromJson(mediaJson(contentType: type))!;
      expect(of('image/webp').kind, 'image');
      expect(of('video/mp4').kind, 'video');
      expect(of('application/pdf').kind, 'document');
      expect(of('text/csv').kind, 'document');
    });

    test('a message carries media and the import state', () {
      final done = MessageItem.fromJson(
        mediaMessage('m1', 'image', media: mediaJson(), importState: 'done'),
      )!;
      expect(done.hasMedia, isTrue);
      expect(done.mediaImporting, isFalse);
      final pending = MessageItem.fromJson(
        mediaMessage('m2', 'audio', importState: 'pending'),
      )!;
      expect(pending.mediaImporting, isTrue);
      final failed = MessageItem.fromJson(
        mediaMessage('m3', 'video', importState: 'failed'),
      )!;
      expect(failed.mediaUnavailable, isTrue);
      final text = MessageItem.fromJson(messageJson('m4', 'oi'))!;
      expect(text.isMediaKind, isFalse);
      expect(text.importState, 'none');
    });
  });

  group('api', () {
    test(
      'uploadAttachment posts multipart with voice and durationMs',
      () async {
        final backend = FakeBackend();
        backend.json('POST', 'conversations/c1/attachments', {
          'data': {
            'media': mediaJson(
              contentType: 'audio/ogg',
              voice: 1,
              durationMs: 4200,
            ),
          },
        });
        final api = ConversationsApi(backend.api());
        final media = await api.uploadAttachment(
          'c1',
          bytes: Uint8List.fromList('OggS-voice'.codeUnits),
          fileName: 'voice.ogg',
          contentType: 'audio/ogg',
          voice: true,
          durationMs: 4200,
        );
        expect(media.voice, isTrue);
        final request = backend
            .where('POST', 'conversations/c1/attachments')
            .single;
        expect(
          request.headers['content-type'],
          startsWith('multipart/form-data'),
        );
        expect(request.headers['X-CSRF-Token'], 'csrf-token-1');
        expect(request.body, contains('name="file"'));
        expect(request.body, contains('filename="voice.ogg"'));
        expect(request.body, contains('name="voice"'));
        expect(request.body, contains('name="durationMs"'));
        expect(request.body, contains('OggS-voice'));
      },
    );

    test('a plain file sends neither voice nor durationMs', () async {
      final backend = FakeBackend();
      backend.json('POST', 'conversations/c1/attachments', {
        'data': {'media': mediaJson()},
      });
      await ConversationsApi(backend.api()).uploadAttachment(
        'c1',
        bytes: Uint8List.fromList('abc'.codeUnits),
        fileName: 'foto.png',
        contentType: 'image/png',
      );
      final body = backend.requests.single.body;
      expect(body, isNot(contains('name="voice"')));
      expect(body, isNot(contains('name="durationMs"')));
    });

    test('an answer without media is an error', () async {
      final backend = FakeBackend();
      backend.json('POST', 'conversations/c1/attachments', {'data': {}});
      expect(
        ConversationsApi(backend.api())
            .uploadAttachment('c1', bytes: Uint8List(1), fileName: 'a.png'),
        throwsA(isA<ApiException>()),
      );
    });

    test(
      'sendMedia sends the media object back with the clientMessageId',
      () async {
        final backend = FakeBackend();
        backend.json('POST', 'conversations/c1/messages', {
          'status': 'success',
        });
        await ConversationsApi(backend.api()).sendMedia(
          'c1',
          kind: 'image',
          media: MediaInfo.fromJson(mediaJson())!,
          body: '  legenda ',
          clientMessageId: 'cid-1',
        );
        final json = backend.requests.single.json;
        expect(json['kind'], 'image');
        expect(json['body'], 'legenda');
        expect(json['clientMessageId'], 'cid-1');
        final media = json['media'] as Map<String, dynamic>;
        expect(media['key'], startsWith('tenants/t1/conversations/'));
        expect(media['storageBucketUUID'], 'b1');
        expect(media['voice'], 0);
      },
    );

    test('an empty caption is not sent', () async {
      final backend = FakeBackend();
      backend.json('POST', 'conversations/c1/messages', {'status': 'success'});
      await ConversationsApi(backend.api()).sendMedia(
        'c1',
        kind: 'document',
        media: MediaInfo.fromJson(mediaJson(contentType: 'application/pdf'))!,
        body: '  ',
        clientMessageId: 'cid-2',
      );
      expect(backend.requests.single.json.containsKey('body'), isFalse);
    });

    test('attachment fetches the proxy with the environment header', () async {
      final backend = FakeBackend();
      backend.on(
        'GET',
        'conversations/c1/messages/m1/attachment',
        (_) => http.Response.bytes(
          pngBytes,
          200,
          headers: {'content-type': 'image/png'},
        ),
      );
      final client = backend.api()..environmentUuid = 'env-1';
      final data = await ConversationsApi(client).attachment('c1', 'm1');
      expect(data.bytes, pngBytes);
      expect(data.contentType, 'image/png');
      expect(backend.requests.single.headers['X-Environment-UUID'], 'env-1');
    });

    test('an attachment error carries the API status', () async {
      final backend = FakeBackend();
      backend.json('GET', 'conversations/c1/messages/m1/attachment', {
        'code': 'CONVERSATION_NOT_FOUND',
      }, status: 404);
      expect(
        ConversationsApi(backend.api()).attachment('c1', 'm1'),
        throwsA(isA<ApiException>().having((e) => e.status, 'status', 404)),
      );
    });
  });

  group('controller sendMedia', () {
    Future<(InboxController, FakeBackend)> opened({
      Object? uploadAnswer,
      int uploadStatus = 200,
      Object? sendAnswer,
      int sendStatus = 200,
    }) async {
      final backend = inboxBackend();
      backend.json(
        'POST',
        'conversations/c1/attachments',
        uploadAnswer ??
            {
              'data': {'media': mediaJson()},
            },
        status: uploadStatus,
      );
      backend.json(
        'POST',
        'conversations/c1/messages',
        sendAnswer ?? {'status': 'success'},
        status: sendStatus,
      );
      final controller = controllerFor(backend);
      addTearDown(controller.dispose);
      await controller.loadList();
      await controller.select(controller.conversations.first);
      return (controller, backend);
    }

    Future<bool> send(InboxController c, {String? caption}) => c.sendMedia(
      bytes: Uint8List.fromList('abc'.codeUnits),
      fileName: 'foto.png',
      contentType: 'image/png',
      caption: caption,
    );

    test(
      'uploads, then sends the returned media, then reloads the thread',
      () async {
        final (controller, backend) = await opened();
        expect(await send(controller, caption: 'veja'), isTrue);
        expect(
          backend.where('POST', 'conversations/c1/attachments'),
          hasLength(1),
        );
        final sent = backend
            .where('POST', 'conversations/c1/messages')
            .single
            .json;
        expect(sent['kind'], 'image');
        expect(sent['body'], 'veja');
        expect((sent['media'] as Map)['key'], contains('/conversations/'));
        expect(controller.uploading, isFalse);
      },
    );

    test(
      'a failed send keeps the upload and the clientMessageId for the retry',
      () async {
        final (controller, backend) = await opened(
          sendAnswer: {'code': 'X'},
          sendStatus: 400,
        );
        expect(await send(controller), isFalse);
        backend.json('POST', 'conversations/c1/messages', {
          'status': 'success',
        });
        expect(await send(controller), isTrue);
        expect(
          backend.where('POST', 'conversations/c1/attachments'),
          hasLength(1),
        );
        final ids = backend
            .where('POST', 'conversations/c1/messages')
            .map((r) => r.json['clientMessageId'])
            .toSet();
        expect(ids, hasLength(1));
      },
    );

    test('storage unavailable is its own notice', () async {
      final (controller, _) = await opened(
        uploadAnswer: {'code': storageUnavailableCode},
        uploadStatus: 409,
      );
      final notices = <InboxNotice>[];
      controller.events.listen((e) => notices.add(e.notice));
      expect(await send(controller), isFalse);
      await Future<void>.delayed(Duration.zero);
      expect(notices, contains(InboxNotice.storageUnavailable));
    });

    for (final (code, status, notice) in [
      (fileInfectedCode, 422, InboxNotice.fileInfected),
      (fileScanTooLargeCode, 413, InboxNotice.fileScanTooLarge),
      (fileScanRejectedCode, 422, InboxNotice.fileScanRejected),
      (scanUnavailableCode, 503, InboxNotice.scanUnavailable),
    ]) {
      test('$code maps to its own notice', () async {
        final (controller, _) = await opened(
          uploadAnswer: {'code': code},
          uploadStatus: status,
        );
        final notices = <InboxNotice>[];
        controller.events.listen((e) => notices.add(e.notice));
        expect(await send(controller), isFalse);
        await Future<void>.delayed(Duration.zero);
        expect(notices, [notice]);
      });
    }

    test('a failed upload says so', () async {
      final (controller, _) = await opened(
        uploadAnswer: {'code': 'BOOM'},
        uploadStatus: 400,
      );
      final notices = <InboxNotice>[];
      controller.events.listen((e) => notices.add(e.notice));
      expect(await send(controller), isFalse);
      await Future<void>.delayed(Duration.zero);
      expect(notices, contains(InboxNotice.uploadFailed));
    });

    test('a closed window switches to notes', () async {
      final (controller, _) = await opened(
        sendAnswer: {'code': windowClosedCode},
        sendStatus: 409,
      );
      expect(await send(controller), isFalse);
      expect(controller.replyKind, ReplyKind.note);
    });

    test('files over 16 MiB are refused without a request', () async {
      final (controller, backend) = await opened();
      final ok = await controller.sendMedia(
        bytes: Uint8List(InboxController.maxUploadBytes + 1),
        fileName: 'big.pdf',
        contentType: 'application/pdf',
      );
      expect(ok, isFalse);
      expect(backend.where('POST', 'conversations/c1/attachments'), isEmpty);
    });

    test('attachmentOf caches the bytes in memory', () async {
      final (controller, backend) = await opened();
      backend.on(
        'GET',
        'conversations/c1/messages/m1/attachment',
        (_) => http.Response.bytes(pngBytes, 200),
      );
      await controller.attachmentOf('m1');
      await controller.attachmentOf('m1');
      expect(
        backend.where('GET', 'conversations/c1/messages/m1/attachment'),
        hasLength(1),
      );
    });
  });

  group('thread rendering', () {
    for (final size in [phone, desktop]) {
      final label = '${size.width.toInt()} px';

      testWidgets('image, audio, document, pending and failed at $label', (
        tester,
      ) async {
        final backend = mediaBackend([
          mediaMessage('m5', 'image', media: mediaJson(), importState: 'done'),
          mediaMessage(
            'm4',
            'audio',
            media: mediaJson(
              contentType: 'audio/ogg',
              fileName: 'voice.ogg',
              durationMs: 65000,
              voice: 1,
            ),
            importState: 'done',
          ),
          mediaMessage(
            'm3',
            'document',
            media: mediaJson(
              contentType: 'application/pdf',
              fileName: 'contrato.pdf',
              size: 2 * 1024 * 1024,
            ),
            direction: 'outbound',
            delivery: 'sent',
            body: 'Segue o contrato',
          ),
          mediaMessage('m2', 'video', importState: 'pending'),
          mediaMessage('m1', 'image', importState: 'failed'),
        ]);
        backend.on(
          'GET',
          'conversations/c1/messages/m5/attachment',
          (_) => http.Response.bytes(pngBytes, 200),
        );
        final controller = controllerFor(backend);
        addTearDown(controller.dispose);
        await pumpInbox(tester, controller, size: size);
        await openC1(tester);

        expect(find.byKey(const Key('image-m5')), findsOneWidget);
        expect(find.byKey(const Key('audio-m4')), findsOneWidget);
        expect(find.text('01:05'), findsOneWidget);
        expect(find.text('contrato.pdf'), findsOneWidget);
        expect(find.text('2.0 MB'), findsOneWidget);
        expect(find.text('Segue o contrato'), findsOneWidget);
        expect(find.text('Baixando mídia…'), findsOneWidget);
        expect(find.text('Mídia indisponível'), findsOneWidget);
        // The driver's label of a delivered media is not shown next to it.
        expect(find.text('[mídia]'), findsNothing);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('a failed media explains why from CnmError', (tester) async {
      final backend = mediaBackend([
        {
          ...mediaMessage('f1', 'image', importState: 'failed'),
          'CnmError': 'infected',
        },
        {
          ...mediaMessage('f2', 'image', importState: 'failed'),
          'CnmError': 'media_too_large',
        },
        {
          ...mediaMessage('f3', 'image', importState: 'failed'),
          'CnmError': 'rejected',
        },
        {
          ...mediaMessage('f4', 'image', importState: 'failed'),
          'CnmError': 'whatever',
        },
      ]);
      final controller = controllerFor(backend);
      addTearDown(controller.dispose);
      await pumpInbox(tester, controller);
      await openC1(tester);
      expect(find.text('Arquivo bloqueado pelo antivírus.'), findsOneWidget);
      expect(find.text('Arquivo grande demais.'), findsOneWidget);
      expect(
        find.text('Arquivo recusado pela verificação de segurança.'),
        findsOneWidget,
      );
      expect(find.text('Mídia indisponível'), findsOneWidget);
    });

    testWidgets('tapping the thumbnail opens the viewer with download', (
      tester,
    ) async {
      final backend = mediaBackend([
        mediaMessage('m5', 'image', media: mediaJson(), importState: 'done'),
      ]);
      backend.on(
        'GET',
        'conversations/c1/messages/m5/attachment',
        (_) => http.Response.bytes(pngBytes, 200),
      );
      final controller = controllerFor(backend);
      addTearDown(controller.dispose);
      await pumpInbox(tester, controller);
      await openC1(tester);

      // Let the codec decode the thumbnail (it runs outside the fake clock).
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 200)),
      );
      await tester.pump();
      await tester.tap(find.byKey(const Key('image-m5')));
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byKey(const Key('imageViewer')), findsOneWidget);
      await tester.tap(find.byKey(const Key('imageDownload')));
      expect(platform.saved.single.name, 'foto.png');
      await tester.tap(find.byKey(const Key('imageClose')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('imageViewer')), findsNothing);
    });

    testWidgets('the audio player fetches on the first play and toggles', (
      tester,
    ) async {
      final backend = mediaBackend([
        mediaMessage(
          'm4',
          'audio',
          media: mediaJson(
            contentType: 'audio/ogg',
            durationMs: 10000,
            voice: 1,
          ),
          importState: 'done',
        ),
      ]);
      backend.on(
        'GET',
        'conversations/c1/messages/m4/attachment',
        (_) => http.Response.bytes(Uint8List.fromList([1, 2, 3]), 200),
      );
      final controller = controllerFor(backend);
      addTearDown(controller.dispose);
      await pumpInbox(tester, controller);
      await openC1(tester);

      expect(
        backend.where('GET', 'conversations/c1/messages/m4/attachment'),
        isEmpty,
      );
      await tester.tap(find.byKey(const Key('audioToggle-m4')));
      await tester.pumpAndSettle();
      expect(platform.audios, hasLength(1));
      expect(platform.audios.single.playing, isTrue);
      expect(find.byTooltip('Pausar'), findsOneWidget);
      await tester.tap(find.byKey(const Key('audioToggle-m4')));
      await tester.pumpAndSettle();
      expect(platform.audios.single.playing, isFalse);
    });

    testWidgets('a document chip downloads through the proxy', (tester) async {
      final backend = mediaBackend([
        mediaMessage(
          'm3',
          'document',
          media: mediaJson(
            contentType: 'application/pdf',
            fileName: 'a.pdf',
            size: 3,
          ),
          importState: 'done',
        ),
      ]);
      backend.on(
        'GET',
        'conversations/c1/messages/m3/attachment',
        (_) => http.Response.bytes(Uint8List.fromList([1, 2, 3]), 200),
      );
      final controller = controllerFor(backend);
      addTearDown(controller.dispose);
      await pumpInbox(tester, controller);
      await openC1(tester);
      await tester.tap(find.byKey(const Key('fileChip-m3')));
      await tester.pumpAndSettle();
      expect(platform.saved.single, (name: 'a.pdf', size: 3));
    });
  });

  group('composer', () {
    Future<(InboxController, FakeBackend)> composerOpen(
      WidgetTester tester, {
      Size size = desktop,
      bool windowClosed = false,
    }) async {
      final backend = inboxBackend(
        mine: [
          conversationJson(
            'c1',
            assignedTo: 'user-1',
            windowEndsAt: windowClosed ? '2020-01-01T00:00:00Z' : null,
          ),
        ],
      );
      backend.json('POST', 'conversations/c1/attachments', {
        'data': {'media': mediaJson()},
      });
      backend.json('POST', 'conversations/c1/messages', {'status': 'success'});
      final controller = controllerFor(backend);
      addTearDown(controller.dispose);
      await pumpInbox(tester, controller, size: size);
      await openC1(tester);
      return (controller, backend);
    }

    for (final size in [phone, desktop]) {
      testWidgets(
        'attach uploads, then sends the media with the caption at ${size.width.toInt()} px',
        (tester) async {
          final (_, backend) = await composerOpen(tester, size: size);
          platform.next = PickedFile(
            bytes: Uint8List.fromList('abc'.codeUnits),
            name: 'foto.png',
            contentType: 'image/png',
          );
          await tester.enterText(
            find.byKey(const Key('composerField')),
            'olha',
          );
          await tester.tap(find.byKey(const Key('attachFile')));
          await tester.pumpAndSettle();

          expect(platform.lastCapture, isFalse);
          expect(platform.lastAccept, contains('application/pdf'));
          final sent = backend
              .where('POST', 'conversations/c1/messages')
              .single
              .json;
          expect(sent['kind'], 'image');
          expect(sent['body'], 'olha');
          expect(find.text('olha'), findsNothing);
        },
      );
    }

    testWidgets(
      'the camera button exists on phones only and asks for capture',
      (tester) async {
        final (_, backend) = await composerOpen(tester, size: phone);
        expect(find.byKey(const Key('attachPhoto')), findsOneWidget);
        platform.next = PickedFile(
          bytes: Uint8List.fromList('abc'.codeUnits),
          name: 'cam.jpg',
          contentType: 'image/jpeg',
        );
        await tester.tap(find.byKey(const Key('attachPhoto')));
        await tester.pumpAndSettle();
        expect(platform.lastCapture, isTrue);
        expect(platform.lastAccept, 'image/*');
        expect(
          backend.where('POST', 'conversations/c1/attachments'),
          hasLength(1),
        );
      },
    );

    testWidgets('no camera button on desktop', (tester) async {
      await composerOpen(tester);
      expect(find.byKey(const Key('attachPhoto')), findsNothing);
    });

    testWidgets('cancelling the picker sends nothing', (tester) async {
      final (_, backend) = await composerOpen(tester);
      platform.next = null;
      await tester.tap(find.byKey(const Key('attachFile')));
      await tester.pumpAndSettle();
      expect(backend.where('POST', 'conversations/c1/attachments'), isEmpty);
    });

    testWidgets(
      'record, then send uploads a voice note with voice=1 and durationMs',
      (tester) async {
        final (_, backend) = await composerOpen(tester);
        await tester.tap(find.byKey(const Key('voiceRecord')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('recordingBar')), findsOneWidget);
        expect(find.byKey(const Key('composerField')), findsNothing);
        expect(find.textContaining('00:00'), findsOneWidget);

        await tester.tap(find.byKey(const Key('voiceSend')));
        await tester.pumpAndSettle();
        expect(platform.recording.stopped, isTrue);
        final upload = backend
            .where('POST', 'conversations/c1/attachments')
            .single;
        expect(upload.body, contains('name="voice"'));
        expect(upload.body, contains('4200'));
        expect(upload.body, contains('filename="voice-'));
        expect(find.byKey(const Key('recordingBar')), findsNothing);
        expect(
          backend.where('POST', 'conversations/c1/messages'),
          hasLength(1),
        );
      },
    );

    testWidgets('cancel throws the recording away', (tester) async {
      final (_, backend) = await composerOpen(tester);
      await tester.tap(find.byKey(const Key('voiceRecord')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('voiceCancel')));
      await tester.pumpAndSettle();
      expect(platform.recording.cancelled, isTrue);
      expect(find.byKey(const Key('recordingBar')), findsNothing);
      expect(backend.where('POST', 'conversations/c1/attachments'), isEmpty);
    });

    testWidgets('a very short recording is dropped', (tester) async {
      final (_, backend) = await composerOpen(tester);
      platform.recording.durationMs = 200;
      await tester.tap(find.byKey(const Key('voiceRecord')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('voiceSend')));
      await tester.pumpAndSettle();
      expect(backend.where('POST', 'conversations/c1/attachments'), isEmpty);
    });

    testWidgets('hold to talk sends on release', (tester) async {
      final (_, backend) = await composerOpen(tester);
      final gesture = await tester.startGesture(
        tester.getCenter(find.byKey(const Key('voiceRecord'))),
      );
      await tester.pump(kLongPressTimeout + const Duration(milliseconds: 50));
      await tester.pump();
      expect(platform.startCount, 1);
      expect(find.byKey(const Key('recordingBar')), findsOneWidget);
      await gesture.up();
      await tester.pumpAndSettle();
      expect(
        backend.where('POST', 'conversations/c1/attachments'),
        hasLength(1),
      );
    });

    testWidgets(
      'a quick press released before the microphone is ready drops it',
      (tester) async {
        final (_, backend) = await composerOpen(tester);
        platform.startGate = Completer<void>();
        final gesture = await tester.startGesture(
          tester.getCenter(find.byKey(const Key('voiceRecord'))),
        );
        await tester.pump(kLongPressTimeout + const Duration(milliseconds: 50));
        await gesture.up();
        await tester.pump();
        platform.startGate!.complete();
        await tester.pumpAndSettle();
        expect(platform.recording.cancelled, isTrue);
        expect(find.byKey(const Key('recordingBar')), findsNothing);
        expect(backend.where('POST', 'conversations/c1/attachments'), isEmpty);
      },
    );

    testWidgets(
      'released during the permission prompt for over 1 s still sends',
      (tester) async {
        final (_, backend) = await composerOpen(tester);
        platform.startGate = Completer<void>();
        final gesture = await tester.startGesture(
          tester.getCenter(find.byKey(const Key('voiceRecord'))),
        );
        await tester.pump(kLongPressTimeout + const Duration(milliseconds: 50));
        // The press clock is a real Stopwatch.
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 1100)),
        );
        await gesture.up();
        await tester.pump();
        platform.startGate!.complete();
        await tester.pumpAndSettle();
        expect(platform.recording.stopped, isTrue);
        expect(find.byKey(const Key('recordingBar')), findsNothing);
        expect(
          backend.where('POST', 'conversations/c1/attachments'),
          hasLength(1),
        );
      },
    );

    testWidgets('a denied microphone explains instead of recording', (
      tester,
    ) async {
      await composerOpen(tester);
      platform.recordError = const MicrophoneDenied();
      await tester.tap(find.byKey(const Key('voiceRecord')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('recordingBar')), findsNothing);
      expect(find.textContaining('microfone foi negado'), findsOneWidget);
    });

    testWidgets('the voice button is hidden without a recorder', (
      tester,
    ) async {
      mediaPlatform = FakeMediaPlatform(voice: false);
      await composerOpen(tester);
      expect(find.byKey(const Key('voiceRecord')), findsNothing);
      expect(find.byKey(const Key('attachFile')), findsOneWidget);
    });

    testWidgets('a closed window disables attach and voice', (tester) async {
      await composerOpen(tester, windowClosed: true);
      final attach = tester.widget<IconButton>(
        find.byKey(const Key('attachFile')),
      );
      final voice = tester.widget<IconButton>(
        find.byKey(const Key('voiceRecord')),
      );
      expect(attach.onPressed, isNull);
      expect(voice.onPressed, isNull);
      expect(find.byKey(const Key('windowClosedBanner')), findsOneWidget);
    });

    testWidgets('storage unavailable shows the notice', (tester) async {
      final (_, backend) = await composerOpen(tester);
      backend.json('POST', 'conversations/c1/attachments', {
        'code': storageUnavailableCode,
      }, status: 409);
      platform.next = PickedFile(
        bytes: Uint8List.fromList('abc'.codeUnits),
        name: 'a.png',
        contentType: 'image/png',
      );
      await tester.tap(find.byKey(const Key('attachFile')));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Armazenamento de arquivos não está disponível para este ambiente',
        ),
        findsOneWidget,
      );
    });
  });
}
