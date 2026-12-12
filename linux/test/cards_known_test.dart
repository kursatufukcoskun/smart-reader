import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:smart_reader/ai/prompts.dart';
import 'package:smart_reader/model/book_cards.dart';
import 'package:smart_reader/model/known_words.dart';
import 'package:smart_reader/model/synced_store.dart';

void main() {
  test('kitap kartı: spoiler koruması ve ad/takma ad eşleşmesi', () {
    final c = BookCard(bookID: 'B', name: 'Winston Smith', aliases: ['Winston'], firstChapter: 3, summary: 'Baş karakter.');
    expect(c.visibleAt(chapter: 2), isFalse);
    expect(c.visibleAt(chapter: 3), isTrue);
    expect(c.visibleAt(), isTrue);
    expect(c.matches('winston'), isTrue);
    expect(c.matches('  WINSTON smith! '), isTrue);
    expect(c.matches('Julia'), isFalse);
    final back = BookCard.fromJson(c.toJson());
    expect(back.aliases, ['Winston']);
    expect(back.firstChapter, 3);
    expect(back.kind, CardKind.other);
  });

  test('BookCardStore.upsert aynı kartı günceller, takma adları birleştirir', () {
    final dir = Directory.systemTemp.createTempSync('bc');
    final s = BookCardStore(dir);
    s.upsert(BookCard(bookID: 'B', name: 'Julia', kind: CardKind.person, summary: 'Bir kadın.', firstChapter: 2, asOfChapter: 2));
    final second = s.upsert(BookCard(bookID: 'B', name: 'julia', aliases: ['J.'], summary: 'Winston\'ın sevgilisi.', firstChapter: 5, asOfChapter: 5));
    expect(s.forBook('B').length, 1);
    expect(second.summary, contains('sevgilisi'));
    expect(second.firstChapter, 2); // ilk görülme korunur
    expect(second.asOfChapter, 5);
    expect(second.aliases, ['J.']);
    expect(s.visibleFor('B', chapter: 1), isEmpty);
    expect(s.visibleFor('B', chapter: 2).length, 1);
    dir.deleteSync(recursive: true);
  });

  test('bilinen kelimeler: normalize, tekrar ekleme yok, silme', () {
    final dir = Directory.systemTemp.createTempSync('kw');
    final s = KnownWordStore(dir);
    expect(s.mark('en', ['Ephemeral,', 'ephemeral', '"Fleeting"']), 2);
    expect(s.isKnown('en', 'EPHEMERAL'), isTrue);
    expect(s.isKnown('de', 'ephemeral'), isFalse);
    s.unmark('en', 'ephemeral');
    expect(s.isKnown('en', 'ephemeral'), isFalse);
    expect(s.items.first.id, 'en:fleeting');
    expect(s.deleted.containsKey('EN:EPHEMERAL'), isTrue);
    dir.deleteSync(recursive: true);
  });

  test('istemler: seviye ve bilinen kelimeler isteme eklenir; seviyesizse eski metin korunur', () {
    final plain = Prompts.glossBatch([(1, 'Hello world')], 4);
    expect(plain.contains('CEFR'), isFalse);
    final lv = Prompts.glossBatch([(1, 'Hello world')], 4, level: 'B2', known: ['cat', 'dog']);
    expect(lv, contains('CEFR B2'));
    expect(lv, contains('cat, dog'));
    expect(Prompts.hardWords('t', 'B').contains('orta-ileri (B2)'), isTrue);
    expect(Prompts.hardWords('t', 'B', level: 'C1').contains('C1'), isTrue);
    expect(Prompts.bookCards('K', 'metin', '').contains('SPOILER VERME'), isTrue);
  });

  test('yeni senkron dosyaları: id büyük harfe katlanarak birleşir', () {
    final (items, del) = SyncMerge.items<KnownWord>(
      local: [KnownWord(lang: 'en', word: 'cat', updatedAt: '2026-01-01T00:00:00Z')],
      remote: [KnownWord(lang: 'en', word: 'cat', updatedAt: '2026-02-01T00:00:00Z'), KnownWord(lang: 'en', word: 'dog', updatedAt: '2026-01-01T00:00:00Z')],
      localDeleted: {},
      remoteDeleted: {'en:dog': '2026-03-01T00:00:00Z'},
      idOf: (e) => e.id,
      stampOf: (e) => e.stamp,
    );
    expect(items.map((e) => e.word), ['cat']);
    expect(items.single.updatedAt, '2026-02-01T00:00:00Z');
    expect(del.keys, ['EN:DOG']);
  });
}
