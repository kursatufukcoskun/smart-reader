import 'dart:math' as math;

/// Büyük/küçük harf ve aksan duyarsız arama için katlanmış metin + özgün konum eşlemesi.
class FoldedText {
  final String original;
  late final String folded;
  late final List<int> _map;

  static const _groups = {
    'a': 'àáâãäåāăą',
    'c': 'çćč',
    'd': 'ďđ',
    'e': 'èéêëēėęě',
    'g': 'ğ',
    'i': 'ìíîïīįıi',
    'l': 'ł',
    'n': 'ñńň',
    'o': 'òóôõöøōő',
    'r': 'ŕř',
    's': 'śšşș',
    't': 'ťţ',
    'u': 'ùúûüūůűų',
    'y': 'ýÿ',
    'z': 'źżž',
  };
  static final Map<String, String> _fold = {
    for (final e in _groups.entries)
      for (final c in e.value.split('')) c: e.key,
    'İ': 'i',
  };

  static String foldChar(String ch) {
    final direct = _fold[ch];
    if (direct != null) return direct;
    final low = ch.toLowerCase();
    return _fold[low] ?? low;
  }

  FoldedText(this.original) {
    final sb = StringBuffer();
    final idx = <int>[];
    var lastSpace = true;
    for (var i = 0; i < original.length; i++) {
      final ch = original[i];
      if (ch.trim().isEmpty) {
        if (lastSpace) continue;
        sb.write(' ');
        idx.add(i);
        lastSpace = true;
      } else {
        for (final c in foldChar(ch).split('')) {
          sb.write(c);
          idx.add(i);
        }
        lastSpace = false;
      }
    }
    folded = sb.toString();
    _map = idx;
  }

  int origStart(int foldedIndex) => _map.isEmpty ? 0 : _map[foldedIndex.clamp(0, _map.length - 1)];
  int origEnd(int foldedEndExclusive) => foldedEndExclusive <= 0 || _map.isEmpty ? 0 : _map[(foldedEndExclusive - 1).clamp(0, _map.length - 1)] + 1;

  static String foldQuery(String q) {
    final sb = StringBuffer();
    var lastSpace = true;
    for (var i = 0; i < q.length; i++) {
      final ch = q[i];
      if (ch.trim().isEmpty) {
        if (!lastSpace) {
          sb.write(' ');
          lastSpace = true;
        }
      } else {
        sb.write(foldChar(ch));
        lastSpace = false;
      }
    }
    return sb.toString().trim();
  }
}

class SearchMatch {
  final int occurrence;
  final String before, match, after;
  final int start, end;
  const SearchMatch(this.occurrence, this.before, this.match, this.after, this.start, this.end);
}

class SearchHit {
  final String location, before, match, after;
  final int? chapter, occurrence; // EPUB
  final int? page; // PDF
  const SearchHit(this.location, this.before, this.match, this.after, {this.chapter, this.occurrence, this.page});
}

class SearchText {
  static String collapse(String s) => s.split(RegExp(r'\s+')).where((e) => e.isNotEmpty).join(' ');

  static List<SearchMatch> matches(FoldedText text, String query, int limit) {
    final q = FoldedText.foldQuery(query);
    if (q.isEmpty) return [];
    final out = <SearchMatch>[];
    var from = 0, n = 0;
    final orig = text.original;
    while (out.length < limit) {
      final i = text.folded.indexOf(q, from);
      if (i < 0) break;
      final s = text.origStart(i), e = text.origEnd(i + q.length);
      out.add(SearchMatch(n, orig.substring(math.max(0, s - 50), s), orig.substring(s, e), orig.substring(e, math.min(orig.length, e + 70)), s, e));
      n++;
      from = i + q.length;
    }
    return out;
  }
}
