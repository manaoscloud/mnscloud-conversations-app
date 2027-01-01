import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mnscloud_conversations_app/l10n/app_localizations.dart';
import 'package:mnscloud_conversations_app/src/conversations/action_dialogs.dart';
import 'package:mnscloud_conversations_app/src/conversations/conversations_api.dart';
import 'package:mnscloud_conversations_app/src/conversations/models.dart';

import 'support/fake_backend.dart';

void main() {
  test(
    'ticket transfer sends the contract body and returns the replay result',
    () async {
      final backend = FakeBackend()
        ..json('POST', 'support/tickets/ticket-1/transfer', {
          'data': {
            'ticket': {'StkRevision': 8},
          },
        });
      final api = ConversationsApi(backend.api());

      final result = await api.transferTicket(
        'ticket-1',
        targetTeamUuid: 'team-2',
        targetAssignedToUserUuid: 'user-3',
        note: 'Precisa de análise financeira',
        expectedRevision: 7,
        idempotencyKey: 'action-1',
      );

      expect(result.ticket?['StkRevision'], 8);
      expect(backend.requests.single.json, {
        'targetTeamUUID': 'team-2',
        'targetAssignedToUserUUID': 'user-3',
        'note': 'Precisa de análise financeira',
        'expectedRevision': 7,
        'idempotencyKey': 'action-1',
      });
    },
  );

  test(
    'ticket timeline keeps internal note separate from customer-safe text',
    () {
      final conversation = ConversationItem.fromJson({
        'CnvUUID': 'conversation-1',
        'CnvState': 'resolved',
        'SupportTicketStkUUID': 'ticket-1',
        'SupportTicketStatus': 'open',
        'SupportTicketTimeline': [
          {
            'Type': 'transfer',
            'DestinationTeamName': 'Financeiro',
            'Message': 'Seu chamado foi encaminhado ao setor Financeiro.',
            'Note': 'Nota interna confidencial',
          },
        ],
      })!;

      expect(conversation.state, ConversationState.resolved);
      expect(conversation.ticketTimeline.single.sector, 'Financeiro');
      expect(
        conversation.ticketTimeline.single.message,
        'Seu chamado foi encaminhado ao setor Financeiro.',
      );
      expect(
        conversation.ticketTimeline.single.note,
        'Nota interna confidencial',
      );
    },
  );

  testWidgets('ticket transfer dialog requires a nonblank note', (
    tester,
  ) async {
    final backend = FakeBackend()
      ..json(
        'GET',
        'support/teams',
        listBody([
          {'SupportTeamUUID': 'team-2', 'Name': 'Financeiro'},
        ]),
      )
      ..json('GET', 'conversations/members', listBody([]));
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('pt'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: TicketTransferDialog(api: ConversationsApi(backend.api())),
      ),
    );
    await tester.pumpAndSettle();
    // Target selection is optional in this validation case; the server still
    // enforces that a real transfer has a target.
    await tester.tap(find.byKey(const Key('confirmTicketTransfer')));
    await tester.pump();
    expect(find.text('A nota é obrigatória'), findsOneWidget);
    expect(find.byType(TicketTransferDialog), findsOneWidget);
  });
}
