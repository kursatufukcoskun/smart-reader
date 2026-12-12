import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:smart_reader/core/iso_date.dart';
import 'package:smart_reader/model/vocab.dart';
import 'package:smart_reader/model/fsrs.dart';

void main() {
  vocabTests();
  test('ilk tekrar: kararlılık ve zorluk derecelendirmeye göre başlar, "Bilmiyorum" kısa aralık verir', () {
    final again = Fsrs.review(grade: 1, elapsedDays: 0);
    expect(again.relearn, isTrue);
    expect(again.intervalDays, 0);
    final good = Fsrs.review(grade: 3, elapsedDays: 0);
    final easy = Fsrs.review(grade: 4, elapsedDays: 0);
    expect(good.stability, closeTo(3.7145, 1e-6));
    expect(easy.stability, greaterThan(good.stability));
    expect(easy.difficulty, lessThan(good.difficulty));
    expect(good.intervalDays, closeTo(good.stability, 0.01)); // %90 hedefte aralık = kararlılık
  });

  test('başarılı tekrarlar aralığı büyütür; zor kartlar daha yavaş büyür', () {
    var s = Fsrs.review(grade: 3, elapsedDays: 0);
    var prev = s.intervalDays;
    for (var i = 0; i < 4; i++) {
      s = Fsrs.review(grade: 3, stability: s.stability, difficulty: s.difficulty, elapsedDays: s.intervalDays);
      expect(s.intervalDays, greaterThan(prev));
      prev = s.intervalDays;
    }
    final hard = Fsrs.review(grade: 2, stability: 10, difficulty: 5, elapsedDays: 10);
    final good = Fsrs.review(grade: 3, stability: 10, difficulty: 5, elapsedDays: 10);
    final easy = Fsrs.review(grade: 4, stability: 10, difficulty: 5, elapsedDays: 10);
    expect(hard.intervalDays, lessThan(good.intervalDays));
    expect(good.intervalDays, lessThan(easy.intervalDays));
  });

  test('unutma kararlılığı düşürür ve kartı yeniden öğrenmeye alır', () {
    final r = Fsrs.review(grade: 1, stability: 30, difficulty: 5, elapsedDays: 30);
    expect(r.relearn, isTrue);
    expect(r.stability, lessThan(30));
  });

  test('hatırlanma olasılığı zamanla azalır; aralıkta tam hedefe eşittir', () {
    expect(Fsrs.retrievability(0, 5), closeTo(1, 1e-9));
    expect(Fsrs.retrievability(5, 5), closeTo(0.9, 1e-6));
    expect(Fsrs.retrievability(20, 5), lessThan(Fsrs.retrievability(5, 5)));
  });

  test('eski istemcilerin göreceği Leitner kutusu aralıkla artar', () {
    expect([for (final d in [0.0, 1.0, 3.0, 7.0, 16.0, 40.0]) Fsrs.boxFromInterval(d)], [0, 1, 2, 3, 4, 5]);
  });
}

void vocabTests() {
  test('VocabStore.review FSRS alanlarını ve eski kutu/vade alanlarını günceller', () async {
    final dir = Directory.systemTemp.createTempSync('vocab');
    final store = VocabStore(dir);
    final e = VocabEntry(word: 'ephemeral', gloss: 'geçici', explanation: 'x', paragraph: '', bookTitle: 'B');
    store.add(e);
    final id = store.items.single.id;
    store.review(id, ReviewGrade.good);
    var cur = store.items.single;
    expect(cur.stability, isNotNull);
    expect(cur.reviews, 1);
    final firstDue = IsoDate.parse(cur.dueAt);
    expect(firstDue.isAfter(DateTime.now().toUtc().add(const Duration(days: 2))), isTrue);
    expect(cur.box, greaterThanOrEqualTo(2));
    store.review(id, ReviewGrade.again);
    cur = store.items.single;
    expect(cur.box, 0);
    expect(IsoDate.parse(cur.dueAt).difference(DateTime.now().toUtc()).inMinutes, lessThanOrEqualTo(11));
    // JSON gidiş-dönüş: FSRS alanları korunur
    final back = VocabEntry.fromJson(cur.toJson());
    expect(back.stability, cur.stability);
    expect(back.lastReview, cur.lastReview);
    dir.deleteSync(recursive: true);
  });
}
