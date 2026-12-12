import 'package:flutter_test/flutter_test.dart';
import 'package:smart_reader/core/article_importer.dart';

void main() {
  final para = 'Bu, makalenin gövdesinde yer alan oldukça uzun bir paragraftır ve yeterli metin içerir. ' * 4;
  final html = '''
<html><head><title>Site | Gerçek Başlık</title>
<meta property="og:title" content="Gerçek Başlık &amp; Daha Fazlası"><meta name="author" content="Ayşe Yazar"></head>
<body><nav><p>Ana sayfa Hakkımızda İletişim menü öğesi uzun uzun</p></nav>
<script>var x = "<p>script içi paragraf olmamalı olmamalı olmamalı</p>";</script>
<article><header><h1>Gerçek Başlık &amp; Daha Fazlası</h1></header>
<p>$para</p><h2>Alt başlık</h2><p>$para Kısa &quot;alıntı&quot; ve <em>vurgu</em> &amp; daha.</p>
<blockquote><p>Bu önemli bir alıntı cümlesidir ve yeterince uzundur.</p></blockquote>
<ul><li>Birinci madde yeterince uzun olsun diye yazıldı</li><li>kısa</li></ul>
<figure><img src="a.jpg" width="800"><figcaption>Görsel yazısı olmamalı olmamalı</figcaption></figure>
<p>$para</p></article><footer><p>Telif hakkı bilgisi footer içinde olmamalı olmamalı</p></footer></body></html>''';

  test('başlık, yazar ve ana içerik ayıklanır', () {
    final a = ArticleImporter.parse(html, 'https://example.com/yazi', 'example.com');
    expect(a.title, 'Gerçek Başlık & Daha Fazlası');
    expect(a.author, 'Ayşe Yazar');
    expect(a.blocks.length, 7);
    expect(a.blocks[5].src, 'https://example.com/a.jpg');
    final x = ArticleImporter.chapterXhtml(a);
    expect(x, contains('<h1>Gerçek Başlık &amp; Daha Fazlası</h1>'));
    expect(x, isNot(contains('Telif')));
    expect(x, isNot(contains('script içi')));
    expect(x, isNot(contains('Görsel yazısı')));
  });

  test('makale metni olmayan sayfa reddedilir', () {
    expect(() => ArticleImporter.parse('<html><body><p>Çok kısa.</p></body></html>', 'https://example.com', 'example.com'), throwsA(isA<ArticleException>()));
  });

  test('paylaşılan metinden adres bulunur', () {
    expect(ArticleImporter.firstUrl('Bak şuna: https://example.com/a?b=1 güzel.'), 'https://example.com/a?b=1');
  });
}
