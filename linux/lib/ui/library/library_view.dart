import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../app/app_state.dart';
import '../../core/iso_date.dart';
import '../../model/book.dart';
import '../../model/library_store.dart';
import '../../model/reading_tracker.dart';
import '../../model/settings.dart';
import '../open_book.dart';
import '../shared/book_dialogs.dart';
import 'daily_highlight.dart';

enum _Filter { all, reading, unread, finished }

class LibraryView extends StatefulWidget {
  const LibraryView({super.key});

  @override
  State<LibraryView> createState() => _LibraryViewState();
}

class _LibraryViewState extends State<LibraryView> {
  String _query = '';
  _Filter _filter = _Filter.all;
  String? _tag;
  String? _collection;
  int? _timeBudgetMin; // 10, 20, 45 dk — "Ne kadar vaktin var?"
  bool _bySeries = false;
  bool _importing = false;

  Future<void> _addFiles() async {
    final lib = context.read<LibraryStore>();
    final res = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: ['epub', 'pdf']);
    if (res.isEmpty) return;
    setState(() => _importing = true);
    final errors = <String>[];
    for (final f in res) {
      final path = f.path;
      if (path == null) continue;
      try {
        await lib.importFile(File(path));
      } catch (e) {
        errors.add('${f.name}: $e');
      }
    }
    if (!mounted) return;
    setState(() => _importing = false);
    if (errors.isNotEmpty) showInfoDialog(context, 'İçe aktarma hatası', errors.join('\n'));
  }

  Future<void> _addUrl() async {
    final url = await promptText(context, title: 'Web adresinden ekle', label: 'https://…', action: 'Ekle');
    if (url == null || url.trim().isEmpty || !mounted) return;
    final app = context.read<AppState>();
    setState(() => _importing = true);
    try {
      await app.importArticle(url.trim());
    } catch (e) {
      if (mounted) showInfoDialog(context, 'İçe aktarma hatası', '$e');
    } finally {
      if (mounted) setState(() => _importing = false);
    }
  }

  double? _nextChapterMinutes(Book b, ReadingTracker tracker) {
    final cw = b.chapterWords;
    if (cw == null || cw.isEmpty || b.isFinished) return null;
    final idx = b.position.clamp(0, cw.length - 1);
    final remWords = cw[idx] * (1.0 - b.scrollFraction.clamp(0.0, 0.95));
    return tracker.secondsToRead(remWords) / 60.0;
  }

  bool _matches(Book b, ReadingTracker tracker) {
    final q = _query.trim().toLowerCase();
    if (q.isNotEmpty &&
        !(b.title.toLowerCase().contains(q) ||
            b.author.toLowerCase().contains(q) ||
            (b.series ?? '').toLowerCase().contains(q) ||
            (b.tags ?? const []).any((t) => t.toLowerCase().contains(q)))) {
      return false;
    }
    switch (_filter) {
      case _Filter.all:
        break;
      case _Filter.reading:
        if (b.isUnread || b.isFinished) return false;
      case _Filter.unread:
        if (!b.isUnread) return false;
      case _Filter.finished:
        if (!b.isFinished) return false;
    }
    if (_tag != null && !(b.tags ?? const []).contains(_tag)) return false;
    if (_collection != null && !(b.collections ?? const []).contains(_collection)) return false;
    if (_timeBudgetMin != null) {
      final mins = _nextChapterMinutes(b, tracker);
      if (mins == null || mins > _timeBudgetMin! * 1.25) return false;
    }
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final lib = context.watch<LibraryStore>();
    final settings = context.watch<ReaderSettings>();
    final tracker = context.watch<ReadingTracker>();
    final books = lib.sorted.where((b) => _matches(b, tracker)).toList();
    if (_timeBudgetMin != null) {
      books.sort((a, b) {
        final am = (_nextChapterMinutes(a, tracker) ?? 999) - _timeBudgetMin!;
        final bm = (_nextChapterMinutes(b, tracker) ?? 999) - _timeBudgetMin!;
        return am.abs().compareTo(bm.abs());
      });
    }
    final tags = lib.allTags;
    if (_tag != null && !tags.contains(_tag)) _tag = null;
    final collections = lib.allCollections;
    if (_collection != null && !collections.contains(_collection)) _collection = null;
    final goalMin = settings.state.dailyGoalMinutes;
    final todayMin = tracker.todaySeconds / 60;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Kitaplık', style: TextStyle(fontWeight: FontWeight.bold)),
        actions: [
          SizedBox(
            width: 300,
            height: 40,
            child: TextField(
              style: const TextStyle(fontSize: 14),
              decoration: InputDecoration(
                hintText: 'Kitap, yazar veya etiket ara',
                prefixIcon: const Icon(Icons.search, size: 20),
                filled: true,
                fillColor: Theme.of(context).colorScheme.surfaceContainerHighest.withValues(alpha: 0.6),
                isDense: true,
                contentPadding: EdgeInsets.zero,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(20), borderSide: BorderSide.none),
              ),
              onChanged: (v) => setState(() => _query = v),
            ),
          ),
          const SizedBox(width: 8),
          IconButton(
            tooltip: _bySeries ? 'Raf görünümü' : 'Serilere göre grupla',
            icon: Icon(_bySeries ? Icons.grid_view : Icons.auto_stories_outlined),
            onPressed: () => setState(() => _bySeries = !_bySeries),
          ),
          PopupMenuButton<LibrarySort>(
            tooltip: 'Sırala',
            icon: const Icon(Icons.sort),
            initialValue: lib.sort,
            onSelected: lib.setSort,
            itemBuilder: (_) => [for (final s in LibrarySort.values) CheckedPopupMenuItem(value: s, checked: s == lib.sort, child: Text(s.title))],
          ),
          const SizedBox(width: 8),
        ],
      ),
      floatingActionButton: PopupMenuButton<String>(
        tooltip: 'Kitap ekle',
        onSelected: (v) => v == 'file' ? _addFiles() : _addUrl(),
        itemBuilder: (_) => const [
          PopupMenuItem(value: 'file', child: Text('Dosyadan ekle (EPUB, PDF)')),
          PopupMenuItem(value: 'url', child: Text('Web adresinden ekle…')),
        ],
        child: FloatingActionButton.extended(onPressed: null, icon: const Icon(Icons.add), label: const Text('Kitap ekle')),
      ),
      body: Column(children: [
        if (_importing) const LinearProgressIndicator(),
        Expanded(
          child: CustomScrollView(slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  if (goalMin > 0) _GoalBanner(todayMin: todayMin, goalMin: goalMin, streak: tracker.streak()),
                  const SizedBox(height: 12),
                  DailyHighlightCard(onOpen: (h) => openBook(context, h.bookID, highlightId: h.id)),
                  const SizedBox(height: 12),
                  Wrap(spacing: 8, runSpacing: 4, children: [
                    for (final f in _Filter.values)
                      ChoiceChip(
                        label: Text(switch (f) { _Filter.all => 'Tümü', _Filter.reading => 'Okunuyor', _Filter.unread => 'Okunmadı', _Filter.finished => 'Bitti' }),
                        selected: _filter == f && _tag == null,
                        onSelected: (_) => setState(() {
                          _filter = f;
                          _tag = null;
                        }),
                      ),
                    for (final t in tags)
                      ChoiceChip(
                        avatar: const Icon(Icons.label_outline, size: 16),
                        label: Text(t),
                        selected: _tag == t,
                        onSelected: (_) => setState(() => _tag = _tag == t ? null : t),
                      ),
                  ]),
                  const SizedBox(height: 8),
                  Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                    Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(Icons.schedule, size: 16, color: Theme.of(context).colorScheme.onSurfaceVariant),
                      const SizedBox(width: 4),
                      Text('Vaktim var:', style: Theme.of(context).textTheme.labelMedium),
                    ]),
                    for (final m in const [10, 20, 45])
                      FilterChip(
                        label: Text('~$m dk'),
                        selected: _timeBudgetMin == m,
                        onSelected: (_) => setState(() => _timeBudgetMin = _timeBudgetMin == m ? null : m),
                      ),
                  ]),
                  if (collections.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Wrap(spacing: 8, runSpacing: 4, children: [
                      for (final c in collections)
                        FilterChip(
                          avatar: const Icon(Icons.folder_outlined, size: 16),
                          label: Text(c),
                          selected: _collection == c,
                          onSelected: (_) => setState(() => _collection = _collection == c ? null : c),
                        ),
                    ]),
                  ],
                  const SizedBox(height: 12),
                ]),
              ),
            ),
            if (lib.books.isEmpty)
              const SliverFillRemaining(hasScrollBody: false, child: Center(child: Text('Kitaplık boş. EPUB ya da PDF dosyalarını buraya sürükle ya da “Kitap ekle”ye bas.')))
            else if (books.isEmpty)
              const SliverFillRemaining(hasScrollBody: false, child: Center(child: Text('Eşleşen kitap yok')))
            else if (_bySeries)
              SliverPadding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 96), sliver: SliverList(delegate: SliverChildListDelegate(_seriesGroups(lib, books))))
            else
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 96),
                sliver: SliverGrid(
                  gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: 200,
                    mainAxisExtent: 340,
                    crossAxisSpacing: 16,
                    mainAxisSpacing: 16,
                  ),
                  delegate: SliverChildBuilderDelegate((_, i) => _BookCard(book: books[i]), childCount: books.length),
                ),
              ),
          ]),
        ),
      ]),
    );
  }
}

List<Widget> _seriesGroups(LibraryStore lib, List<Book> visible) {
  final ids = visible.map((b) => b.id).toSet();
  final names = <String>{for (final b in visible) if (b.series != null) b.series!};
  final sortedNames = names.toList()..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
  final out = <Widget>[];
  for (final n in sortedNames) {
    final all = lib.booksInSeries(n);
    final inView = all.where((b) => ids.contains(b.id)).toList();
    out.add(_SeriesSection(name: n, books: inView, total: all.length, next: lib.nextInSeries(n)));
  }
  final loose = visible.where((b) => b.series == null).toList();
  if (loose.isNotEmpty) out.add(_SeriesSection(name: 'Serisiz kitaplar', books: loose, total: loose.length, next: null));
  return out;
}

class _SeriesSection extends StatelessWidget {
  final String name;
  final List<Book> books;
  final int total;
  final Book? next;
  const _SeriesSection({required this.name, required this.books, required this.total, required this.next});

  @override
  Widget build(BuildContext context) {
    final done = books.where((b) => b.isFinished).length;
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text(name, style: Theme.of(context).textTheme.titleMedium)),
          Text('$done / $total bitti', style: Theme.of(context).textTheme.bodySmall),
          if (next != null && done > 0) TextButton.icon(onPressed: () => openBook(context, next!.id), icon: const Icon(Icons.play_arrow, size: 18), label: Text('Sıradaki: ${next!.title}', overflow: TextOverflow.ellipsis)),
        ]),
        const SizedBox(height: 8),
        Wrap(spacing: 16, runSpacing: 16, children: [
          for (final b in books)
            SizedBox(
              width: 170,
              height: 330,
              child: Stack(children: [
                Positioned.fill(child: _BookCard(book: b)),
                if (b.seriesIndex != null)
                  Positioned(
                    top: 6,
                    right: 6,
                    child: CircleAvatar(radius: 12, backgroundColor: Colors.black54, child: Text(b.seriesIndex == b.seriesIndex!.roundToDouble() ? '${b.seriesIndex!.round()}' : '${b.seriesIndex}', style: const TextStyle(fontSize: 11, color: Colors.white))),
                  ),
              ]),
            ),
        ]),
      ]),
    );
  }
}

class _GoalBanner extends StatelessWidget {
  final double todayMin;
  final int goalMin;
  final int streak;
  const _GoalBanner({required this.todayMin, required this.goalMin, required this.streak});

  @override
  Widget build(BuildContext context) {
    final frac = (todayMin / goalMin).clamp(0.0, 1.0);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(children: [
          SizedBox(
            width: 44,
            height: 44,
            child: Stack(alignment: Alignment.center, children: [
              CircularProgressIndicator(value: frac, strokeWidth: 5, backgroundColor: Colors.grey.withValues(alpha: 0.25)),
              Text(frac >= 1 ? '✓' : '${(frac * 100).round()}', style: const TextStyle(fontSize: 12)),
            ]),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(frac >= 1 ? 'Bugünkü hedefi tamamladın 🎉' : 'Bugün ${durationText(todayMin * 60)} / $goalMin dk', style: Theme.of(context).textTheme.titleSmall),
              if (streak > 0) Text('🔥 $streak günlük seri', style: Theme.of(context).textTheme.bodySmall),
            ]),
          ),
        ]),
      ),
    );
  }
}

class _BookCard extends StatelessWidget {
  final Book book;
  const _BookCard({required this.book});

  @override
  Widget build(BuildContext context) {
    final lib = context.read<LibraryStore>();
    final cover = lib.coverOf(book);
    final scheme = Theme.of(context).colorScheme;
    return GestureDetector(
      onSecondaryTapUp: (d) => showBookMenu(context, book, d.globalPosition),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () => openBook(context, book.id),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: Stack(children: [
              Positioned.fill(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: cover != null && cover.existsSync()
                      ? Image.file(cover, fit: BoxFit.cover, cacheWidth: 400)
                      : Container(
                          color: scheme.surfaceContainerHighest,
                          alignment: Alignment.center,
                          padding: const EdgeInsets.all(10),
                          child: Text(book.title, textAlign: TextAlign.center, maxLines: 6, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.titleSmall),
                        ),
                ),
              ),
              if (book.isRemoteOnly) const Positioned(top: 6, right: 6, child: CircleAvatar(radius: 12, child: Icon(Icons.cloud_download_outlined, size: 14))),
              Positioned(
                top: 2,
                left: 2,
                child: IconButton(
                  style: IconButton.styleFrom(backgroundColor: Colors.black38, foregroundColor: Colors.white, visualDensity: VisualDensity.compact),
                  icon: const Icon(Icons.more_horiz, size: 18),
                  onPressed: () => showBookMenu(context, book, null),
                ),
              ),
              if (book.isPdf) const Positioned(bottom: 6, left: 6, child: Chip(label: Text('PDF', style: TextStyle(fontSize: 10)), visualDensity: VisualDensity.compact, padding: EdgeInsets.zero)),
            ]),
          ),
          const SizedBox(height: 6),
          LinearProgressIndicator(value: book.progress.clamp(0.0, 1.0), minHeight: 3, borderRadius: BorderRadius.circular(2)),
          const SizedBox(height: 6),
          // Sabit yükseklikli alt bölüm: tüm kartlarda kapak aynı boyda kalır
          SizedBox(
            height: 64,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              SizedBox(
                height: 34,
                child: Text(book.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13, height: 1.25)),
              ),
              Text(book.author, maxLines: 1, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.bodySmall),
              Text(book.statusText ?? '', maxLines: 1, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.labelSmall),
            ]),
          ),
        ]),
      ),
    );
  }
}

/// Eski kayıtlarda `lastReadAt` yoksa sıralama için kullanılabilen yardımcı (sıralama LibraryStore'da).
DateTime bookSortStamp(Book b) => b.lastReadAt ?? IsoDate.parse(b.addedAt);
