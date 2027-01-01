import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mnscloud_conversations_app/src/conversations/inbox_controller.dart';
import 'package:mnscloud_conversations_app/src/core/composer_activity.dart';

import 'support/fake_backend.dart';
import 'support/test_app.dart';

const phone = Size(390, 844);
const desktop = Size(1280, 800);

Future<InboxController> openInbox(
  WidgetTester tester,
  FakeBackend backend, {
  Size size = desktop,
  void Function(String path)? openInApp,
}) async {
  final controller = controllerFor(backend);
  addTearDown(controller.dispose);
  await pumpInbox(tester, controller, size: size, openInApp: openInApp);
  return controller;
}

Future<void> openConversation(WidgetTester tester, String uuid) async {
  await tester.tap(find.byKey(Key('conversation-$uuid')));
  await tester.pumpAndSettle();
}

void main() {
  group('inbox tabs', () {
    for (final size in [phone, desktop]) {
      testWidgets(
        'Minhas, Fila and Todas list the right conversations at ${size.width.toInt()} px',
        (tester) async {
          await openInbox(tester, inboxBackend(), size: size);
          expect(find.text('Minhas'), findsOneWidget);
          expect(find.text('Fila'), findsOneWidget);
          expect(find.text('Todas'), findsOneWidget);
          expect(find.byKey(const Key('conversation-c1')), findsOneWidget);
          expect(find.byKey(const Key('conversation-c2')), findsNothing);

          await tester.tap(find.text('Fila'));
          await tester.pumpAndSettle();
          expect(find.byKey(const Key('conversation-c1')), findsNothing);
          expect(find.byKey(const Key('conversation-c2')), findsOneWidget);
          expect(find.text('João Alves'), findsOneWidget);

          await tester.tap(find.text('Todas'));
          await tester.pumpAndSettle();
          expect(find.byKey(const Key('conversation-c1')), findsOneWidget);
          expect(find.byKey(const Key('conversation-c2')), findsOneWidget);
        },
      );
    }

    testWidgets(
      'a row shows the unread badge, the last message and the channel',
      (tester) async {
        await openInbox(tester, inboxBackend());
        expect(find.byKey(const Key('unread-c1')), findsOneWidget);
        expect(find.text('Olá, preciso de ajuda'), findsOneWidget);
        expect(find.text('Canal whatsapp-cloud'), findsOneWidget);
      },
    );

    testWidgets('the tabs carry the unread summary counters', (tester) async {
      await openInbox(tester, inboxBackend());
      // assignedUnread 2 on Minhas, unassignedOpen 1 on Fila.
      expect(find.text('2'), findsWidgets);
      expect(find.text('1'), findsWidgets);
    });

    testWidgets('an empty tab says so', (tester) async {
      await openInbox(tester, inboxBackend(mine: const []));
      expect(find.text('Nenhuma conversa aqui.'), findsOneWidget);
    });

    testWidgets('search reaches the API after a short pause', (tester) async {
      final backend = inboxBackend();
      await openInbox(tester, backend);
      await tester.enterText(find.byKey(const Key('inboxSearch')), 'maria');
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      final last = backend
          .where('GET', 'conversations')
          .last
          .uri
          .queryParameters;
      expect(last['search'], 'maria');
    });

    testWidgets('the account filter only appears with several accounts', (
      tester,
    ) async {
      final backend = inboxBackend();
      backend.json(
        'GET',
        'conversations/accounts',
        listBody([
          {'CvaUUID': 'a1', 'CvaName': 'Matriz'},
          {'CvaUUID': 'a2', 'CvaName': 'Filial'},
        ]),
      );
      await openInbox(tester, backend);
      expect(find.byKey(const Key('accountFilter')), findsOneWidget);

      await tester.tap(find.byKey(const Key('accountFilter')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Filial').last);
      await tester.pumpAndSettle();
      expect(
        backend
            .where('GET', 'conversations')
            .last
            .uri
            .queryParameters['accountUUID'],
        'a2',
      );
    });

    testWidgets('a single account shows no filter', (tester) async {
      final backend = inboxBackend();
      backend.json(
        'GET',
        'conversations/accounts',
        listBody([
          {'CvaUUID': 'a1', 'CvaName': 'Matriz'},
        ]),
      );
      await openInbox(tester, backend);
      expect(find.byKey(const Key('accountFilter')), findsNothing);
    });

    testWidgets('a failed list offers a retry', (tester) async {
      final backend = inboxBackend();
      backend.json('GET', 'conversations', {'message': 'down'}, status: 400);
      await openInbox(tester, backend);
      expect(
        find.text('Não foi possível carregar as conversas.'),
        findsWidgets,
      );
      expect(find.text('Tentar novamente'), findsOneWidget);
    });
  });

  group('layouts', () {
    testWidgets('1280 px: list, thread and contact panel side by side', (
      tester,
    ) async {
      await openInbox(tester, inboxBackend());
      expect(find.text('Selecione uma conversa para começar.'), findsOneWidget);
      expect(find.byKey(const Key('contactPanel')), findsNothing);

      await openConversation(tester, 'c1');
      expect(find.byKey(const Key('conversation-c1')), findsOneWidget);
      expect(find.byKey(const Key('contactPanel')), findsOneWidget);
      expect(find.byKey(const Key('messageList')), findsOneWidget);
      expect(find.byKey(const Key('backToList')), findsNothing);
      expect(find.text('Pode me ajudar?'), findsOneWidget);
      expect(find.byKey(const Key('ticketProtocol')), findsNothing);
      // Opening the conversation marked it read.
      expect(find.byKey(const Key('unread-c1')), findsNothing);
    });

    testWidgets(
      'thread header shows and copies the ticket protocol and status',
      (tester) async {
        final backend = inboxBackend(
          mine: [
            conversationJson(
              'c1',
              assignedTo: 'user-1',
              supportTicketUuid: 'ticket-1',
              supportTicketProtocol: 'TKT-0001-0002-0003',
              supportTicketStatus: 'in_progress',
              supportTicketTypeCode: 'service',
            ),
          ],
        );
        await openInbox(tester, backend);
        await openConversation(tester, 'c1');

        expect(
          find.descendant(
            of: find.byKey(const Key('ticketProtocol')),
            matching: find.textContaining('TKT-0001-0002-0003'),
          ),
          findsOneWidget,
        );
        expect(find.textContaining('Em atendimento'), findsOneWidget);
        expect(find.byKey(const Key('ticketProtocol')), findsOneWidget);

        String? copied;
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          (call) async {
            if (call.method == 'Clipboard.setData') {
              copied = (call.arguments as Map)['text'] as String?;
            }
            return null;
          },
        );
        addTearDown(
          () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
            SystemChannels.platform,
            null,
          ),
        );
        await tester.tap(find.byKey(const Key('ticketProtocol')));
        await tester.pumpAndSettle();
        expect(find.text('Protocolo copiado.'), findsOneWidget);
        expect(copied, 'TKT-0001-0002-0003');
      },
    );

    testWidgets('messages read oldest to newest, the newest at the bottom', (
      tester,
    ) async {
      await openInbox(tester, inboxBackend());
      await openConversation(tester, 'c1');
      final older = tester.getTopLeft(find.byKey(const Key('message-m1'))).dy;
      final newer = tester.getTopLeft(find.byKey(const Key('message-m2'))).dy;
      expect(newer, greaterThan(older));
    });

    testWidgets(
      '390 px: one pane at a time and the contact in a bottom sheet',
      (tester) async {
        await openInbox(tester, inboxBackend(), size: phone);
        expect(find.byKey(const Key('messageList')), findsNothing);

        await openConversation(tester, 'c1');
        expect(find.byKey(const Key('conversation-c1')), findsNothing);
        expect(find.byKey(const Key('messageList')), findsOneWidget);
        expect(find.byKey(const Key('contactPanel')), findsNothing);

        await tester.tap(find.byKey(const Key('showContact')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('contactPanel')), findsOneWidget);
        expect(find.text('+5592988887777'), findsWidgets);

        // Close the sheet, then go back to the list.
        await tester.tapAt(const Offset(10, 10));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('contactPanel')), findsNothing);
        await tester.tap(find.byKey(const Key('backToList')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('conversation-c1')), findsOneWidget);
      },
    );
  });

  group('contact panel', () {
    testWidgets(
      'shows the contact data and the linked customer with "Abrir no App"',
      (tester) async {
        final opened = <String>[];
        final backend = inboxBackend(
          mine: [
            conversationJson(
              'c1',
              assignedTo: 'user-1',
              customerUuid: 'cust-1',
              customerName: 'Maria Cliente',
            ),
          ],
        );
        await openInbox(tester, backend, openInApp: opened.add);
        await openConversation(tester, 'c1');
        expect(find.text('Maria Cliente'), findsOneWidget);
        expect(find.text('+5592988887777'), findsWidgets);

        await tester.tap(find.byKey(const Key('openInApp')));
        expect(opened, ['/registry/customers?customer=cust-1']);
      },
    );

    testWidgets('without a linked customer there is no link', (tester) async {
      await openInbox(tester, inboxBackend());
      await openConversation(tester, 'c1');
      expect(find.byKey(const Key('openInApp')), findsNothing);
      expect(
        find.text('Sem vínculo com cliente ou registro do CRM.'),
        findsOneWidget,
      );
    });
  });

  group('window warning', () {
    testWidgets(
      'a closed window is flagged in the list and only notes are possible',
      (tester) async {
        final backend = inboxBackend(
          mine: [
            conversationJson(
              'c1',
              assignedTo: 'user-1',
              windowEndsAt: '2020-01-01T00:00:00Z',
            ),
          ],
        );
        await openInbox(tester, backend);
        expect(find.byKey(const Key('window-closed-c1')), findsOneWidget);

        await openConversation(tester, 'c1');
        expect(find.byKey(const Key('windowClosedBanner')), findsOneWidget);
        await tester.enterText(
          find.byKey(const Key('composerField')),
          'Nota para a equipe',
        );
        await tester.tap(find.byKey(const Key('sendMessage')));
        await tester.pumpAndSettle();
        expect(
          backend
              .where('POST', 'conversations/c1/messages')
              .single
              .json['kind'],
          'note',
        );
      },
    );

    testWidgets('a window about to close is flagged', (tester) async {
      final soon = DateTime.now()
          .toUtc()
          .add(const Duration(hours: 1))
          .toIso8601String();
      final backend = inboxBackend(
        mine: [
          conversationJson('c1', assignedTo: 'user-1', windowEndsAt: soon),
        ],
      );
      await openInbox(tester, backend);
      expect(find.byKey(const Key('window-closing-c1')), findsOneWidget);
      expect(find.byKey(const Key('window-closed-c1')), findsNothing);
    });

    testWidgets(
      'the API refusing a reply (409) shows the error and offers a note',
      (tester) async {
        final backend = inboxBackend();
        backend.json('POST', 'conversations/c1/messages', {
          'code': windowClosedCode,
          'message': 'closed',
        }, status: 409);
        final controller = await openInbox(tester, backend);
        await openConversation(tester, 'c1');
        await tester.enterText(find.byKey(const Key('composerField')), 'Olá');
        await tester.tap(find.byKey(const Key('sendMessage')));
        await tester.pumpAndSettle();
        expect(
          find.text(
            'A janela de resposta está fechada. Adicione uma nota interna.',
          ),
          findsOneWidget,
        );
        expect(controller.replyKind, ReplyKind.note);
        // The text stays: it can be sent as a note.
        expect(
          tester
              .widget<TextField>(find.byKey(const Key('composerField')))
              .controller!
              .text,
          'Olá',
        );
      },
    );
  });

  group('composer', () {
    testWidgets('sends a reply with a clientMessageId and clears the field', (
      tester,
    ) async {
      final backend = inboxBackend();
      backend.json('POST', 'conversations/c1/messages', {
        'data': {},
      }, status: 201);
      await openInbox(tester, backend);
      await openConversation(tester, 'c1');
      await tester.enterText(
        find.byKey(const Key('composerField')),
        '  Bom dia!  ',
      );
      await tester.tap(find.byKey(const Key('sendMessage')));
      await tester.pumpAndSettle();

      final sent = backend
          .where('POST', 'conversations/c1/messages')
          .single
          .json;
      expect(sent['kind'], 'text');
      expect(sent['body'], 'Bom dia!');
      expect(sent['clientMessageId'], isNotEmpty);
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('composerField')))
            .controller!
            .text,
        '',
      );
    });

    testWidgets('the note toggle sends an internal note', (tester) async {
      final backend = inboxBackend();
      backend.json('POST', 'conversations/c1/messages', {
        'data': {},
      }, status: 201);
      await openInbox(tester, backend);
      await openConversation(tester, 'c1');
      await tester.tap(find.text('Nota'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('composerField')),
        'Cliente VIP',
      );
      await tester.tap(find.byKey(const Key('sendMessage')));
      await tester.pumpAndSettle();
      expect(
        backend.where('POST', 'conversations/c1/messages').single.json['kind'],
        'note',
      );
    });

    testWidgets(
      'a failed send keeps the text and the retry reuses the clientMessageId',
      (tester) async {
        final backend = inboxBackend();
        var calls = 0;
        backend.on('POST', 'conversations/c1/messages', (_) {
          calls++;
          return FakeBackend.jsonResponse(
            calls == 1 ? {'message': 'bad'} : {'data': {}},
            calls == 1 ? 400 : 201,
          );
        });
        await openInbox(tester, backend);
        await openConversation(tester, 'c1');
        await tester.enterText(find.byKey(const Key('composerField')), 'Olá');
        await tester.tap(find.byKey(const Key('sendMessage')));
        await tester.pumpAndSettle();
        expect(
          find.text(
            'Não foi possível enviar a mensagem. Toque em enviar para tentar de novo.',
          ),
          findsOneWidget,
        );
        expect(
          tester
              .widget<TextField>(find.byKey(const Key('composerField')))
              .controller!
              .text,
          'Olá',
        );

        // Dismiss the error notification covering the bottom of the composer.
        await tester.drag(find.byType(SnackBar), const Offset(0, 100));
        await tester.pumpAndSettle();
        expect(find.byType(SnackBar), findsNothing);
        await tester.tap(find.byKey(const Key('sendMessage')));
        await tester.pumpAndSettle();
        final sent = backend
            .where('POST', 'conversations/c1/messages')
            .toList();
        expect(sent, hasLength(2));
        expect(sent[0].json['clientMessageId'], isNotEmpty);
        expect(
          sent[0].json['clientMessageId'],
          sent[1].json['clientMessageId'],
        );
        expect(
          tester
              .widget<TextField>(find.byKey(const Key('composerField')))
              .controller!
              .text,
          '',
        );
      },
    );

    testWidgets('typing / offers the quick replies and fills the variables', (
      tester,
    ) async {
      final backend = inboxBackend();
      backend.json(
        'GET',
        'conversations/quick-replies',
        listBody([
          {
            'CqrUUID': 'q1',
            'CqrShortcut': 'oi',
            'CqrTitle': 'SAUDAÇÃO',
            'CqrBody': 'Olá {{contato.nome}}, sou {{atendente.nome}} da {{empresa.nome}}!',
            'CqrStatus': 1,
          },
          {
            'CqrUUID': 'q2',
            'CqrShortcut': 'tchau',
            'CqrTitle': 'DESPEDIDA',
            'CqrBody': 'Até logo',
            'CqrStatus': 1,
          },
        ]),
      );
      await openInbox(tester, backend);
      await openConversation(tester, 'c1');

      await tester.enterText(find.byKey(const Key('composerField')), '/o');
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('quickReplyList')), findsOneWidget);
      expect(find.byKey(const Key('quickReply-oi')), findsOneWidget);
      // /o also matches the body "Até logo".
      expect(find.byKey(const Key('quickReply-tchau')), findsOneWidget);

      await tester.enterText(find.byKey(const Key('composerField')), '/oi');
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('quickReply-oi')), findsOneWidget);
      expect(find.byKey(const Key('quickReply-tchau')), findsNothing);

      await tester.tap(find.byKey(const Key('quickReply-oi')));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('composerField')))
            .controller!
            .text,
        'Olá Maria, sou Ana da Empresa Teste!',
      );
      expect(find.byKey(const Key('quickReplyList')), findsNothing);
    });

    testWidgets('the unsent text blocks "Update now" through composerActive', (
      tester,
    ) async {
      await openInbox(tester, inboxBackend());
      await openConversation(tester, 'c1');
      await tester.enterText(
        find.byKey(const Key('composerField')),
        'rascunho',
      );
      await tester.pump();
      expect(composerActive.value, isTrue);
      await tester.enterText(find.byKey(const Key('composerField')), '');
      await tester.pump();
      expect(composerActive.value, isFalse);
    });
  });

  group('actions', () {
    FakeBackend withUpdates() {
      final backend = inboxBackend();
      backend.json('PUT', 'conversations/c1', {
        'data': conversationJson('c1', assignedTo: 'user-1', revision: 2),
      });
      backend.json('PUT', 'conversations/c2', {
        'data': conversationJson('c2', assignedTo: 'user-1', revision: 2),
      });
      backend.json('GET', 'conversations/c1', {
        'data': conversationJson('c1', assignedTo: 'user-1', revision: 2),
      });
      return backend;
    }

    testWidgets(
      'resolve sends CnvState resolved with the revision and confirms',
      (tester) async {
        final backend = withUpdates();
        backend.json('POST', 'conversations/c1/close', {
          'data': {
            'item': conversationJson(
              'c1',
              assignedTo: 'user-1',
              state: 'resolved',
              revision: 2,
            ),
            'closeMessageUUID': null,
            'closeMessageDelivery': null,
            'finalMessageReason': null,
            'alreadyClosed': false,
          },
        });
        await openInbox(tester, backend);
        await openConversation(tester, 'c1');
        await tester.tap(find.byKey(const Key('actionResolve')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('closeDialog')), findsOneWidget);
        await tester.tap(find.byKey(const Key('confirmClose')));
        await tester.pumpAndSettle();
        expect(backend.where('POST', 'conversations/c1/close').single.json, {
          'revision': 1,
          'resolveTicket': false,
        });
        expect(find.text('Conversa resolvida.'), findsOneWidget);
      },
    );

    testWidgets('close dialog sends reason, note and ticket choice', (
      tester,
    ) async {
      final backend = withUpdates();
      backend.json(
        'GET',
        'conversations/close-reasons',
        listBody([
          {
            'CcrUUID': 'reason-1',
            'CcrCode': 'resolved',
            'CcrName': 'Resolvido',
          },
        ]),
      );
      backend.json('POST', 'conversations/c1/close', {
        'data': {
          'item': conversationJson(
            'c1',
            assignedTo: 'user-1',
            state: 'resolved',
            revision: 2,
          ),
          'closeMessageUUID': null,
          'closeMessageDelivery': null,
          'finalMessageReason': null,
          'alreadyClosed': false,
        },
      });
      await openInbox(tester, backend);
      await openConversation(tester, 'c1');
      await tester.tap(find.byKey(const Key('actionResolve')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('closeReason')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Resolvido').last);
      await tester.enterText(
        find.byKey(const Key('closeNote')),
        'Concluído pelo atendente',
      );
      await tester.tap(find.byKey(const Key('confirmClose')));
      await tester.pumpAndSettle();
      expect(backend.where('POST', 'conversations/c1/close').single.json, {
        'revision': 1,
        'reasonUUID': 'reason-1',
        'note': 'Concluído pelo atendente',
        'resolveTicket': false,
      });
    });

    testWidgets('thread header displays who closed, reason and reopen count', (
      tester,
    ) async {
      final backend = inboxBackend();
      final closed = conversationJson(
        'c1',
        assignedTo: 'user-1',
        state: 'resolved',
      );
      closed['CnvClosedBy'] = 'customer';
      closed['CloseReasonName'] = 'Pedido do cliente';
      closed['CnvReopenCount'] = 2;
      backend.json('GET', 'conversations', listBody([closed]));
      backend.json('GET', 'conversations/c1', {'data': closed});
      await openInbox(tester, backend);
      await openConversation(tester, 'c1');
      expect(find.byKey(const Key('closedMetadata')), findsOneWidget);
      expect(find.textContaining('Cliente'), findsOneWidget);
      expect(find.textContaining('Pedido do cliente'), findsOneWidget);
      expect(find.textContaining('Reaberta 2 vezes'), findsOneWidget);
    });

    testWidgets(
      'take appears for a conversation of the queue and assigns it to me',
      (tester) async {
        final backend = withUpdates();
        await openInbox(tester, backend);
        await tester.tap(find.text('Fila'));
        await tester.pumpAndSettle();
        await openConversation(tester, 'c2');
        expect(find.byKey(const Key('actionTake')), findsOneWidget);
        await tester.tap(find.byKey(const Key('actionTake')));
        await tester.pumpAndSettle();
        final put = backend.where('PUT', 'conversations/c2').single.json;
        expect(put['AssignedUserUsrUUID'], 'user-1');
        expect(find.text('A conversa agora é sua.'), findsOneWidget);
      },
    );

    testWidgets('a resolved conversation offers reopen', (tester) async {
      final backend = withUpdates();
      backend.json(
        'GET',
        'conversations',
        listBody([
          conversationJson('c1', assignedTo: 'user-1', state: 'resolved'),
        ]),
      );
      await openInbox(tester, backend);
      await openConversation(tester, 'c1');
      expect(find.byKey(const Key('actionResolve')), findsNothing);
      await tester.tap(find.byKey(const Key('actionReopen')));
      await tester.pumpAndSettle();
      expect(
        backend.where('PUT', 'conversations/c1').single.json['CnvState'],
        'open',
      );
    });

    testWidgets('snooze offers the presets and sends CnvSnoozedUntil', (
      tester,
    ) async {
      final backend = withUpdates();
      await openInbox(tester, backend);
      await openConversation(tester, 'c1');
      await tester.tap(find.byKey(const Key('actionSnooze')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('snooze-3h')));
      await tester.pumpAndSettle();
      final put = backend.where('PUT', 'conversations/c1').single.json;
      expect(put['CnvState'], 'snoozed');
      expect(
        DateTime.parse(put['CnvSnoozedUntil'] as String)
            .isAfter(DateTime.now().toUtc()),
        isTrue,
      );
    });

    testWidgets('priority menu changes CnvPriority', (tester) async {
      final backend = withUpdates();
      await openInbox(tester, backend);
      await openConversation(tester, 'c1');
      await tester.tap(find.byKey(const Key('actionPriority')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('priority-high')));
      await tester.pumpAndSettle();
      expect(
        backend.where('PUT', 'conversations/c1').single.json['CnvPriority'],
        'high',
      );
    });

    testWidgets('transfer lists members and teams and assigns the chosen one', (
      tester,
    ) async {
      final backend = withUpdates();
      backend.json(
        'GET',
        'conversations/members',
        listBody([
          {'UsrUUID': 'user-9', 'UsrName': 'Bia Nunes'},
        ]),
      );
      backend.json(
        'GET',
        'support/teams',
        listBody([
          {'SupportTeamUUID': 'team-1', 'Name': 'Financeiro'},
        ]),
      );
      await openInbox(tester, backend);
      await openConversation(tester, 'c1');
      await tester.tap(find.byKey(const Key('actionTransfer')));
      await tester.pumpAndSettle();
      expect(find.text('Bia Nunes'), findsOneWidget);
      expect(find.text('Financeiro'), findsOneWidget);

      await tester.tap(find.byKey(const Key('assignee-team-1')));
      await tester.pumpAndSettle();
      final put = backend.where('PUT', 'conversations/c1').single.json;
      expect(put['SupportTeamStmUUID'], 'team-1');
      expect(
        find.text('Conversa transferida para Financeiro.'),
        findsOneWidget,
      );
    });

    testWidgets('a revision conflict reloads and tells the user', (
      tester,
    ) async {
      final backend = withUpdates();
      backend.json('POST', 'conversations/c1/close', {
        'code': 'CONVERSATION_CONFLICT',
      }, status: 409);
      await openInbox(tester, backend);
      await openConversation(tester, 'c1');
      final before = backend.where('GET', 'conversations/c1').length;
      await tester.tap(find.byKey(const Key('actionResolve')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirmClose')));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Outra pessoa alterou esta conversa'),
        findsOneWidget,
      );
      expect(
        backend.where('GET', 'conversations/c1').length,
        greaterThan(before),
      );
    });
  });

  group('older messages', () {
    testWidgets('"Carregar mensagens anteriores" pages back with nextBefore', (
      tester,
    ) async {
      final backend = inboxBackend();
      backend.on('GET', 'conversations/c1/messages', (request) {
        if (request.uri.queryParameters['before'] == null) {
          return FakeBackend.jsonResponse(
            listBody(
              [messageJson('m2', 'Segunda', sentAt: '2026-12-04T15:02:00Z')],
              extra: {'nextBefore': 'm2'},
            ),
          );
        }
        return FakeBackend.jsonResponse(
          listBody(
            [messageJson('m1', 'Primeira', sentAt: '2026-12-04T15:01:00Z')],
            extra: {'nextBefore': null},
          ),
        );
      });
      await openInbox(tester, backend);
      await openConversation(tester, 'c1');
      expect(find.text('Primeira'), findsNothing);
      await tester.tap(find.byKey(const Key('loadOlder')));
      await tester.pumpAndSettle();
      expect(find.text('Primeira'), findsOneWidget);
      expect(find.byKey(const Key('loadOlder')), findsNothing);
    });
  });
}
