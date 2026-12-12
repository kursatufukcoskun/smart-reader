import 'dart:io';
import 'dart:math' as math;

/// XHTML'den düz metin çıkarma (kelime sayımı, arama, bağlam için).
class HtmlText {
  static final _scriptStyle = RegExp(r'<(script|style|head)\b[\s\S]*?</\1\s*>', caseSensitive: false);
  static final _blockBreak =
      RegExp(r'</(p|div|h[1-6]|li|blockquote|tr|section|article|figcaption|dd|dt)\s*>|<br\s*/?>', caseSensitive: false);
  static final _tag = RegExp(r'<[^>]+>');
  static final _entity = RegExp(r'&#(x?)([0-9a-fA-F]+);');
  static const _named = {
    '&nbsp;': ' ',
    '&amp;': '&',
    '&lt;': '<',
    '&gt;': '>',
    '&quot;': '"',
    '&apos;': "'",
    '&mdash;': '—',
    '&ndash;': '–',
    '&hellip;': '…',
    '&rsquo;': '’',
    '&lsquo;': '‘',
    '&rdquo;': '”',
    '&ldquo;': '“',
  };

  static Future<String> extract(File f) async {
    try {
      if (!await f.exists()) return '';
      return plain(await f.readAsString());
    } catch (_) {
      return '';
    }
  }

  static String plain(String html) {
    var s = html.replaceAll(_scriptStyle, ' ').replaceAll(_blockBreak, '\n').replaceAll(_tag, '');
    s = _decode(s);
    final lines = <String>[];
    for (final l in s.split('\n')) {
      final t = l.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).join(' ');
      if (t.isEmpty) {
        if (lines.isNotEmpty && lines.last != '') lines.add('');
      } else {
        lines.add(t);
      }
    }
    return lines.join('\n').trim();
  }

  static int wordCount(String text) => text.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).length;

  /// HTML içinde `id`'si verilen öğenin (boş bir <a>/<span> ise onu içeren paragrafın) düz metni (dipnot için).
  static String? elementText(String id, String html) {
    final re = RegExp('<([a-zA-Z][a-zA-Z0-9]*)\\b[^>]*\\b(?:id|name)\\s*=\\s*["\']${RegExp.escape(id)}["\'][^>]*>');
    final m = re.firstMatch(html);
    if (m == null) return null;
    final tag = m.group(1)!.toLowerCase();
    var text = '';
    if (tag != 'a' && tag != 'span') {
      final b = _balanced(tag, m.end, html);
      if (b != null) text = plain(b);
    }
    if (text.isEmpty) {
      final before = html.substring(0, m.start);
      final last = RegExp(r'<(p|li|div|aside|dd|blockquote)\b[^>]*>', caseSensitive: false).allMatches(before).lastOrNull;
      if (last != null) {
        final b = _balanced(last.group(1)!.toLowerCase(), last.end, html);
        if (b != null) text = plain(b);
      }
    }
    text = text.replaceAll(RegExp(r'^[\s↩︎↩⤴↑⏎]+|[\s↩︎↩⤴↑⏎]+$'), '');
    text = text.split('\n').where((l) => l.trim().isNotEmpty).join('\n');
    return text.isEmpty ? null : text.substring(0, math.min(text.length, 6000));
  }

  static String? _balanced(String tag, int start, String html) {
    final re = RegExp('<(/?)$tag\\b[^>]*>', caseSensitive: false);
    var depth = 1;
    for (final m in re.allMatches(html, start)) {
      final closing = m.group(1)!.isNotEmpty;
      if (!closing && m.group(0)!.endsWith('/>')) continue;
      depth += closing ? -1 : 1;
      if (depth == 0) return html.substring(start, m.start);
    }
    return null;
  }

  static String _decode(String s) {
    var out = s;
    _named.forEach((k, v) => out = out.replaceAll(k, v));
    if (!out.contains('&#')) return out;
    return out.replaceAllMapped(_entity, (m) {
      final code = int.tryParse(m.group(2)!, radix: m.group(1)!.isNotEmpty ? 16 : 10);
      if (code != null && code > 0 && code <= 0x10FFFF) return String.fromCharCode(code);
      return m.group(0)!;
    });
  }
}
