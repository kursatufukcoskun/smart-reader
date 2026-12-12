import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:archive/archive_io.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;
import 'package:pdfrx/pdfrx.dart';

import '../core/book_identity.dart';
import '../core/html_text.dart';
import '../core/iso_date.dart';
import '../core/json_file.dart';
import '../epub/epub_package.dart';
import 'book.dart';

enum LibrarySort {
  lastRead('Son okunan'),
  added('Eklenme tarihi'),
  byTitle('Başlık'),
  byAuthor('Yazar'),
  byProgress('İlerleme');

  final String title;
  const LibrarySort(this.title);
}

class RemoteProgressOffer {
  final int position;
  final double scrollFraction, progress;
  final String updatedAt;

  /// Diğer cihazın adı ve o konumdaki kısa metin (varsa).
  final String? device, snippet;
  const RemoteProgressOffer(this.position, this.scrollFraction, this.progress, this.updatedAt, {this.device, this.snippet});

  @override
  bool operator ==(Object other) =>
      other is RemoteProgressOffer && other.position == position && other.scrollFraction == scrollFraction && other.updatedAt == updatedAt;
  @override
  int get hashCode => Object.hash(position, scrollFraction, updatedAt);
}

class LibraryException implements Exception {
  final String message;
  LibraryException(this.message);
  @override
  String toString() => message;
}

class LibraryStore extends ChangeNotifier {
  final Directory base;
  List<Book> books = [];

  /// Her yerden silinen kitaplar: kimlik -> ISO tarih.
  Map<String, String> deleted = {};
  LibrarySort sort = LibrarySort.lastRead;
  final Map<String, RemoteProgressOffer> remoteOffers = {};
  VoidCallback? onChanged;
  Timer? _timer;

  LibraryStore(this.base);

  File get _index => File(p.join(base.path, 'books.json'));
  File get _deletedFile => File(p.join(base.path, 'library-deleted.json'));
  File get _sortFile => File(p.join(base.path, 'library-sort.json'));

  File pdfFile(Book b) => File(p.join(base.path, '${b.id}.pdf'));
  Directory epubRoot(Book b) => Directory(p.join(base.path, '${b.id}-x'));
  File? coverOf(Book b) => b.coverFile == null ? null : File(p.join(base.path, b.coverFile!));
  static String driveBookName(String id, String kind) => 'book-${id.toUpperCase()}.$kind';
  static String driveCoverName(String id) => 'cover-${id.toUpperCase()}.jpg';

  Future<void> load() async {
    final j = await JsonFile(_index).read();
    if (j is List) books = j.map((e) => Book.fromJson(e as Map<String, dynamic>)).toList();
    final d = await JsonFile(_deletedFile).read();
    if (d is Map) deleted = {for (final e in d.entries) '${e.key}': '${e.value}'};
    final s = await JsonFile(_sortFile).read();
    if (s is Map) sort = LibrarySort.values.firstWhere((e) => e.name == s['sort'], orElse: () => LibrarySort.lastRead);
    notifyListeners();
    unawaited(_backfillMetrics());
  }

  Future<void> setSort(LibrarySort s) async {
    sort = s;
    notifyListeners();
    await JsonFile(_sortFile).write({'sort': s.name});
  }

  Book? book(String id) => books.where((b) => b.id.toUpperCase() == id.toUpperCase()).firstOrNull;

  List<Book> get sorted {
    final l = [...books];
    switch (sort) {
      case LibrarySort.added:
        l.sort((a, b) => IsoDate.parse(b.addedAt).compareTo(IsoDate.parse(a.addedAt)));
      case LibrarySort.byTitle:
        l.sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
      case LibrarySort.byAuthor:
        l.sort((a, b) {
          if (a.author.isEmpty != b.author.isEmpty) return a.author.isNotEmpty ? -1 : 1;
          return a.author.toLowerCase().compareTo(b.author.toLowerCase());
        });
      case LibrarySort.byProgress:
        l.sort((a, b) => b.progress.compareTo(a.progress));
      case LibrarySort.lastRead:
        l.sort((a, b) {
          final la = a.lastReadAt, lb = b.lastReadAt;
          if (la != null && lb != null) return lb.compareTo(la);
          if (la != null) return -1;
          if (lb != null) return 1;
          return IsoDate.parse(b.addedAt).compareTo(IsoDate.parse(a.addedAt));
        });
    }
    return l;
  }

  List<String> get allTags {
    final s = books.expand((b) => b.tags ?? const <String>[]).toSet().toList();
    s.sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    return s;
  }

  // ---- Kayıt ----

  void _changed({bool sync = true}) {
    notifyListeners();
    _timer?.cancel();
    _timer = Timer(const Duration(milliseconds: 800), save);
    if (sync) onChanged?.call();
  }

  Future<void> save() async {
    await JsonFile(_index).write(books.map((b) => b.toJson()).toList());
    await JsonFile(_deletedFile).write(deleted);
  }

  void update(Book book) {
    final i = books.indexWhere((b) => b.id.toUpperCase() == book.id.toUpperCase());
    if (i < 0) return;
    final old = books[i];
    final moved = book.position != old.position || book.scrollFraction != old.scrollFraction;
    books = [...books]..[i] = book.copyWith(progressUpdatedAt: moved ? IsoDate.now() : old.progressUpdatedAt);
    _changed(sync: moved || book.tagsUpdatedAt != old.tagsUpdatedAt);
  }

  /// Okuyucudan gelen konumu kaydeder; ilerleme yeniden hesaplanır.
  void saveProgress(String id, int position, double fraction) {
    final b = book(id);
    if (b == null) return;
    update(b.copyWith(position: position, scrollFraction: fraction).recomputed());
  }

  void setSnippet(String id, String text) {
    final b = book(id);
    final t = text.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (b == null || t.isEmpty || t == b.snippet) return;
    update(b.copyWith(snippet: t.length > 120 ? t.substring(0, 120) : t));
  }

  void touch(String id) {
    final b = book(id);
    if (b != null) update(b.copyWith(lastOpened: IsoDate.now()));
  }

  void updateInfo(String id, String title, String author) {
    final b = book(id);
    final t = title.trim();
    if (b == null || t.isEmpty) return;
    update(b.copyWith(title: t, author: author.trim(), tagsUpdatedAt: IsoDate.now()));
  }

  void setTags(String id, List<String> tags) {
    final b = book(id);
    if (b == null) return;
    update(b.copyWith(tags: tags, clearTags: tags.isEmpty, tagsUpdatedAt: IsoDate.now()));
  }

  void setCover(String id, String file) {
    final b = book(id);
    if (b != null) update(b.copyWith(coverFile: file));
  }

  // ---- Başka cihazdaki konum teklifi ----

  bool isSignificant(Book b, int position, double fraction) =>
      b.isPdf ? position != b.position : (position != b.position || (fraction - b.scrollFraction).abs() > 0.05);

  void offerRemoteProgress(String id, RemoteProgressOffer o) {
    final k = id.toUpperCase();
    if (remoteOffers[k] != o) {
      remoteOffers[k] = o;
      notifyListeners();
    }
  }

  void clearRemoteOffer(String id) {
    if (remoteOffers.remove(id.toUpperCase()) != null) notifyListeners();
  }

  /// "Burada kal": yerel konum yeni damga alır ve bir sonraki senkronda uzaktakinin yerine geçer.
  void keepLocalProgress(String id) {
    clearRemoteOffer(id);
    final b = book(id);
    if (b == null) return;
    books = [for (final x in books) x.id == b.id ? x.copyWith(progressUpdatedAt: IsoDate.now()) : x];
    _changed();
  }

  /// Başka cihazdan gelen konumu uygular (damga uzaktakinden alınır).
  void applyRemoteProgress(String id, int position, double fraction, String updatedAt) {
    final b = book(id);
    if (b == null) return;
    final n = b.isEpub ? (b.chapterWords?.length ?? 0) : (b.pagesTotal ?? 0);
    final pos = n > 0 ? position.clamp(0, n - 1) : math.max(position, 0);
    final nb = b.copyWith(position: pos, scrollFraction: fraction.clamp(0.0, 1.0), progressUpdatedAt: updatedAt).recomputed();
    books = [for (final x in books) x.id == b.id ? nb : x];
    _changed(sync: false);
  }

  // ---- Silme ----

  Future<void> _removeFiles(Book b) async {
    try {
      final f = pdfFile(b);
      if (await f.exists()) await f.delete();
      final r = epubRoot(b);
      if (await r.exists()) await r.delete(recursive: true);
      final c = coverOf(b);
      if (c != null && await c.exists()) await c.delete();
    } catch (_) {}
  }

  Future<void> delete(Book b) async {
    await _removeFiles(b);
    books = books.where((x) => x.id.toUpperCase() != b.id.toUpperCase()).toList();
    _changed(sync: false);
  }

  /// Kitabı bulutla birlikte tüm cihazlardan siler.
  Future<void> deleteEverywhere(Book b) async {
    deleted = {...deleted, b.id.toUpperCase(): IsoDate.now()};
    await delete(b);
    onChanged?.call();
  }

  // ---- Senkron ----

  Future<void> applyRemoteLibrary(List<Map<String, dynamic>> entries, Map<String, String> del) async {
    deleted = del;
    final keep = entries.map((e) => (e['id'] as String).toUpperCase()).toSet();
    for (final b in books.where((b) => !keep.contains(b.id.toUpperCase()))) {
      await _removeFiles(b);
    }
    final list = books.where((b) => keep.contains(b.id.toUpperCase())).toList();
    for (final e in entries) {
      final i = list.indexWhere((b) => b.id.toUpperCase() == (e['id'] as String).toUpperCase());
      if (i >= 0) {
        final cur = list[i];
        final curStamp = IsoDate.parse(cur.tagsUpdatedAt ?? cur.addedAt);
        if (IsoDate.parse(e['updatedAt'] as String?).isAfter(curStamp)) {
          final tags = (e['tags'] as List?)?.cast<String>();
          final title = (e['title'] as String?) ?? '';
          list[i] = cur.copyWith(
            title: title.isEmpty ? cur.title : title,
            author: (e['author'] as String?) ?? '',
            tags: tags,
            clearTags: tags == null || tags.isEmpty,
            tagsUpdatedAt: e['updatedAt'] as String?,
            series: e['series'] as String?,
            seriesIndex: (e['seriesIndex'] as num?)?.toDouble(),
            clearSeries: e['series'] == null,
            collections: (e['collections'] as List?)?.cast<String>(),
            clearCollections: e['collections'] == null || (e['collections'] as List).isEmpty,
          );
        }
      } else {
        list.add(Book.fromEntry(e));
      }
    }
    books = list;
    _changed(sync: false);
  }

  /// Buluttan inen dosyayı kurar ve kitabı kullanıma açar.
  Future<void> installDownloaded(String id, File tmp) async {
    final b = book(id);
    if (b == null) return;
    List<int>? words;
    if (b.isEpub) {
      final root = epubRoot(b);
      if (await root.exists()) await root.delete(recursive: true);
      try {
        await extractFileToDisk(tmp.path, root.path);
        final pkg = await EpubPackage.load(root);
        if (b.chapterWords == null) words = await _wordCounts(pkg);
        await tmp.delete();
      } catch (_) {
        if (await root.exists()) await root.delete(recursive: true);
        rethrow;
      }
    } else {
      final dest = pdfFile(b);
      if (await dest.exists()) await dest.delete();
      await tmp.copy(dest.path);
      await tmp.delete();
    }
    final cur = book(id);
    if (cur == null) return;
    update(cur.copyWith(chapterWords: words, clearRemoteOnly: true).recomputed());
  }

  // ---- İçe aktarma ----

  Future<List<int>> _wordCounts(EpubPackage pkg) async {
    final out = <int>[];
    for (final s in pkg.spine) {
      out.add(HtmlText.wordCount(await HtmlText.extract(s.file)));
    }
    return out;
  }

  Future<void> _backfillMetrics() async {
    for (final b in [...books.where((b) => !b.isRemoteOnly)]) {
      try {
        if (b.isEpub && b.chapterWords == null) {
          final words = await _wordCounts(await EpubPackage.load(epubRoot(b)));
          final cur = book(b.id);
          if (cur != null) update(cur.copyWith(chapterWords: words).recomputed());
        } else if (b.isPdf && b.pagesTotal == null && await pdfFile(b).exists()) {
          final doc = await PdfDocument.openFile(pdfFile(b).path);
          final n = doc.pages.length;
          await doc.dispose();
          final cur = book(b.id);
          if (cur != null) update(cur.copyWith(pagesTotal: n).recomputed());
        }
      } catch (_) {}
    }
  }

  Uint8List _scaledJpeg(img.Image image, int maxDim) {
    final longest = math.max(image.width, image.height);
    var out = image;
    if (longest > maxDim) {
      final f = maxDim / longest;
      out = img.copyResize(image, width: math.max(1, (image.width * f).round()), height: math.max(1, (image.height * f).round()));
    }
    return Uint8List.fromList(img.encodeJpg(out, quality: 80));
  }

  Future<String?> _writeCover(String id, Uint8List jpeg) async {
    final name = '$id-cover.jpg';
    await File(p.join(base.path, name)).writeAsBytes(jpeg);
    return name;
  }

  static bool _isPdf(File f) {
    try {
      final raf = f.openSync();
      final head = raf.readSync(5);
      raf.closeSync();
      return utf8.decode(head, allowMalformed: true).startsWith('%PDF-');
    } catch (_) {
      return false;
    }
  }

  static bool _isEpubZip(File f) {
    try {
      final input = InputFileStream(f.path);
      final a = ZipDecoder().decodeStream(input);
      final ok = a.files.any((x) => x.name == 'META-INF/container.xml');
      input.closeSync();
      return ok;
    } catch (_) {
      return false;
    }
  }

  /// EPUB ya da PDF dosyasını kitaplığa ekler. Aynı kitap zaten varsa [LibraryException] fırlatır.
  Future<Book> importFile(File source) async {
    final ext = p.extension(source.path).toLowerCase();
    final kind = ext == '.epub'
        ? 'epub'
        : ext == '.pdf'
            ? 'pdf'
            : _isEpubZip(source)
                ? 'epub'
                : _isPdf(source)
                    ? 'pdf'
                    : throw LibraryException('Yalnızca EPUB ve PDF desteklenir.');
    final fallback = p.basenameWithoutExtension(source.path);
    final book = kind == 'epub' ? await _importEpub(source, fallback) : await _importPdf(source, fallback);
    _addImported(book);
    return book;
  }

  void _addImported(Book book) {
    var b = book;
    final old = books.where((x) => x.id.toUpperCase() == b.id.toUpperCase() && x.isRemoteOnly).firstOrNull;
    if (old != null) {
      b = b
          .copyWith(
            tags: old.tags,
            tagsUpdatedAt: old.tagsUpdatedAt,
            position: old.position,
            scrollFraction: old.scrollFraction,
            progressUpdatedAt: old.progressUpdatedAt,
            lastOpened: old.lastOpened,
          )
          .recomputed();
      b = Book(
        id: b.id,
        title: b.title,
        author: b.author,
        kind: b.kind,
        coverFile: b.coverFile,
        addedAt: old.addedAt,
        lastOpened: b.lastOpened,
        position: b.position,
        scrollFraction: b.scrollFraction,
        progress: b.progress,
        chapterWords: b.chapterWords,
        pagesTotal: b.pagesTotal,
        pageNow: b.pageNow,
        progressUpdatedAt: b.progressUpdatedAt,
        tags: b.tags,
        tagsUpdatedAt: b.tagsUpdatedAt,
        series: b.series ?? old.series,
        seriesIndex: b.seriesIndex ?? old.seriesIndex,
        collections: old.collections,
      );
    }
    deleted = {...deleted}..remove(b.id.toUpperCase());
    books = [...books.where((x) => x.id.toUpperCase() != b.id.toUpperCase()), b];
    _changed();
  }

  Future<Book> _importEpub(File source, String fallbackTitle) async {
    final tmp = Directory(p.join(base.path, 'tmp-${DateTime.now().microsecondsSinceEpoch}'));
    await tmp.create(recursive: true);
    try {
      await extractFileToDisk(source.path, tmp.path);
      final pkg = await EpubPackage.load(tmp);
      final id = await BookIdentity.epubID(pkg.opf);
      if (id == null) throw LibraryException('Kitap kimliği oluşturulamadı.');
      if (books.any((b) => b.id.toUpperCase() == id && !b.isRemoteOnly)) throw LibraryException('Bu kitap zaten kitaplıkta.');
      final words = await _wordCounts(pkg);
      String? cover;
      if (pkg.cover != null) {
        final image = img.decodeImage(await pkg.cover!.readAsBytes());
        if (image != null) cover = await _writeCover(id, _scaledJpeg(image, 700));
      }
      final dest = Directory(p.join(base.path, '$id-x'));
      if (await dest.exists()) await dest.delete(recursive: true);
      await tmp.rename(dest.path);
      return Book(
        id: id,
        title: pkg.title.isNotEmpty ? pkg.title : (fallbackTitle.isEmpty ? 'Kitap' : fallbackTitle),
        author: pkg.author,
        kind: 'epub',
        coverFile: cover,
        addedAt: IsoDate.now(),
        chapterWords: words,
        series: pkg.series,
        seriesIndex: pkg.seriesIndex,
      ).recomputed();
    } finally {
      if (await tmp.exists()) await tmp.delete(recursive: true);
    }
  }

  Future<Book> _importPdf(File source, String fallbackTitle) async {
    final id = await BookIdentity.pdfID(source);
    if (id == null) throw LibraryException('PDF açılamadı.');
    if (books.any((b) => b.id.toUpperCase() == id && !b.isRemoteOnly)) throw LibraryException('Bu kitap zaten kitaplıkta.');
    PdfDocument doc;
    try {
      doc = await PdfDocument.openFile(source.path);
    } catch (_) {
      throw LibraryException('PDF açılamadı (şifreli olabilir).');
    }
    String? cover;
    final count = doc.pages.length;
    try {
      if (count <= 0) throw LibraryException('PDF açılamadı (şifreli olabilir).');
      final page = doc.pages.first;
      final w = 480, h = math.max(1, (480 * page.height / page.width).round());
      final raw = await page.render(fullWidth: w.toDouble(), fullHeight: h.toDouble());
      if (raw != null) {
        final image = img.Image.fromBytes(width: raw.width, height: raw.height, bytes: raw.pixels.buffer, order: img.ChannelOrder.bgra, numChannels: 4);
        cover = await _writeCover(id, _scaledJpeg(image, 700));
        raw.dispose();
      }
    } finally {
      await doc.dispose();
    }
    await source.copy(p.join(base.path, '$id.pdf'));
    return Book(
      id: id,
      title: fallbackTitle.isEmpty ? 'Kitap' : fallbackTitle,
      kind: 'pdf',
      coverFile: cover,
      addedAt: IsoDate.now(),
      pagesTotal: count,
    ).recomputed();
  }

  List<String> get allCollections {
    final s = books.expand((b) => b.collections ?? const <String>[]).toSet().toList();
    s.sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    return s;
  }

  List<String> get allSeries {
    final s = books.map((b) => b.series).whereType<String>().toSet().toList();
    s.sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    return s;
  }

  /// Serideki kitaplar sıraya göre (sırası olmayanlar sonda, başlığa göre).
  List<Book> booksInSeries(String series) {
    final l = books.where((b) => b.series?.toLowerCase() == series.toLowerCase()).toList();
    l.sort((a, b) {
      final ai = a.seriesIndex, bi = b.seriesIndex;
      if (ai != null && bi != null && ai != bi) return ai.compareTo(bi);
      if ((ai == null) != (bi == null)) return ai == null ? 1 : -1;
      return a.title.toLowerCase().compareTo(b.title.toLowerCase());
    });
    return l;
  }

  /// Seride, okumaya devam edilecek ilk bitmemiş kitap (tamamı bittiyse null).
  Book? nextInSeries(String series) => booksInSeries(series).where((b) => !b.isFinished).firstOrNull;

  void setSeries(String id, String? series, double? index) {
    final b = book(id);
    if (b == null) return;
    final s = series?.trim() ?? '';
    update(b.copyWith(series: s.isEmpty ? null : s, seriesIndex: index, clearSeries: s.isEmpty, tagsUpdatedAt: IsoDate.now()));
  }

  void setCollections(String id, List<String> collections) {
    final b = book(id);
    if (b == null) return;
    update(b.copyWith(collections: collections, clearCollections: collections.isEmpty, tagsUpdatedAt: IsoDate.now()));
  }

  /// Open Library'den başlık/yazara göre kapak bulur ve kaydeder.
  Future<void> fetchCover(String id) async {
    final b = book(id);
    if (b == null) return;
    const err = "Open Library'de bu kitap için kapak bulunamadı.";
    final uri = Uri.https('openlibrary.org', '/search.json', {
      'title': b.title,
      'limit': '5',
      'fields': 'cover_i,title',
      if (b.author.trim().isNotEmpty) 'author': b.author,
    });
    final r = await http.get(uri);
    if (r.statusCode != 200) throw LibraryException(err);
    final docs = (jsonDecode(r.body)['docs'] as List?) ?? [];
    final ci = docs.map((d) => (d['cover_i'] as num?)?.toInt() ?? 0).firstWhere((c) => c > 0, orElse: () => 0);
    if (ci == 0) throw LibraryException(err);
    final ir = await http.get(Uri.parse('https://covers.openlibrary.org/b/id/$ci-L.jpg?default=false'));
    if (ir.statusCode != 200) throw LibraryException(err);
    final image = img.decodeImage(ir.bodyBytes);
    if (image == null) throw LibraryException(err);
    final name = await _writeCover(b.id, _scaledJpeg(image, 700));
    final cur = book(id);
    if (cur != null && name != null) update(cur.copyWith(coverFile: name));
  }
}
