import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:xml/xml.dart';

class SpineItem {
  final String id;
  final File file;
  SpineItem(this.id, this.file);
}

class TocEntry {
  final String title;
  final int level;
  final int spineIndex;
  final String? fragment;
  TocEntry(this.title, this.level, this.spineIndex, this.fragment);
}

class EpubException implements Exception {
  final String message;
  EpubException(this.message);
  @override
  String toString() => message;
}

class _Item {
  final String href, type, props;
  _Item(this.href, this.type, this.props);
}

/// container.xml → OPF → spine ve içindekiler. Açılmış (zip'ten çıkarılmış) klasör üzerinde çalışır.
class EpubPackage {
  final Directory root;
  final File opf;
  final String title;
  final String author;
  final List<SpineItem> spine;
  final List<TocEntry> toc;
  final File? cover;

  /// Seri bilgisi (Calibre `calibre:series` ya da EPUB 3 `belongs-to-collection`).
  final String? series;
  final double? seriesIndex;

  EpubPackage(this.root, this.opf, this.title, this.author, this.spine, this.toc, this.cover, {this.series, this.seriesIndex});

  static String _local(XmlName n) => n.local;

  static (File, String?) _resolve(String href, File base) {
    final i = href.indexOf('#');
    final raw = i >= 0 ? href.substring(0, i) : href;
    final frag = i >= 0 ? href.substring(i + 1) : null;
    String decoded;
    try {
      decoded = Uri.decodeFull(raw);
    } catch (_) {
      decoded = raw;
    }
    return (File(p.normalize(p.join(base.parent.path, decoded))), frag);
  }

  static Future<EpubPackage> load(Directory root) async {
    final container = File(p.join(root.path, 'META-INF', 'container.xml'));
    if (!await container.exists()) throw EpubException('container.xml bulunamadı.');
    final rootfile = XmlDocument.parse(await container.readAsString())
        .descendantElements
        .where((e) => _local(e.name) == 'rootfile')
        .firstOrNull;
    final rel = rootfile?.getAttribute('full-path');
    if (rel == null) throw EpubException('container.xml bulunamadı.');
    String decodedRel;
    try {
      decodedRel = Uri.decodeFull(rel);
    } catch (_) {
      decodedRel = rel;
    }
    final opf = File(p.join(root.path, decodedRel));
    if (!await opf.exists()) throw EpubException('OPF dosyası okunamadı.');

    final doc = XmlDocument.parse(await opf.readAsString());
    String firstText(String name) {
      for (final e in doc.descendantElements) {
        if (_local(e.name) == name) {
          final t = e.innerText.trim();
          if (t.isNotEmpty) return t;
        }
      }
      return '';
    }

    final manifest = <String, _Item>{};
    final spineIds = <String>[];
    String? spineToc, coverMeta, series, seriesIndexRaw, collectionId;
    final refines = <String, String>{};
    for (final e in doc.descendantElements) {
      switch (_local(e.name)) {
        case 'item':
          final id = e.getAttribute('id'), href = e.getAttribute('href');
          if (id != null && href != null) {
            manifest[id] = _Item(href, e.getAttribute('media-type') ?? '', e.getAttribute('properties') ?? '');
          }
        case 'itemref':
          final r = e.getAttribute('idref');
          if (r != null) spineIds.add(r);
        case 'spine':
          spineToc = e.getAttribute('toc');
        case 'meta':
          final name = e.getAttribute('name');
          if (name == 'cover') coverMeta = e.getAttribute('content');
          if (name == 'calibre:series') series = e.getAttribute('content');
          if (name == 'calibre:series_index') seriesIndexRaw = e.getAttribute('content');
          final prop = e.getAttribute('property');
          if (prop == 'belongs-to-collection' && series == null) {
            series = e.innerText.trim();
            collectionId = e.getAttribute('id');
          }
          if (prop == 'group-position') {
            final ref = e.getAttribute('refines');
            if (ref != null) refines[ref.replaceFirst('#', '')] = e.innerText.trim();
          }
      }
    }

    final spine = <SpineItem>[
      for (final id in spineIds)
        if (manifest[id] != null) SpineItem(id, _resolve(manifest[id]!.href, opf).$1),
    ];
    if (spine.isEmpty) throw EpubException('Kitapta okunabilir bölüm yok.');

    File? tocFile;
    final nav = manifest.values.where((i) => i.props.split(RegExp(r'\s+')).contains('nav')).firstOrNull;
    if (nav != null) {
      tocFile = _resolve(nav.href, opf).$1;
    } else if (spineToc != null && manifest[spineToc] != null) {
      tocFile = _resolve(manifest[spineToc]!.href, opf).$1;
    } else {
      final ncx = manifest.values.where((i) => i.type == 'application/x-dtbncx+xml').firstOrNull;
      if (ncx != null) tocFile = _resolve(ncx.href, opf).$1;
    }

    final toc = <TocEntry>[];
    if (tocFile != null && await tocFile.exists()) {
      final spinePaths = spine.map((s) => p.normalize(s.file.path)).toList();
      for (final raw in _parseToc(XmlDocument.parse(await tocFile.readAsString()))) {
        if (raw.title.isEmpty || raw.src.isEmpty) continue;
        final (file, frag) = _resolve(raw.src, tocFile);
        final idx = spinePaths.indexOf(p.normalize(file.path));
        if (idx >= 0) toc.add(TocEntry(raw.title, raw.level, idx, frag));
      }
    }
    if (toc.isEmpty) {
      for (var i = 0; i < spine.length; i++) {
        toc.add(TocEntry('Bölüm ${i + 1}', 0, i, null));
      }
    }

    File? cover;
    final coverItem = manifest.values.where((i) => i.props.contains('cover-image')).firstOrNull;
    if (coverItem != null) {
      cover = _resolve(coverItem.href, opf).$1;
    } else if (coverMeta != null && manifest[coverMeta] != null) {
      cover = _resolve(manifest[coverMeta]!.href, opf).$1;
    }
    if (cover != null && !await cover.exists()) cover = null;

    if (seriesIndexRaw == null && collectionId != null) seriesIndexRaw = refines[collectionId];
    final cleanSeries = series?.trim();
    return EpubPackage(root, opf, firstText('title'), firstText('creator'), spine, toc, cover,
        series: (cleanSeries == null || cleanSeries.isEmpty) ? null : cleanSeries, seriesIndex: double.tryParse(seriesIndexRaw ?? ''));
  }

  static String _clean(String s) => s.trim().split(RegExp(r'\s+')).join(' ');

  static List<({String title, String src, int level})> _parseToc(XmlDocument doc) {
    final out = <({String title, String src, int level})>[];
    // EPUB 2 NCX
    void walkNcx(XmlElement e, int level) {
      for (final c in e.childElements.where((c) => _local(c.name) == 'navPoint')) {
        final label = c.childElements.where((x) => _local(x.name) == 'navLabel').firstOrNull;
        final content = c.childElements.where((x) => _local(x.name) == 'content').firstOrNull;
        out.add((title: _clean(label?.innerText ?? ''), src: content?.getAttribute('src') ?? '', level: level));
        walkNcx(c, level + 1);
      }
    }

    final navMap = doc.descendantElements.where((e) => _local(e.name) == 'navMap').firstOrNull;
    if (navMap != null) {
      walkNcx(navMap, 0);
      return out;
    }
    // EPUB 3 nav
    final nav = doc.descendantElements.where((e) {
      if (_local(e.name) != 'nav') return false;
      final t = e.getAttribute('epub:type') ?? e.getAttribute('type') ?? '';
      return t.contains('toc');
    }).firstOrNull;
    if (nav == null) return out;
    void walkOl(XmlElement ol, int level) {
      for (final li in ol.childElements.where((c) => _local(c.name) == 'li')) {
        for (final c in li.childElements) {
          final n = _local(c.name);
          if (n == 'a' || n == 'span') {
            final href = c.getAttribute('href');
            if (href != null) out.add((title: _clean(c.innerText), src: href, level: level));
          } else if (n == 'ol') {
            walkOl(c, level + 1);
          }
        }
      }
    }

    for (final ol in nav.childElements.where((c) => _local(c.name) == 'ol')) {
      walkOl(ol, 0);
    }
    return out;
  }
}
