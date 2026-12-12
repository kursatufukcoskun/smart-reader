import 'dart:math' as math;

import '../core/iso_date.dart';
import 'book.dart';
import 'fsrs.dart';
import 'synced_store.dart';

enum ReviewGrade { again, hard, good, easy }

class VocabDraft {
  final String word, paragraph, bookID, bookTitle;
  const VocabDraft(this.word, this.paragraph, this.bookID, this.bookTitle);

  static VocabDraft? make(String word, String paragraph, Book book) {
    final w = word.trim();
    if (w.isEmpty || w.split(RegExp(r'\s+')).length > 6) return null;
    return VocabDraft(w, paragraph, book.id, book.title);
  }
}

class VocabEntry implements Syncable {
  @override
  final String id;
  final String word, gloss, explanation, paragraph;
  final String? bookID;
  final String bookTitle;
  final String addedAt;
  final int box;
  final String dueAt;
  final int reviews;
  final String? updatedAt;

  /// null = kelime kartı; "card" = vurgudan üretilen soru/cevap kartı.
  final String? kind;

  /// FSRS durumu (isteğe bağlı alanlar: eski istemciler yok sayar, `box`/`dueAt` onlar için güncel tutulur).
  final double? stability, difficulty;
  final String? lastReview;

  VocabEntry({
    String? id,
    required this.word,
    required this.gloss,
    required this.explanation,
    required this.paragraph,
    this.bookID,
    required this.bookTitle,
    String? addedAt,
    this.box = 0,
    String? dueAt,
    this.reviews = 0,
    this.updatedAt,
    this.kind,
    this.stability,
    this.difficulty,
    this.lastReview,
  })  : id = id ?? newId(),
        addedAt = addedAt ?? IsoDate.now(),
        dueAt = dueAt ?? IsoDate.now();

  bool get isCard => kind == 'card';
  @override
  DateTime get stamp => IsoDate.tryParse(updatedAt) ?? IsoDate.parse(addedAt);
  bool get isDue => !IsoDate.parse(dueAt).isAfter(DateTime.now().toUtc());

  String get snippet {
    final text = paragraph.replaceAll('\n', ' ');
    final idx = text.toLowerCase().indexOf(word.toLowerCase());
    if (idx < 0) return text.length > 220 ? text.substring(0, 220) : text;
    final lo = math.max(0, idx - 140), hi = math.min(text.length, idx + word.length + 140);
    var s = text.substring(lo, hi);
    if (lo > 0) s = '…$s';
    if (hi < text.length) s = '$s…';
    return s;
  }

  VocabEntry copyWith({
    String? explanation,
    String? gloss,
    String? paragraph,
    int? box,
    String? dueAt,
    int? reviews,
    String? updatedAt,
    double? stability,
    double? difficulty,
    String? lastReview,
  }) =>
      VocabEntry(
        id: id,
        word: word,
        gloss: gloss ?? this.gloss,
        explanation: explanation ?? this.explanation,
        paragraph: paragraph ?? this.paragraph,
        bookID: bookID,
        bookTitle: bookTitle,
        addedAt: addedAt,
        box: box ?? this.box,
        dueAt: dueAt ?? this.dueAt,
        reviews: reviews ?? this.reviews,
        updatedAt: updatedAt ?? this.updatedAt,
        kind: kind,
        stability: stability ?? this.stability,
        difficulty: difficulty ?? this.difficulty,
        lastReview: lastReview ?? this.lastReview,
      );

  @override
  VocabEntry withUpdated(String s) => copyWith(updatedAt: s);

  @override
  Map<String, dynamic> toJson() => {
        'id': id,
        'word': word,
        'gloss': gloss,
        'explanation': explanation,
        'paragraph': paragraph,
        if (bookID != null) 'bookID': bookID,
        'bookTitle': bookTitle,
        'addedAt': addedAt,
        'box': box,
        'dueAt': dueAt,
        'reviews': reviews,
        if (updatedAt != null) 'updatedAt': updatedAt,
        if (kind != null) 'kind': kind,
        if (stability != null) 'stability': stability,
        if (difficulty != null) 'difficulty': difficulty,
        if (lastReview != null) 'lastReview': lastReview,
      };

  factory VocabEntry.fromJson(Map<String, dynamic> j) => VocabEntry(
        id: j['id'] as String,
        word: j['word'] as String,
        gloss: (j['gloss'] as String?) ?? '',
        explanation: (j['explanation'] as String?) ?? '',
        paragraph: (j['paragraph'] as String?) ?? '',
        bookID: j['bookID'] as String?,
        bookTitle: (j['bookTitle'] as String?) ?? '',
        addedAt: j['addedAt'] as String?,
        box: (j['box'] as num?)?.toInt() ?? 0,
        dueAt: j['dueAt'] as String?,
        reviews: (j['reviews'] as num?)?.toInt() ?? 0,
        updatedAt: j['updatedAt'] as String?,
        kind: j['kind'] as String?,
        stability: (j['stability'] as num?)?.toDouble(),
        difficulty: (j['difficulty'] as num?)?.toDouble(),
        lastReview: j['lastReview'] as String?,
      );
}

class VocabStore extends SyncedStore<VocabEntry> {
  VocabStore(super.dir) : super(name: 'vocab', fromJson: VocabEntry.fromJson);

  /// Kelime kartı yeterince pekişince (aralık ≥ 16 gün) çağrılır: dil öğrenme modunda "bilinen" sayılır.
  void Function(VocabEntry)? onMastered;

  static String glossOf(String explanation) {
    final first = explanation.split('\n').firstWhere((l) => l.trim().isNotEmpty, orElse: () => explanation);
    final t = first.replaceAll('*', '').trim();
    return t.length > 160 ? t.substring(0, 160) : t;
  }

  int get dueCount => items.where((e) => e.isDue).length;

  bool contains(VocabDraft d) => items.any((e) => e.bookID?.toUpperCase() == d.bookID.toUpperCase() && e.word.toLowerCase() == d.word.toLowerCase());

  /// Vurgudan üretilen soru/cevap kartı; aynı kitapta aynı soru varsa eklemez.
  bool addCard(String question, String answer, String quote, String bookID, String bookTitle) {
    final q = question.trim();
    if (items.any((e) => e.isCard && e.bookID?.toUpperCase() == bookID.toUpperCase() && e.word.toLowerCase() == q.toLowerCase())) {
      return false;
    }
    final back = answer + (quote.isEmpty ? '' : '\n\n> ${quote.replaceAll('\n', ' ')}');
    add(VocabEntry(word: q, gloss: glossOf(answer), explanation: back, paragraph: '', bookID: bookID, bookTitle: bookTitle, kind: 'card'),
        prepend: true);
    return true;
  }

  void addWord(VocabDraft d, String explanation) {
    final gloss = glossOf(explanation);
    final i = items.indexWhere((e) => e.bookID?.toUpperCase() == d.bookID.toUpperCase() && e.word.toLowerCase() == d.word.toLowerCase());
    if (i >= 0) {
      update(items[i].copyWith(explanation: explanation, gloss: gloss, paragraph: d.paragraph));
    } else {
      add(
          VocabEntry(
              word: d.word, gloss: gloss, explanation: explanation, paragraph: d.paragraph, bookID: d.bookID.toUpperCase(), bookTitle: d.bookTitle),
          prepend: true);
    }
  }

  void deleteBook(String bookID) =>
      deleteIds(items.where((e) => e.bookID?.toUpperCase() == bookID.toUpperCase()).map((e) => e.id).toList());

  static int _gradeNum(ReviewGrade g) => switch (g) { ReviewGrade.again => 1, ReviewGrade.hard => 2, ReviewGrade.good => 3, ReviewGrade.easy => 4 };

  ({double stability, double difficulty, double intervalDays, bool relearn}) _compute(VocabEntry e, ReviewGrade grade, DateTime now) {
    // Eski kayıtlar (FSRS durumu yok): kutudan başlangıç kararlılığı türet.
    double? s = e.stability, d = e.difficulty;
    if (s == null && e.reviews > 0) {
      s = Fsrs.stabilityFromBox(e.box);
      d = Fsrs.initialDifficulty(3);
    }
    final last = IsoDate.tryParse(e.lastReview) ?? IsoDate.tryParse(e.dueAt)?.subtract(Duration(minutes: (Fsrs.stabilityFromBox(e.box) * 1440).round())) ?? now;
    final elapsed = now.difference(last).inSeconds / 86400;
    return Fsrs.review(grade: _gradeNum(grade), stability: s, difficulty: d, elapsedDays: elapsed);
  }

  /// Düğmelerin altında gösterilen bir sonraki aralık tahmini ("10 dk", "3 g", "2 ay").
  String previewInterval(VocabEntry e, ReviewGrade grade) {
    final days = _compute(e, grade, DateTime.now().toUtc()).intervalDays;
    if (days <= 0) return '10 dk';
    if (days < 30) return '${days.round()} g';
    if (days < 365) return '${(days / 30).round()} ay';
    return '${(days / 365).toStringAsFixed(1)} yıl';
  }

  /// FSRS ile bir sonraki tekrarı hesaplar. `box` ve `dueAt` eski (Leitner) istemciler için de güncel tutulur.
  void review(String id, ReviewGrade grade) {
    final i = items.indexWhere((e) => e.id.toUpperCase() == id.toUpperCase());
    if (i < 0) return;
    final e = items[i];
    final now = DateTime.now().toUtc();
    final r = _compute(e, grade, now);
    final secs = r.intervalDays <= 0 ? 600 : (r.intervalDays * 86400).round();
    update(e.copyWith(
      box: Fsrs.boxFromInterval(r.intervalDays),
      dueAt: IsoDate.fromDateTime(now.add(Duration(seconds: secs))),
      reviews: e.reviews + 1,
      stability: r.stability,
      difficulty: r.difficulty,
      lastReview: IsoDate.fromDateTime(now),
    ));
    if (!e.isCard && r.intervalDays >= 16) onMastered?.call(e);
  }

  /// Anki uyumlu sekmeli metin.
  String exportText() {
    String clean(String s) => s.replaceAll('\t', ' ').replaceAll('\r', '').replaceAll('\n', '<br>');
    return items.map((e) {
      final front = '<b>${clean(e.word)}</b><br><i>${clean(e.snippet)}</i>';
      final back = clean(e.explanation.replaceAll('**', ''));
      return '$front\t$back\t${clean(e.bookTitle)}';
    }).join('\n');
  }
}
