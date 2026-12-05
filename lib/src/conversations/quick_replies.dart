import 'models.dart';

/// First word of a name in title case ("ELTON BAHIA" -> "Elton").
String firstName(String? name) {
  final parts = (name ?? '').trim().split(RegExp(r'\s+'));
  final first = parts.isEmpty ? '' : parts.first;
  if (first.isEmpty) return '';
  return first[0].toUpperCase() + first.substring(1).toLowerCase();
}

/// Fills the quick reply variables (`{{contato.nome}}`, `{{atendente.nome}}`, `{{empresa.nome}}`);
/// an unknown value leaves the text readable (no braces), like the App inbox.
String fillQuickReply(
  String body, {
  String? contact,
  String? agent,
  String? company,
}) {
  return body
      .replaceAll(
        RegExp(r'\{\{\s*contato\.nome\s*\}\}', caseSensitive: false),
        contact ?? '',
      )
      .replaceAll(
        RegExp(r'\{\{\s*atendente\.nome\s*\}\}', caseSensitive: false),
        agent ?? '',
      )
      .replaceAll(
        RegExp(r'\{\{\s*empresa\.nome\s*\}\}', caseSensitive: false),
        company ?? '',
      )
      .replaceAllMapped(RegExp(r' +([,.!?])'), (m) => m.group(1)!)
      .replaceAllMapped(RegExp(r',([!?.])'), (m) => m.group(1)!)
      .replaceAll(RegExp(r' {2,}'), ' ')
      .trim();
}

/// The `/query` token right before the caret, or null when the caret is not on one.
({int start, String query})? slashTokenAt(String text, int caret) {
  final end = caret.clamp(0, text.length);
  final before = text.substring(0, end);
  final match = RegExp(r'(^|\s)/([^\s/]*)$').firstMatch(before);
  if (match == null) return null;
  final query = match.group(2)!;
  return (start: before.length - query.length - 1, query: query);
}

/// Active replies offered for a conversation of [accountUuid] (shared ones included) that match
/// the typed shortcut, title or text.
List<QuickReply> matchQuickReplies(
  List<QuickReply> replies, {
  String? accountUuid,
  String query = '',
}) {
  final q = query.toLowerCase();
  return [
    for (final reply in replies)
      if (reply.active &&
          (reply.accountUuid == null || reply.accountUuid == accountUuid) &&
          (q.isEmpty ||
              reply.shortcut.toLowerCase().startsWith(q) ||
              reply.title.toLowerCase().contains(q) ||
              reply.body.toLowerCase().contains(q)))
        reply,
  ];
}
