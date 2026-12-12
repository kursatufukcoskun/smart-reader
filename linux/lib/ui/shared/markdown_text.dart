import 'package:flutter/material.dart';

/// **kalın**, *italik*, `kod` ve "• " maddeleri (iOS/Android'deki satır içi Markdown ayrıştırıcısının karşılığı).
List<InlineSpan> parseInline(String raw, TextStyle base) {
  final spans = <InlineSpan>[];
  final buf = StringBuffer();
  void flush() {
    if (buf.isNotEmpty) {
      spans.add(TextSpan(text: buf.toString(), style: base));
      buf.clear();
    }
  }

  var i = 0;
  final n = raw.length;
  while (i < n) {
    if (raw.startsWith('**', i)) {
      final end = raw.indexOf('**', i + 2);
      if (end > i + 2) {
        flush();
        spans.add(TextSpan(text: raw.substring(i + 2, end), style: base.copyWith(fontWeight: FontWeight.bold)));
        i = end + 2;
        continue;
      }
    }
    if (raw.startsWith('`', i)) {
      final end = raw.indexOf('`', i + 1);
      if (end > i + 1) {
        flush();
        spans.add(TextSpan(text: raw.substring(i + 1, end), style: base.copyWith(fontFamily: 'monospace')));
        i = end + 1;
        continue;
      }
    }
    if (raw.startsWith('*', i) && !raw.startsWith('**', i)) {
      final end = raw.indexOf('*', i + 1);
      if (end > i + 1 && !raw.substring(i + 1, end).contains('\n')) {
        flush();
        spans.add(TextSpan(text: raw.substring(i + 1, end), style: base.copyWith(fontStyle: FontStyle.italic)));
        i = end + 1;
        continue;
      }
    }
    buf.write(raw[i]);
    i++;
  }
  flush();
  return spans;
}

class MarkdownText extends StatelessWidget {
  final String text;
  final TextStyle? style;
  final bool selectable;
  const MarkdownText(this.text, {super.key, this.style, this.selectable = true});

  @override
  Widget build(BuildContext context) {
    final base = style ?? Theme.of(context).textTheme.bodyMedium!;
    final w = Text.rich(TextSpan(children: parseInline(text, base)), style: base);
    return selectable ? SelectionArea(child: w) : w;
  }
}

/// Bağlam cümlesinde kelimeyi kalın ve turuncu gösterir.
Widget highlightedWordInContext(String text, String word, TextStyle base) {
  final idx = word.isEmpty ? -1 : text.toLowerCase().indexOf(word.toLowerCase());
  if (idx < 0) return Text(text, style: base);
  return Text.rich(TextSpan(style: base, children: [
    TextSpan(text: text.substring(0, idx)),
    TextSpan(text: text.substring(idx, idx + word.length), style: base.copyWith(fontWeight: FontWeight.bold, color: const Color(0xFFFF9500))),
    TextSpan(text: text.substring(idx + word.length)),
  ]));
}
