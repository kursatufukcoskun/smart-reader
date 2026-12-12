import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:smart_reader/epub/epub_package.dart';
import 'package:smart_reader/model/book.dart';

void main() {
  seriesTests();
  test('EPUB 3 nav ile spine, içindekiler ve meta okunur', () async {
    final d = Directory.systemTemp.createTempSync('sr_epub');
    void w(String path, String body) {
      File('${d.path}/$path')
        ..createSync(recursive: true)
        ..writeAsStringSync(body);
    }

    w('META-INF/container.xml',
        '<container><rootfiles><rootfile full-path="OEBPS/content.opf"/></rootfiles></container>');
    w('OEBPS/content.opf', '''<package xmlns:dc="http://purl.org/dc/elements/1.1/">
<metadata><dc:title>Kitap</dc:title><dc:creator>Yazar</dc:creator></metadata>
<manifest>
<item id="nav" href="nav.xhtml" media-type="application/xhtml+xml" properties="nav"/>
<item id="c1" href="c%201.xhtml" media-type="application/xhtml+xml"/>
<item id="c2" href="c2.xhtml" media-type="application/xhtml+xml"/>
</manifest>
<spine><itemref idref="c1"/><itemref idref="c2"/></spine></package>''');
    w('OEBPS/nav.xhtml', '''<html xmlns:epub="x"><body><nav epub:type="toc"><ol>
<li><a href="c%201.xhtml">Bir</a><ol><li><a href="c2.xhtml#s">Alt</a></li></ol></li></ol></nav></body></html>''');
    w('OEBPS/c 1.xhtml', '<html><body>a</body></html>');
    w('OEBPS/c2.xhtml', '<html><body>b</body></html>');

    final pkg = await EpubPackage.load(d);
    expect(pkg.title, 'Kitap');
    expect(pkg.author, 'Yazar');
    expect(pkg.spine.length, 2);
    expect(pkg.toc.map((t) => (t.title, t.level, t.spineIndex, t.fragment)),
        [('Bir', 0, 0, null), ('Alt', 1, 1, 's')]);
    d.deleteSync(recursive: true);
  });
}

void seriesTests() {
  Future<EpubPackage> load(String metaXml) async {
    final d = Directory.systemTemp.createTempSync('sr_series');
    void w(String path, String body) => File('${d.path}/$path')
      ..createSync(recursive: true)
      ..writeAsStringSync(body);
    w('META-INF/container.xml', '<container><rootfiles><rootfile full-path="c.opf"/></rootfiles></container>');
    w('c.opf', '<package><metadata>$metaXml</metadata><manifest><item id="a" href="a.xhtml" media-type="application/xhtml+xml"/></manifest><spine><itemref idref="a"/></spine></package>');
    w('a.xhtml', '<html><body>x</body></html>');
    final p = await EpubPackage.load(d);
    d.deleteSync(recursive: true);
    return p;
  }

  test('Calibre serisi okunur', () async {
    final p = await load('<meta name="calibre:series" content="Dune"/><meta name="calibre:series_index" content="2.0"/>');
    expect(p.series, 'Dune');
    expect(p.seriesIndex, 2.0);
  });

  test('EPUB 3 belongs-to-collection okunur', () async {
    final p = await load('<meta property="belongs-to-collection" id="c1">Vakıf</meta><meta refines="#c1" property="group-position">3</meta>');
    expect(p.series, 'Vakıf');
    expect(p.seriesIndex, 3.0);
  });

  test('seri alanları senkron kaydında gidip gelir', () {
    final b = Book(id: 'A', title: 'T', kind: 'epub', addedAt: '2026-01-01T00:00:00Z', series: 'Dune', seriesIndex: 2, collections: ['Yaz']);
    final e = b.toSyncEntry();
    expect(e['series'], 'Dune');
    final back = Book.fromEntry(e);
    expect(back.series, 'Dune');
    expect(back.seriesIndex, 2);
    expect(back.collections, ['Yaz']);
    expect(Book.fromJson(b.toJson()).collections, ['Yaz']);
  });
}
