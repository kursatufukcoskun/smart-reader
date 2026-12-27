import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:smart_reader/core/iso_date.dart';
import 'package:smart_reader/model/vocab.dart';
import 'package:smart_reader/model/vocab_recall.dart';
import 'package:smart_reader/sync/sync_progress.dart';
import 'package:smart_reader/ui/shared/file_drop.dart';

VocabEntry entry(String word, {String book = 'B1', String paragraph = '', int box = 0, String? dueAt, String? kind}) =>
    VocabEntry(id: word.toUpperCase(), word: word, gloss: '', explanation: '', paragraph: paragraph, bookID: book, bookTitle: book, box: box, dueAt: dueAt, kind: kind);

void main() {
  test('işaretleme betiği üç platformda aynı', () {
    final js = File('assets/reader_vocab.js').readAsStringSync().trim();
    final kt = File('../android/app/src/main/java/com/kursat/reader/model/VocabRecall.kt').readAsStringSync();
    final swift = File('../ios/Reader/Models/VocabRecall.swift').readAsStringSync();
    expect(kt.contains('"""\n$js\n"""'), isTrue);
    expect(swift.contains('#"""\n$js\n"""#'), isTrue);
  });

  test('gösterilecek kelimeler: kart, pekişmiş ve başka dilden olanlar elenir', () {
    final later = IsoDate.fromDateTime(DateTime.now().toUtc().add(const Duration(days: 60)));
    const en = 'She was not afraid of the storm and the wind that had come with it.';
    const de = 'Der Mann und die Frau sind nicht mit dem Zug nach Berlin gefahren.';
    final list = [
      entry('unwavering', book: 'B2', paragraph: en),
      entry('Zug', book: 'B2', paragraph: de),
      entry('Reise', paragraph: de), // bu kitaptan eklendi: dil süzülmez
      entry('soru', kind: 'card'),
      entry('mastered', box: 5, dueAt: later),
      entry('forgotten', box: 5), // vadesi gelmiş
      entry('kısa', book: 'B2'), // dili anlaşılmıyor
    ];
    final r = VocabRecall();
    expect(r.wordsFor(list, 'b1', 'en').map((w) => w[1]), ['unwavering', 'Reise', 'forgotten', 'kısa']);
    expect(r.wordsFor(list, 'b1', null).map((w) => w[1]), contains('Zug'));
  });

  test('karşılaşma sayısı: bölüm başına bir, kitaplar ayrı', () {
    final dir = Directory.systemTemp.createTempSync('enc');
    final s = EncounterStore(dir);
    s.record('v', 'b1', 3);
    s.record('v', 'b1', 3);
    expect(s.summary('v'), isNull);
    s.record('V', 'B1', 1);
    expect(s.items.single.chapters, [1, 3]);
    expect(s.summary('v'), '2 bölümde karşına çıktı');
    s.record('v', 'b2', 0);
    expect(s.summary('v'), '2 kitapta, 3 bölümde karşına çıktı');
    expect(VocabEncounter.fromJson(s.items.first.toJson()).toJson(), s.items.first.toJson());
    expect(s.items.first.id, 'V|B1');
    dir.deleteSync(recursive: true);
  });

  test('senkron yüzdesi: veri aşaması bitmeden 100 olmaz, kitap aşaması baytla ilerler', () {
    expect(SyncProgress.data(0, 12).percent, 0);
    expect(SyncProgress.data(6, 12).text, 'Senkronlanıyor %50');
    expect(SyncProgress.data(12, 12).percent, 99);
    expect(SyncProgress.books(1, 4, 0.5).text, 'Kitaplar yükleniyor (2/4) %37');
    expect(SyncProgress.books(3, 4, 1).percent, 100);
    expect(SyncProgress.books(0, 0, 0).percent, 0);
  });

  test('bırakılan adresler ayrılır, klasörler açılır', () async {
    final d = splitDropped(['file:///tmp/%C4%B0yi%20kitap%20100%25.epub', 'https://example.com/a.pdf', 'mailto:x@y.z', '']);
    expect(d.paths, ['/tmp/İyi kitap 100%.epub']);
    expect(d.urls, ['https://example.com/a.pdf']);
    final dir = Directory.systemTemp.createTempSync('drop');
    File('${dir.path}/alt/b.PDF').createSync(recursive: true);
    File('${dir.path}/a.epub').createSync();
    File('${dir.path}/not.txt').createSync();
    final files = await expandDropped([dir.path, '/x/tek.dosya']);
    expect(files.map((f) => f.path), ['${dir.path}/a.epub', '${dir.path}/alt/b.PDF', '/x/tek.dosya']);
    dir.deleteSync(recursive: true);
  });
}
