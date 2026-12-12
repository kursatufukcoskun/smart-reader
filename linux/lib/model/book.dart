import 'dart:math' as math;

import '../core/iso_date.dart';

class Book {
  static const wordsPerPage = 250.0;

  final String id;
  final String title;
  final String author;
  final String kind; // epub | pdf
  final String? coverFile;
  final String addedAt;
  final String? lastOpened;
  final int position; // EPUB: bölüm indeksi, PDF: sayfa indeksi
  final double scrollFraction;
  final double progress;
  final List<int>? chapterWords;
  final int? pagesTotal;
  final int? pageNow;
  final String? progressUpdatedAt;
  final List<String>? tags;
  final String? tagsUpdatedAt;
  final bool? remoteOnly;

  /// Seri adı ve serideki sırası (örn. "Dune" #2); koleksiyonlar etiketlerden ayrı, elle düzenlenen raflardır.
  final String? series;
  final double? seriesIndex;
  final List<String>? collections;

  /// Kaldığın konumdaki kısa metin (≤120 karakter): cihazlar arası konum çakışmasında gösterilir.
  final String? snippet;

  const Book({
    required this.id,
    required this.title,
    this.author = '',
    required this.kind,
    this.coverFile,
    required this.addedAt,
    this.lastOpened,
    this.position = 0,
    this.scrollFraction = 0,
    this.progress = 0,
    this.chapterWords,
    this.pagesTotal,
    this.pageNow,
    this.progressUpdatedAt,
    this.tags,
    this.tagsUpdatedAt,
    this.remoteOnly,
    this.series,
    this.seriesIndex,
    this.collections,
    this.snippet,
  });

  bool get isEpub => kind == 'epub';
  bool get isPdf => kind == 'pdf';
  bool get isRemoteOnly => remoteOnly == true;
  String get ext => kind;

  int get totalWords => chapterWords?.fold<int>(0, (a, b) => a + b) ?? 0;

  int wordsBefore(int chapter) {
    final w = chapterWords;
    if (w == null) return 0;
    return w.take(chapter.clamp(0, w.length)).fold<int>(0, (a, b) => a + b);
  }

  /// EPUB'da okunan kelime konumu.
  double get wordPosition {
    final w = chapterWords;
    if (w == null || w.isEmpty) return 0;
    final c = position.clamp(0, w.length - 1);
    return wordsBefore(c) + scrollFraction * w[c];
  }

  /// Konumdan ilerleme ve sayfa bilgisini yeniden hesaplar.
  Book recomputed() {
    if (isEpub) {
      final total = totalWords;
      if (total <= 0) return this;
      final pos = wordPosition;
      final prog = (pos / total).clamp(0.0, 1.0);
      final pages = math.max(1, (total / wordsPerPage).round());
      final now = math.min(pages, math.max(1, (pos / wordsPerPage).floor() + 1));
      return copyWith(progress: prog, pagesTotal: pages, pageNow: now);
    }
    final pages = pagesTotal;
    if (pages == null || pages <= 0) return this;
    final now = math.min(pages, math.max(1, position + 1));
    return copyWith(pageNow: now, progress: now / pages);
  }

  DateTime? get lastReadAt {
    final a = IsoDate.tryParse(lastOpened), b = IsoDate.tryParse(progressUpdatedAt);
    if (a == null) return b;
    if (b == null) return a;
    return a.isAfter(b) ? a : b;
  }

  bool get isUnread => progressUpdatedAt == null && position == 0 && scrollFraction < 0.001;
  bool get isFinished => progress >= 0.995;

  String? get pageText => (pageNow == null || pagesTotal == null) ? null : 'Sayfa $pageNow / $pagesTotal';

  /// "Okunmadı", "Bitti" veya "Sayfa 12 / 340 · %4".
  String? get statusText {
    if (isUnread) return 'Okunmadı';
    if (isFinished) return 'Bitti';
    final p = pageText;
    return p == null ? null : '$p · %${(progress * 100).round()}';
  }

  Map<String, dynamic> toSyncEntry() => {
        'id': id.toUpperCase(),
        'title': title,
        'author': author,
        'kind': kind,
        'addedAt': addedAt,
        'updatedAt': tagsUpdatedAt ?? addedAt,
        if (tags != null) 'tags': tags,
        if (chapterWords != null) 'chapterWords': chapterWords,
        if (pagesTotal != null) 'pagesTotal': pagesTotal,
        if (series != null) 'series': series,
        if (seriesIndex != null) 'seriesIndex': seriesIndex,
        if (collections != null) 'collections': collections,
      };

  Book copyWith({
    String? id,
    String? title,
    String? author,
    String? coverFile,
    String? lastOpened,
    int? position,
    double? scrollFraction,
    double? progress,
    List<int>? chapterWords,
    int? pagesTotal,
    int? pageNow,
    String? progressUpdatedAt,
    List<String>? tags,
    String? tagsUpdatedAt,
    bool? remoteOnly,
    bool clearTags = false,
    bool clearRemoteOnly = false,
    String? series,
    double? seriesIndex,
    List<String>? collections,
    bool clearSeries = false,
    bool clearCollections = false,
    String? snippet,
  }) =>
      Book(
        id: id ?? this.id,
        title: title ?? this.title,
        author: author ?? this.author,
        kind: kind,
        coverFile: coverFile ?? this.coverFile,
        addedAt: addedAt,
        lastOpened: lastOpened ?? this.lastOpened,
        position: position ?? this.position,
        scrollFraction: scrollFraction ?? this.scrollFraction,
        progress: progress ?? this.progress,
        chapterWords: chapterWords ?? this.chapterWords,
        pagesTotal: pagesTotal ?? this.pagesTotal,
        pageNow: pageNow ?? this.pageNow,
        progressUpdatedAt: progressUpdatedAt ?? this.progressUpdatedAt,
        tags: clearTags ? null : (tags ?? this.tags),
        tagsUpdatedAt: tagsUpdatedAt ?? this.tagsUpdatedAt,
        remoteOnly: clearRemoteOnly ? null : (remoteOnly ?? this.remoteOnly),
        series: clearSeries ? null : (series ?? this.series),
        seriesIndex: clearSeries ? null : (seriesIndex ?? this.seriesIndex),
        collections: clearCollections ? null : (collections ?? this.collections),
        snippet: snippet ?? this.snippet,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'author': author,
        'kind': kind,
        if (coverFile != null) 'coverFile': coverFile,
        'addedAt': addedAt,
        if (lastOpened != null) 'lastOpened': lastOpened,
        'position': position,
        'scrollFraction': scrollFraction,
        'progress': progress,
        if (chapterWords != null) 'chapterWords': chapterWords,
        if (pagesTotal != null) 'pagesTotal': pagesTotal,
        if (pageNow != null) 'pageNow': pageNow,
        if (progressUpdatedAt != null) 'progressUpdatedAt': progressUpdatedAt,
        if (tags != null) 'tags': tags,
        if (tagsUpdatedAt != null) 'tagsUpdatedAt': tagsUpdatedAt,
        if (remoteOnly != null) 'remoteOnly': remoteOnly,
        if (series != null) 'series': series,
        if (seriesIndex != null) 'seriesIndex': seriesIndex,
        if (collections != null) 'collections': collections,
        if (snippet != null) 'snippet': snippet,
      };

  factory Book.fromJson(Map<String, dynamic> j) => Book(
        id: j['id'] as String,
        title: j['title'] as String,
        author: (j['author'] as String?) ?? '',
        kind: j['kind'] as String,
        coverFile: j['coverFile'] as String?,
        addedAt: j['addedAt'] as String,
        lastOpened: j['lastOpened'] as String?,
        position: (j['position'] as num?)?.toInt() ?? 0,
        scrollFraction: (j['scrollFraction'] as num?)?.toDouble() ?? 0,
        progress: (j['progress'] as num?)?.toDouble() ?? 0,
        chapterWords: (j['chapterWords'] as List?)?.map((e) => (e as num).toInt()).toList(),
        pagesTotal: (j['pagesTotal'] as num?)?.toInt(),
        pageNow: (j['pageNow'] as num?)?.toInt(),
        progressUpdatedAt: j['progressUpdatedAt'] as String?,
        tags: (j['tags'] as List?)?.cast<String>(),
        tagsUpdatedAt: j['tagsUpdatedAt'] as String?,
        remoteOnly: j['remoteOnly'] as bool?,
        series: j['series'] as String?,
        seriesIndex: (j['seriesIndex'] as num?)?.toDouble(),
        collections: (j['collections'] as List?)?.cast<String>(),
        snippet: j['snippet'] as String?,
      );

  /// Başka cihazdaki kitaplık kaydından "bulutta" (indirilmemiş) kitap.
  factory Book.fromEntry(Map<String, dynamic> e) {
    final updated = e['updatedAt'] as String;
    final added = e['addedAt'] as String;
    final tags = (e['tags'] as List?)?.cast<String>();
    return Book(
      id: (e['id'] as String).toUpperCase(),
      title: e['title'] as String,
      author: (e['author'] as String?) ?? '',
      kind: e['kind'] == 'pdf' ? 'pdf' : 'epub',
      addedAt: added,
      chapterWords: (e['chapterWords'] as List?)?.map((x) => (x as num).toInt()).toList(),
      pagesTotal: (e['pagesTotal'] as num?)?.toInt(),
      tags: (tags == null || tags.isEmpty) ? null : tags,
      tagsUpdatedAt: IsoDate.parse(updated).isAfter(IsoDate.parse(added)) ? updated : null,
      remoteOnly: true,
      series: e['series'] as String?,
      seriesIndex: (e['seriesIndex'] as num?)?.toDouble(),
      collections: (e['collections'] as List?)?.cast<String>(),
    ).recomputed();
  }
}
