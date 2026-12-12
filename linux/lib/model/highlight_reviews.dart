import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import '../core/iso_date.dart';
import '../core/json_file.dart';
import 'fsrs.dart';
import 'highlight.dart';
import 'vocab.dart';

class HighlightReviewState {
  final double stability, difficulty;
  final String last, due;
  final int reviews;
  const HighlightReviewState(this.stability, this.difficulty, this.last, this.due, this.reviews);

  Map<String, dynamic> toJson() => {'s': stability, 'd': difficulty, 'last': last, 'due': due, 'n': reviews};
  factory HighlightReviewState.fromJson(Map<String, dynamic> j) => HighlightReviewState(
      (j['s'] as num).toDouble(), (j['d'] as num).toDouble(), j['last'] as String, j['due'] as String, (j['n'] as num?)?.toInt() ?? 1);
}

/// Vurguların yeniden karşılaşma takvimi (FSRS). Cihaza özeldir, senkronlanmaz.
class HighlightReviewStore extends ChangeNotifier {
  final Directory dir;
  HighlightReviewStore(this.dir);

  Map<String, HighlightReviewState> states = {};
  File get _file => File(p.join(dir.path, 'highlight-reviews.json'));

  Future<void> load() async {
    final j = await JsonFile(_file).read();
    if (j is Map) {
      states = {for (final e in j.entries) '${e.key}'.toUpperCase(): HighlightReviewState.fromJson(Map<String, dynamic>.from(e.value as Map))};
    }
    notifyListeners();
  }

  /// Hatırlama destesine girebilecek vurgu mu (kısa notlar/başlıklar ve içgörüler hariç).
  static bool eligible(Highlight h) => !h.isInsight && h.text.trim().length >= 30 && h.text.length <= 700;

  bool isNew(Highlight h) => !states.containsKey(h.id.toUpperCase());

  bool isDue(Highlight h) {
    final s = states[h.id.toUpperCase()];
    return s != null && !IsoDate.parse(s.due).isAfter(DateTime.now().toUtc());
  }

  /// Dönemde yapılan yeni vurgular + vadesi gelen eski vurgular (en gecikenler önce).
  List<Highlight> deck(List<Highlight> all, {required int days, int limit = 30}) {
    final cutoff = DateTime.now().toUtc().subtract(Duration(days: days));
    final fresh = all.where((h) => eligible(h) && isNew(h) && IsoDate.parse(h.createdAt).isAfter(cutoff)).toList();
    final due = all.where((h) => eligible(h) && isDue(h)).toList()..sort((a, b) => states[a.id.toUpperCase()]!.due.compareTo(states[b.id.toUpperCase()]!.due));
    return [...due, ...fresh].take(limit).toList();
  }

  void review(Highlight h, ReviewGrade grade) {
    final key = h.id.toUpperCase();
    final cur = states[key];
    final g = switch (grade) { ReviewGrade.again => 1, ReviewGrade.hard => 2, ReviewGrade.good => 3, ReviewGrade.easy => 4 };
    final now = DateTime.now().toUtc();
    final elapsed = cur == null ? 0.0 : now.difference(IsoDate.parse(cur.last)).inSeconds / 86400;
    final r = Fsrs.review(grade: g, stability: cur?.stability, difficulty: cur?.difficulty, elapsedDays: elapsed);
    final secs = r.intervalDays <= 0 ? 600 : (r.intervalDays * 86400).round();
    states[key] = HighlightReviewState(r.stability, r.difficulty, IsoDate.fromDateTime(now), IsoDate.fromDateTime(now.add(Duration(seconds: secs))), (cur?.reviews ?? 0) + 1);
    JsonFile(_file).write({for (final e in states.entries) e.key: e.value.toJson()});
    notifyListeners();
  }
}

/// Önceki okumalardan, verilen vurgularla konu örtüşen vurguları bulur (basit anahtar sözcük örtüşmesi).
class RelatedHighlights {
  static const _stop = {
    'the', 'and', 'that', 'with', 'this', 'from', 'have', 'were', 'which', 'their', 'there', 'would', 'about', 'been', 'into', 'than', 'then', 'them',
    'için', 'daha', 'olarak', 'gibi', 'kadar', 'çünkü', 'ancak', 'fakat', 'veya', 'bile', 'sonra', 'önce', 'ise', 'olan', 'olduğu', 'bunu', 'şunu', 'diye',
  };

  static Set<String> _words(String t) => t.toLowerCase().split(RegExp(r'[^\p{L}]+', unicode: true)).where((w) => w.length >= 5 && !_stop.contains(w)).toSet();

  /// [current] ile [older] arasında en az 2 ortak anlamlı sözcüğü paylaşan ve farklı kitaptan olanlar (en çok [limit]).
  static List<(Highlight, Highlight)> find(List<Highlight> current, List<Highlight> older, {int limit = 8}) {
    final ow = {for (final h in older) h.id: _words('${h.text} ${h.note}')};
    final out = <(Highlight, Highlight, int)>[];
    for (final c in current) {
      final cw = _words('${c.text} ${c.note}');
      Highlight? best;
      var bestScore = 1;
      for (final o in older) {
        if (o.bookID.toUpperCase() == c.bookID.toUpperCase()) continue;
        final score = cw.intersection(ow[o.id]!).length;
        if (score > bestScore) {
          bestScore = score;
          best = o;
        }
      }
      if (best != null) out.add((c, best, bestScore));
    }
    out.sort((a, b) => b.$3.compareTo(a.$3));
    final seen = <String>{};
    return [for (final e in out) if (seen.add(e.$2.id)) (e.$1, e.$2)].take(limit).toList();
  }
}
