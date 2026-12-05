import 'package:flutter_test/flutter_test.dart';
import 'package:mnscloud_conversations_app/src/conversations/models.dart';
import 'package:mnscloud_conversations_app/src/conversations/quick_replies.dart';

void main() {
  group('slashTokenAt', () {
    test('finds the /query before the caret', () {
      expect(slashTokenAt('/ol', 3), (start: 0, query: 'ol'));
      expect(slashTokenAt('Bom dia /ol', 11), (start: 8, query: 'ol'));
      expect(slashTokenAt('/', 1), (start: 0, query: ''));
    });

    test('a slash inside a word or a path is not a shortcut', () {
      expect(slashTokenAt('http://x', 8), isNull);
      expect(slashTokenAt('a/b', 3), isNull);
      expect(slashTokenAt('/oi tudo', 8), isNull);
      expect(slashTokenAt('sem barra', 9), isNull);
    });

    test('only the text before the caret counts', () {
      expect(slashTokenAt('/oi tchau', 3), (start: 0, query: 'oi'));
    });
  });

  group('fillQuickReply', () {
    test('fills the three variables', () {
      expect(
        fillQuickReply(
          'Olá {{contato.nome}}, aqui é {{atendente.nome}} da {{empresa.nome}}.',
          contact: 'Maria',
          agent: 'Ana',
          company: 'Acme',
        ),
        'Olá Maria, aqui é Ana da Acme.',
      );
    });

    test('an unknown value leaves a readable text without braces', () {
      expect(fillQuickReply('Olá {{ contato.nome }}, tudo bem?'), 'Olá, tudo bem?');
      expect(fillQuickReply('Oi {{contato.nome}}!', contact: ''), 'Oi!');
    });

    test('variables are case and space tolerant', () {
      expect(fillQuickReply('{{CONTATO.NOME}}', contact: 'Zé'), 'Zé');
    });
  });

  test('firstName is the first word in title case', () {
    expect(firstName('ELTON BAHIA'), 'Elton');
    expect(firstName('  maria  souza '), 'Maria');
    expect(firstName(null), '');
  });

  test('matches by shortcut prefix, title or body, inactive and other accounts are left out', () {
    const replies = [
      QuickReply(uuid: '1', shortcut: 'oi', title: 'SAUDAÇÃO', body: 'Olá!'),
      QuickReply(uuid: '2', shortcut: 'pix', title: 'PAGAMENTO', body: 'Chave pix'),
      QuickReply(uuid: '3', shortcut: 'off', title: 'OFF', body: 'x', active: false),
      QuickReply(uuid: '4', shortcut: 'filial', title: 'FILIAL', body: 'x', accountUuid: 'b'),
    ];
    List<String> ids(String q, {String? account}) =>
        matchQuickReplies(replies, accountUuid: account, query: q).map((r) => r.uuid).toList();
    expect(ids(''), ['1', '2']);
    // Title/body matches count even when the shortcut has a different prefix.
    expect(ids('o'), ['1', '2']);
    expect(ids('oi'), ['1']);
    expect(ids('pag'), ['2']);
    expect(ids('chave'), ['2']);
    expect(ids('', account: 'b'), ['1', '2', '4']);
    expect(ids('off'), isEmpty);
  });
}
