import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;

import '../epub/epub_zip.dart';
import 'html_text.dart';

class ArticleException implements Exception {
  final String message;
  ArticleException(this.message);
  @override
  String toString() => message;
}

enum BlockKind { heading, paragraph, quote, item, pre, image }

class ArticleBlock {
  final BlockKind kind;
  final String text;
  final int level;
  final String? src;
  const ArticleBlock(this.kind, this.text, {this.level = 0, this.src});
}

class ImageAsset {
  final String file, mime;
  final Uint8List data;
  const ImageAsset(this.file, this.mime, this.data);
}

class Article {
  final String title, author, url;
  final List<ArticleBlock> blocks;
  const Article(this.title, this.author, this.blocks, this.url);
}

const _ua = 'Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0 Safari/537.36';

/// Web makalesini indirip ana metnini ayıklar ve tek bölümlük bir EPUB dosyasına çevirir; adres PDF/EPUB ise dosya olduğu gibi alınır.
class ArticleImporter {
  static const _maxImages = 40;
  static const _maxImageBytes = 10000000;

  /// Paylaşılan metinden ilk web adresini çıkarır (yoksa null).
  static String? firstUrl(String text) {
    final m = RegExp(r'''https?://[^\s<>"']+''').firstMatch(text);
    return m?.group(0)?.replaceAll(RegExp(r'[.,);]+$'), '');
  }

  /// Adresten içe aktarılabilir bir dosya hazırlar. Tür, uzantıya değil içeriğe bakılarak anlaşılır.
  static Future<File> fetch(String raw, Directory workDir) async {
    final address = raw.trim();
    final uri = Uri.tryParse(address);
    if (uri == null || uri.host.isEmpty || (uri.scheme != 'http' && uri.scheme != 'https')) {
      throw ArticleException('Geçerli bir web adresi gir (http veya https).');
    }
    await workDir.create(recursive: true);
    final resp = await http.get(uri, headers: {
      'User-Agent': _ua,
      'Accept': 'application/pdf,application/epub+zip,text/html,application/xhtml+xml;q=0.9,*/*;q=0.5',
    }).timeout(const Duration(seconds: 40));
    if (resp.statusCode < 200 || resp.statusCode >= 300) throw ArticleException('Sayfa indirilemedi (HTTP ${resp.statusCode}).');
    final bytes = resp.bodyBytes;
    if (bytes.isEmpty) throw ArticleException('Sayfa boş geldi.');
    final headText = latin1.decode(bytes.take(256).toList(), allowInvalid: true);
    final mime = (resp.headers['content-type'] ?? '').toLowerCase();
    final ext = headText.startsWith('%PDF')
        ? 'pdf'
        : (headText.startsWith('PK') && (headText.contains('application/epub+zip') || mime.contains('epub')))
            ? 'epub'
            : null;
    if (ext != null) {
      final out = File(p.join(workDir.path, _fileName(address, resp.headers['content-disposition'] ?? '', ext)));
      await out.writeAsBytes(bytes);
      return out;
    }
    final charsetMatch = RegExp(r'charset=([\w-]+)').firstMatch(mime);
    final html = (charsetMatch?.group(1)?.toLowerCase().contains('8859') ?? false) ? latin1.decode(bytes) : utf8.decode(bytes, allowMalformed: true);
    final article = parse(html, address, uri.host);
    return _writeEpub(article, workDir, await _downloadImages(article));
  }

  static String? _imageExt(String mime) => switch (mime) {
        'image/jpeg' || 'image/jpg' => 'jpg',
        'image/png' => 'png',
        'image/webp' => 'webp',
        'image/gif' => 'gif',
        'image/svg+xml' => 'svg',
        'image/avif' => 'avif',
        _ => null,
      };

  static Future<Map<String, ImageAsset>> _downloadImages(Article a) async {
    final srcs = a.blocks.map((b) => b.src).whereType<String>().toSet().take(_maxImages).toList();
    final got = await Future.wait(srcs.map((src) async {
      try {
        final url = src.replaceAllMapped(RegExp(r'([?&]w=)(\d+)'), (m) => int.parse(m.group(2)!) > 1600 ? '${m.group(1)}1600' : m.group(0)!);
        final r = await http.get(Uri.parse(url), headers: {'Referer': a.url, 'User-Agent': _ua}).timeout(const Duration(seconds: 30));
        if (r.statusCode != 200) return null;
        final mime = (r.headers['content-type'] ?? '').toLowerCase().split(';').first.trim();
        if (r.bodyBytes.isEmpty || r.bodyBytes.length > _maxImageBytes || _imageExt(mime) == null) return null;
        return (src, r.bodyBytes, mime);
      } catch (_) {
        return null;
      }
    }));
    final out = <String, ImageAsset>{};
    var i = 0;
    for (final g in got.whereType<(String, Uint8List, String)>()) {
      i++;
      out[g.$1] = ImageAsset('images/img$i.${_imageExt(g.$3)}', g.$3 == 'image/jpg' ? 'image/jpeg' : g.$3, g.$2);
    }
    return out;
  }

  static String _fileName(String address, String disposition, String ext) {
    var base = '';
    final m = RegExp(r'''filename\*?=(?:UTF-8'')?["']?([^"';]+)''', caseSensitive: false).firstMatch(disposition);
    if (m != null) {
      try {
        base = Uri.decodeFull(m.group(1)!);
      } catch (_) {
        base = m.group(1)!;
      }
    }
    if (base.isEmpty) {
      final last = Uri.tryParse(address)?.pathSegments.lastOrNull ?? '';
      try {
        base = Uri.decodeFull(last);
      } catch (_) {
        base = last;
      }
    }
    if (base.isEmpty) base = Uri.tryParse(address)?.host ?? 'Belge';
    final dot = base.lastIndexOf('.');
    if (dot > 0) base = base.substring(0, dot);
    var safe = base.replaceAll(RegExp(r'[/\\:?*"<>|\n]'), ' ').trim();
    if (safe.length > 80) safe = safe.substring(0, 80);
    if (safe.isEmpty) safe = 'Belge';
    return '$safe.$ext';
  }

  static String? _first(String pattern, String s) => RegExp(pattern, caseSensitive: false).firstMatch(s)?.group(1);

  static String? _meta(String key, String html) {
    final k = RegExp.escape(key);
    return _first('''<meta[^>]+(?:property|name)\\s*=\\s*["']$k["'][^>]*content\\s*=\\s*["']([^"']*)["']''', html) ??
        _first('''<meta[^>]+content\\s*=\\s*["']([^"']*)["'][^>]*(?:property|name)\\s*=\\s*["']$k["']''', html);
  }

  static String _clean(String s) => HtmlText.plain(s).split(RegExp(r'\s+')).where((e) => e.isNotEmpty).join(' ');

  static String? _attr(String name, String attrs) {
    final m = RegExp('(?:^|\\s)$name\\s*=\\s*(?:"([^"]*)"|\'([^\']*)\')', caseSensitive: false).firstMatch(attrs);
    if (m == null) return null;
    final v = m.group(1) ?? m.group(2) ?? '';
    return HtmlText.plain(v);
  }

  static ArticleBlock? _imageBlock(String attrs, String base) {
    var raw = _attr('src', attrs) ?? _attr('data-src', attrs) ?? '';
    if (raw.isEmpty || raw.startsWith('data:')) {
      final set = _attr('srcset', attrs) ?? _attr('data-srcset', attrs);
      if (set != null) raw = set.split(',').first.trim().split(' ').first;
    }
    if (raw.isEmpty || raw.startsWith('data:')) return null;
    String abs;
    try {
      abs = Uri.parse(base).resolve(raw.replaceAll(' ', '%20')).toString();
    } catch (_) {
      return null;
    }
    if (!abs.startsWith('http://') && !abs.startsWith('https://')) return null;
    for (final k in const ['width', 'height']) {
      final d = double.tryParse(_attr(k, attrs) ?? '');
      if (d != null && d < 120) return null;
    }
    return ArticleBlock(BlockKind.image, _clean(_attr('alt', attrs) ?? ''), src: abs);
  }

  static Article parse(String html, String url, String host) {
    var title = _clean(_meta('og:title', html) ?? _first(r'<title[^>]*>([\s\S]*?)</title>', html) ?? host);
    if (title.isEmpty) title = host;
    final author = _clean(_meta('author', html) ?? _meta('article:author', html) ?? _meta('og:site_name', html) ?? host);

    var s = html.replaceAll(RegExp(r'<!--[\s\S]*?-->'), ' ');
    s = s.replaceAll(
        RegExp(r'<(script|style|noscript|svg|iframe|form|nav|header|footer|aside|figcaption|button|select|template)\b[\s\S]*?</\1\s*>', caseSensitive: false), ' ');

    String? longest(String tag) {
      String? best;
      for (final m in RegExp('<$tag\\b[^>]*>([\\s\\S]*?)</$tag\\s*>', caseSensitive: false).allMatches(s)) {
        final g = m.group(1)!;
        if (best == null || g.length > best.length) best = g;
      }
      return best;
    }

    final root = longest('article') ?? longest('main') ?? longest('body') ?? s;
    final blockRe = RegExp(r'<(h[1-6]|p|blockquote|pre|li)\b[^>]*>([\s\S]*?)</\1\s*>|<img\b([^>]*)>', caseSensitive: false);
    final blocks = <ArticleBlock>[];
    for (final m in blockRe.allMatches(root)) {
      if (m.group(1) == null) {
        final img = _imageBlock(m.group(3) ?? '', url);
        if (img != null && blocks.lastOrNull?.src != img.src) blocks.add(img);
        continue;
      }
      final tag = m.group(1)!.toLowerCase();
      final inner = m.group(2) ?? '';
      final text = tag == 'pre' ? HtmlText.plain(inner) : _clean(inner);
      final n = text.length;
      ArticleBlock b;
      switch (tag) {
        case 'p':
          final ends = text.isNotEmpty && '.!?:…”"’)'.contains(text[text.length - 1]);
          if (!(n >= 30 || (n >= 15 && ends))) continue;
          b = ArticleBlock(BlockKind.paragraph, text);
        case 'li':
          if (n < 20) continue;
          b = ArticleBlock(BlockKind.item, text);
        case 'blockquote':
          if (n < 20) continue;
          b = ArticleBlock(BlockKind.quote, text);
        case 'pre':
          if (n < 10) continue;
          b = ArticleBlock(BlockKind.pre, text);
        default:
          if (n < 3 || n > 150) continue;
          b = ArticleBlock(BlockKind.heading, text, level: int.tryParse(tag.substring(1)) ?? 2);
      }
      if (blocks.lastOrNull?.text == text) continue;
      blocks.add(b);
    }

    final firstB = blocks.firstOrNull;
    if (firstB != null && firstB.kind == BlockKind.heading && firstB.level == 1 && firstB.text.toLowerCase() == title.toLowerCase()) {
      blocks.removeAt(0);
    }
    if (blocks.fold<int>(0, (a, b) => a + b.text.length) < 500) {
      throw ArticleException('Makale metni çıkarılamadı. Sayfa giriş ya da JavaScript gerektiriyor olabilir.');
    }
    return Article(title, author, blocks, url);
  }

  static String _xml(String s) => s.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;').replaceAll('"', '&quot;');

  static String chapterXhtml(Article a, [Map<String, ImageAsset> images = const {}]) {
    final sb = StringBuffer('<h1>${_xml(a.title)}</h1>\n');
    if (a.author.isNotEmpty) sb.write('<p><em>${_xml(a.author)}</em></p>\n');
    var inList = false;
    for (final b in a.blocks) {
      if (b.kind != BlockKind.item && inList) {
        sb.write('</ul>\n');
        inList = false;
      }
      switch (b.kind) {
        case BlockKind.heading:
          final lv = b.level.clamp(2, 4);
          sb.write('<h$lv>${_xml(b.text)}</h$lv>\n');
        case BlockKind.paragraph:
          sb.write('<p>${_xml(b.text)}</p>\n');
        case BlockKind.quote:
          sb.write('<blockquote><p>${_xml(b.text)}</p></blockquote>\n');
        case BlockKind.pre:
          sb.write('<pre>${_xml(b.text)}</pre>\n');
        case BlockKind.image:
          final im = images[b.src];
          if (im != null) {
            sb.write('<figure style="margin:1em 0;text-align:center"><img src="${im.file}" alt="${_xml(b.text)}" style="max-width:100%;height:auto"/></figure>\n');
          }
        case BlockKind.item:
          if (!inList) {
            sb.write('<ul>\n');
            inList = true;
          }
          sb.write('<li>${_xml(b.text)}</li>\n');
      }
    }
    if (inList) sb.write('</ul>\n');
    final host = Uri.tryParse(a.url)?.host ?? a.url;
    sb.write('<p><a href="${_xml(a.url)}">${_xml(host)}</a></p>\n');
    return '<?xml version="1.0" encoding="UTF-8"?>\n<!DOCTYPE html>\n'
        '<html xmlns="http://www.w3.org/1999/xhtml"><head><meta charset="utf-8"/><title>${_xml(a.title)}</title></head>\n'
        '<body>\n$sb</body></html>';
  }

  static Future<File> _writeEpub(Article a, Directory parent, Map<String, ImageAsset> images) async {
    final work = Directory(p.join(parent.path, 'article-${DateTime.now().microsecondsSinceEpoch}'));
    await Directory(p.join(work.path, 'META-INF')).create(recursive: true);
    await Directory(p.join(work.path, 'OEBPS')).create(recursive: true);
    await File(p.join(work.path, 'mimetype')).writeAsString('application/epub+zip');
    await File(p.join(work.path, 'META-INF', 'container.xml')).writeAsString('<?xml version="1.0" encoding="UTF-8"?>\n'
        '<container version="1.0" xmlns="urn:oasis:names:tc:opendocument:xmlns:container">\n'
        '  <rootfiles><rootfile full-path="OEBPS/content.opf" media-type="application/oebps-package+xml"/></rootfiles>\n</container>');
    final imgs = images.values.toList()..sort((x, y) => x.file.compareTo(y.file));
    if (imgs.isNotEmpty) await Directory(p.join(work.path, 'OEBPS', 'images')).create(recursive: true);
    for (final im in imgs) {
      await File(p.join(work.path, 'OEBPS', im.file)).writeAsBytes(im.data);
    }
    final manifestImages = [for (var i = 0; i < imgs.length; i++) '<item id="img${i + 1}" href="${imgs[i].file}" media-type="${imgs[i].mime}"/>'].join();
    final id = DateTime.now().microsecondsSinceEpoch.toRadixString(16);
    await File(p.join(work.path, 'OEBPS', 'content.opf')).writeAsString('<?xml version="1.0" encoding="UTF-8"?>\n'
        '<package xmlns="http://www.idpf.org/2007/opf" version="3.0" unique-identifier="bookid">\n'
        '  <metadata xmlns:dc="http://purl.org/dc/elements/1.1/">\n'
        '    <dc:identifier id="bookid">urn:uuid:$id</dc:identifier>\n'
        '    <dc:title>${_xml(a.title)}</dc:title>\n'
        '    <dc:creator>${_xml(a.author)}</dc:creator>\n'
        '    <dc:language>en</dc:language>\n'
        '    <dc:source>${_xml(a.url)}</dc:source>\n'
        '  </metadata>\n'
        '  <manifest><item id="ch1" href="chapter.xhtml" media-type="application/xhtml+xml"/>$manifestImages</manifest>\n'
        '  <spine><itemref idref="ch1"/></spine>\n</package>');
    await File(p.join(work.path, 'OEBPS', 'chapter.xhtml')).writeAsString(chapterXhtml(a, images));
    var safe = a.title.replaceAll(RegExp(r'[/\\:?*"<>|\n]'), ' ').trim();
    if (safe.length > 60) safe = safe.substring(0, 60);
    if (safe.isEmpty) safe = 'Makale';
    final out = File(p.join(parent.path, '$safe.epub'));
    await zipEpubDirectory(work, out);
    await work.delete(recursive: true);
    return out;
  }
}
