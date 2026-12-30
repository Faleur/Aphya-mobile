import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../utils/app_colors.dart';

/// Réponse d'Aphya Bot : Markdown courant (titres, listes, tableaux, citations,
/// code, gras, italique, liens). Même grammaire que static/js/bot.js du site.
class BotText extends StatelessWidget {
  const BotText(this.source, {super.key});

  final String source;

  static final _list = RegExp(r'^(\s*)([-*•]|\d+[.)])\s+(.*)$');
  static final _heading = RegExp(r'^#{1,6}\s+');
  static final _rule = RegExp(r'^\s*([-*_])(\s*\1){2,}\s*$');
  static final _tableRule = RegExp(r'^[\s|:-]*-[\s|:-]*$');

  /// Texte sans les signes de mise en forme : pour copier ou lire à voix haute.
  static String plain(String source) => source
      .split('\n')
      .where((l) => !(l.contains('|') && _tableRule.hasMatch(l)))
      .map(
        (l) => l
            .replaceFirst(_heading, '')
            .replaceFirst(RegExp(r'^>\s?'), '')
            .replaceAll(RegExp(r'\*\*|~~|`'), '')
            .replaceAllMapped(RegExp(r'\[([^\]]+)\]\([^)]+\)'), (m) => m[1]!),
      )
      .join('\n')
      .trim();

  /// Texte à lire à voix haute : sans puces, et avec la monnaie en toutes lettres.
  static String spoken(String source) => plain(source)
      .replaceAll(RegExp(r'^\s*[-*•]\s+', multiLine: true), '')
      .replaceAll(RegExp(r'\bFC\b'), 'francs congolais');

  @override
  Widget build(BuildContext context) => _blocks(source);

  Widget _blocks(String text) {
    final lines = text.replaceAll('\r', '').split('\n');
    final out = <Widget>[];
    void add(Widget w) {
      if (out.isNotEmpty) out.add(const SizedBox(height: 10));
      out.add(w);
    }

    bool table(int n) =>
        lines[n].contains('|') &&
        n + 1 < lines.length &&
        lines[n + 1].contains('|') &&
        _tableRule.hasMatch(lines[n + 1]);
    bool special(String l) =>
        _heading.hasMatch(l) ||
        l.startsWith('```') ||
        l.startsWith('>') ||
        _rule.hasMatch(l) ||
        _list.hasMatch(l);

    var i = 0;
    while (i < lines.length) {
      final l = lines[i];
      if (l.trim().isEmpty) {
        i++;
      } else if (l.startsWith('```')) {
        final code = <String>[];
        for (i++; i < lines.length && !lines[i].startsWith('```'); i++) {
          code.add(lines[i]);
        }
        i++;
        add(_code(code.join('\n')));
      } else if (_heading.hasMatch(l)) {
        add(
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: _rich(
              l.replaceFirst(_heading, ''),
              style: const TextStyle(
                fontSize: 17.5,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        );
        i++;
      } else if (_rule.hasMatch(l)) {
        add(const Divider(height: 16));
        i++;
      } else if (l.startsWith('>')) {
        final quote = <String>[];
        while (i < lines.length && lines[i].startsWith('>')) {
          quote.add(lines[i++].replaceFirst(RegExp(r'^>\s?'), ''));
        }
        add(
          Container(
            padding: const EdgeInsets.only(left: 12),
            decoration: const BoxDecoration(
              border: Border(
                left: BorderSide(color: AppColors.border, width: 3),
              ),
            ),
            child: _blocks(quote.join('\n')),
          ),
        );
      } else if (_list.hasMatch(l)) {
        while (i < lines.length) {
          final m = _list.firstMatch(lines[i]);
          if (m == null) {
            final next = i + 1 < lines.length ? lines[i + 1] : '';
            if (lines[i].trim().isNotEmpty || !_list.hasMatch(next)) break;
            i++;
            continue;
          }
          var item = m[3]!;
          for (
            i++;
            i < lines.length &&
                RegExp(r'^\s+\S').hasMatch(lines[i]) &&
                !_list.hasMatch(lines[i]);
            i++
          ) {
            item += ' ${lines[i].trim()}';
          }
          final number = RegExp(r'\d').hasMatch(m[2]!);
          final row = Padding(
            padding: EdgeInsets.only(left: m[1]!.length > 1 ? 20.0 : 0),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 24,
                  child: Text(number ? m[2]! : '•', style: _base),
                ),
                Expanded(child: _rich(item)),
              ],
            ),
          );
          if (out.isNotEmpty) out.add(const SizedBox(height: 5));
          out.add(row);
        }
      } else if (table(i)) {
        final rows = [_cells(l)];
        for (i += 2; i < lines.length && lines[i].contains('|'); i++) {
          rows.add(_cells(lines[i]));
        }
        add(_table(rows));
      } else {
        final p = <String>[];
        do {
          p.add(lines[i++]);
        } while (i < lines.length &&
            lines[i].trim().isNotEmpty &&
            !special(lines[i]) &&
            !table(i));
        add(_rich(p.join('\n')));
      }
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: out);
  }

  static List<String> _cells(String l) => l
      .trim()
      .replaceAll(RegExp(r'^\||\|$'), '')
      .split('|')
      .map((c) => c.trim())
      .toList();

  Widget _table(List<List<String>> rows) {
    final columns = rows.first.length;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Table(
        defaultColumnWidth: const _CellWidth(),
        border: const TableBorder(
          horizontalInside: BorderSide(color: AppColors.border),
          bottom: BorderSide(color: AppColors.border),
        ),
        children: [
          for (final (n, r) in rows.indexed)
            TableRow(
              children: [
                for (var c = 0; c < columns; c++)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(0, 9, 18, 9),
                    child: _rich(
                      c < r.length ? r[c] : '',
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: n == 0 ? FontWeight.w700 : null,
                      ),
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }

  static Widget _code(String text) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: AppColors.ink,
      borderRadius: BorderRadius.circular(12),
    ),
    child: SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Text(
        text,
        style: const TextStyle(
          color: Color(0xFFE2E8F0),
          fontFamily: 'monospace',
          fontSize: 13,
        ),
      ),
    ),
  );

  static const _base = TextStyle(
    fontSize: 15.5,
    height: 1.5,
    color: AppColors.textPrimary,
  );

  Widget _rich(String text, {TextStyle? style}) =>
      Text.rich(TextSpan(children: _inline(text)), style: _base.merge(style));

  static final _marks = RegExp(
    r'`([^`]+)`'
    r'|\[([^\]]+)\]\((https?://[^\s)]+)\)'
    r'|\*\*(.+?)\*\*'
    r'|~~(.+?)~~'
    r'|(?<![\w*])\*([^*\s][^*]*?)\*(?!\w)',
  );

  static List<InlineSpan> _inline(String text) {
    final spans = <InlineSpan>[];
    var last = 0;
    for (final m in _marks.allMatches(text)) {
      if (m.start > last) {
        spans.add(TextSpan(text: text.substring(last, m.start)));
      }
      last = m.end;
      if (m[1] != null) {
        spans.add(
          TextSpan(
            text: m[1],
            style: const TextStyle(
              fontFamily: 'monospace',
              backgroundColor: AppColors.surfaceMuted,
            ),
          ),
        );
      } else if (m[2] != null) {
        final url = m[3]!;
        spans.add(
          WidgetSpan(
            alignment: PlaceholderAlignment.baseline,
            baseline: TextBaseline.alphabetic,
            child: InkWell(
              onTap: () => openLink(url),
              child: Text(
                m[2]!,
                style: _base.copyWith(
                  color: AppColors.primary,
                  decoration: TextDecoration.underline,
                ),
              ),
            ),
          ),
        );
      } else if (m[4] != null) {
        spans.add(
          TextSpan(
            children: _inline(m[4]!),
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        );
      } else if (m[5] != null) {
        spans.add(
          TextSpan(
            text: m[5],
            style: const TextStyle(decoration: TextDecoration.lineThrough),
          ),
        );
      } else {
        spans.add(
          TextSpan(
            text: m[6],
            style: const TextStyle(fontStyle: FontStyle.italic),
          ),
        );
      }
    }
    if (last < text.length) spans.add(TextSpan(text: text.substring(last)));
    return spans;
  }
}

Future<void> openLink(String url) =>
    launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);

/// Largeur du contenu, sans dépasser 220 points : au-delà, le texte passe à la ligne.
class _CellWidth extends MinColumnWidth {
  const _CellWidth()
    : super(const IntrinsicColumnWidth(), const FixedColumnWidth(220));
}
