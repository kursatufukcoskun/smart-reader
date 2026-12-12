import 'dart:convert';
import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_reader/core/json_file.dart';
import 'package:smart_reader/epub/epub_zip.dart';
import 'package:smart_reader/model/enums.dart';
import 'package:smart_reader/model/highlight.dart';
import 'package:smart_reader/model/synced_store.dart';

void main() {
  test('birleştirme: yeni damga kazanır, silme kaydı kayıttan yeniyse kayıt düşer', () {
    final h1Old = Highlight(
        id: '11111111-2222-3333-4444-555555555555',
        bookID: 'AAAAAAAA-BBBB-5CCC-8DDD-EEEEEEEEEEEE',
        bookTitle: 'Test Book',
        text: 'First text',
        note: 'Old note',
        createdAt: '2026-11-06T08:00:00Z',
        updatedAt: '2026-11-06T08:00:00Z');
    final h1New = h1Old.copyWith(note: 'Updated note on iPad', color: HighlightColor.green, updatedAt: '2026-11-06T09:30:00Z');
    final h2 = Highlight(
        id: '22222222-2222-3333-4444-555555555555',
        bookID: 'AAAAAAAA-BBBB-5CCC-8DDD-EEEEEEEEEEEE',
        bookTitle: 'Test Book',
        text: 'Deleted text',
        createdAt: '2026-11-06T07:00:00Z',
        updatedAt: '2026-11-06T07:00:00Z');

    final (items, del) = SyncMerge.items<Highlight>(
      local: [h1Old, h2],
      remote: [h1New],
      localDeleted: {},
      remoteDeleted: {h2.id: '2026-11-06T09:00:00Z'},
      idOf: (e) => e.id,
      stampOf: (e) => e.stamp,
    );
    expect(items.length, 1);
    expect(items[0].note, 'Updated note on iPad');
    expect(items[0].color, HighlightColor.green);
    expect(del.containsKey(h2.id), isTrue);
  });

  test('iOS biçimindeki highlights.json okunur ve geri yazılınca aynı kalır', () {
    const ios =
        '{"deleted":{"22222222-2222-3333-4444-555555555555":"2026-11-06T09:00:00Z"},"items":[{"bookID":"AAAAAAAA-BBBB-5CCC-8DDD-EEEEEEEEEEEE","bookTitle":"Sample","chapter":1,"color":"yellow","createdAt":"2026-11-06T08:00:00Z","end":45,"id":"11111111-2222-3333-4444-555555555555","location":"Bölüm 2","note":"Önemli","start":10,"text":"Merhaba dünya","updatedAt":"2026-11-06T08:30:00Z"}],"version":1}';
    final j = jsonDecode(ios) as Map<String, dynamic>;
    final items = (j['items'] as List).map((e) => Highlight.fromJson(e as Map<String, dynamic>)).toList();
    expect(items.single.note, 'Önemli');
    expect(items.single.start, 10);
    expect(items.single.end, 45);
    final out = canonicalJson({'version': 1, 'items': items.map((e) => e.toJson()).toList(), 'deleted': j['deleted']});
    expect(out, ios);
  });

  test('EPUB yeniden paketleme: mimetype ilk girdi ve sıkıştırmasız', () async {
    final dir = Directory.systemTemp.createTempSync('epubdir');
    final zip = File('${dir.path}.epub');
    File('${dir.path}/mimetype').writeAsStringSync('application/epub+zip');
    Directory('${dir.path}/META-INF').createSync();
    File('${dir.path}/META-INF/container.xml').writeAsStringSync('<container/>' * 50);
    await zipEpubDirectory(dir, zip);
    final a = ZipDecoder().decodeBytes(await zip.readAsBytes());
    expect(a.files.first.name, 'mimetype');
    expect(a.files.first.compression, CompressionType.none);
    expect(utf8.decode(a.findFile('META-INF/container.xml')!.content), '<container/>' * 50);
    dir.deleteSync(recursive: true);
    zip.deleteSync();
  });
}
