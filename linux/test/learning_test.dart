import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:smart_reader/core/iso_date.dart';
import 'package:smart_reader/model/highlight.dart';
import 'package:smart_reader/model/highlight_reviews.dart';
import 'package:smart_reader/model/vocab.dart';

Highlight hl(String id, String book, String text, {DateTime? at}) => Highlight(
    id: id,
    bookID: book,
    bookTitle: book,
    text: text,
    createdAt: IsoDate.fromDateTime(at ?? DateTime.now()),
    updatedAt: IsoDate.fromDateTime(at ?? DateTime.now()));

void main() {
  test('ilişkili vurgular: farklı kitaptan, ortak anlamlı sözcüklü olanı bulur', () {
    final cur = [hl('1', 'A', 'Discipline and habit formation require consistent environment design every morning.')];
    final older = [
      hl('2', 'A', 'Discipline and habit formation require consistent environment design every morning.'), // aynı kitap: atlanır
      hl('3', 'B', 'Environment design shapes habit formation more than discipline ever could.'),
      hl('4', 'C', 'Completely unrelated sentence about volcanoes and geology of islands.'),
    ];
    final r = RelatedHighlights.find(cur, older);
    expect(r.length, 1);
    expect(r.single.$2.id, '3');
  });

  test('hatırlama destesi: yeni vurgular gelir, değerlendirilen çıkar, vadesi gelen geri döner', () {
    final dir = Directory.systemTemp.createTempSync('hr');
    final store = HighlightReviewStore(dir);
    final all = [
      hl('a', 'B', 'Yeni bir vurgu metni, hatırlama destesine girecek kadar uzun olmalı.'),
      hl('b', 'B', 'Eski vurgu', at: DateTime.now().subtract(const Duration(days: 40))), // çok kısa: uygun değil
      hl('c', 'B', 'Bir ay önceki ama yeterince uzun bir vurgu metni burada duruyor.', at: DateTime.now().subtract(const Duration(days: 40))),
    ];
    expect(store.deck(all, days: 7).map((h) => h.id), ['a']);
    store.review(all[0], ReviewGrade.good);
    expect(store.deck(all, days: 7), isEmpty); // değerlendirildi, vadesi gelmedi
    store.review(all[0], ReviewGrade.again);
    // "Bilmiyorum" 10 dk sonra tekrar: henüz vadesi gelmedi
    expect(store.isDue(all[0]), isFalse);
    dir.deleteSync(recursive: true);
  });
}
