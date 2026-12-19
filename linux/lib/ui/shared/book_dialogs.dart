import 'dart:convert';
import 'dart:math' as math;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:provider/provider.dart';

import '../../ai/assistant.dart';
import '../../ai/llm_client.dart';
import '../../ai/prompts.dart';
import '../../app/app_state.dart';
import '../../core/html_text.dart';
import '../../epub/epub_package.dart';
import '../../model/book.dart';
import '../../model/enums.dart';
import '../../model/journal.dart';
import '../../model/library_store.dart';
import '../../model/markdown_export.dart';
import '../../model/reading_tracker.dart';
import '../ai/ai_panel.dart';
import 'book_cards_panel.dart';
import 'markdown_text.dart';

Future<void> showInfoDialog(BuildContext context, String title, String message) => showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(title: Text(title), content: SelectableText(message), actions: [TextButton(onPressed: () => Navigator.pop(c), child: const Text('Tamam'))]),
    );

Future<String?> promptText(BuildContext context, {required String title, required String label, String initial = '', String action = 'Tamam'}) {
  final c = TextEditingController(text: initial);
  return showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: SizedBox(width: 420, child: TextField(controller: c, autofocus: true, decoration: InputDecoration(labelText: label), onSubmitted: (v) => Navigator.pop(ctx, v))),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Vazgeç')),
        FilledButton(onPressed: () => Navigator.pop(ctx, c.text), child: Text(action)),
      ],
    ),
  );
}

/// Kitaplıktaki kitap menüsü (sağ tık ya da ⋯).
Future<void> showBookMenu(BuildContext context, Book book, Offset? at) async {
  final size = MediaQuery.sizeOf(context);
  final pos = at ?? Offset(size.width / 2, size.height / 3);
  final v = await showMenu<String>(
    context: context,
    position: RelativeRect.fromLTRB(pos.dx, pos.dy, size.width - pos.dx, size.height - pos.dy),
    items: [
      if (!book.isRemoteOnly) const PopupMenuItem(value: 'preview', child: Text('Bu kitap ne hakkında?')),
      const PopupMenuItem(value: 'cards', child: Text('Kitap kartları')),
      const PopupMenuItem(value: 'wrap', child: Text('Kitap karnesi')),
      const PopupMenuItem(value: 'edit', child: Text('Bilgileri düzenle')),
      const PopupMenuItem(value: 'tags', child: Text('Etiketler')),
      const PopupMenuItem(value: 'series', child: Text('Seri ve koleksiyonlar')),
      const PopupMenuItem(value: 'cover', child: Text('Kapak ara')),
      const PopupMenuItem(value: 'delete', child: Text('Sil', style: TextStyle(color: Colors.red))),
    ],
  );
  if (v == null || !context.mounted) return;
  final lib = context.read<LibraryStore>();
  switch (v) {
    case 'preview':
      showDialog<void>(context: context, builder: (_) => BookPreviewDialog(book: book));
    case 'cards':
      showDialog<void>(context: context, builder: (_) => Dialog(child: SizedBox(width: 560, height: 640, child: BookCardsPanel(bookId: book.id, onClose: () => Navigator.pop(context)))));
    case 'wrap':
      showDialog<void>(context: context, builder: (_) => BookWrapUpDialog(book: book));
    case 'edit':
      final title = TextEditingController(text: book.title), author = TextEditingController(text: book.author);
      final ok = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('Bilgileri düzenle'),
          content: SizedBox(
            width: 420,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(controller: title, decoration: const InputDecoration(labelText: 'Başlık')),
              TextField(controller: author, decoration: const InputDecoration(labelText: 'Yazar')),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Vazgeç')),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Kaydet')),
          ],
        ),
      );
      if (ok == true) lib.updateInfo(book.id, title.text, author.text);
    case 'tags':
      showDialog<void>(context: context, builder: (_) => TagEditorDialog(bookId: book.id));
    case 'series':
      showDialog<void>(context: context, builder: (_) => SeriesDialog(bookId: book.id));
    case 'cover':
      final messenger = ScaffoldMessenger.of(context);
      messenger.showSnackBar(const SnackBar(content: Text('Kapak aranıyor…')));
      try {
        await lib.fetchCover(book.id);
        messenger.hideCurrentSnackBar();
      } catch (e) {
        messenger.hideCurrentSnackBar();
        messenger.showSnackBar(SnackBar(content: Text('$e')));
      }
    case 'delete':
      await showDeleteDialog(context, book);
  }
}

Future<void> showDeleteDialog(BuildContext context, Book book) async {
  final app = context.read<AppState>();
  final v = await showDialog<String>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text('“${book.title}” silinsin mi?'),
      content: const Text('Silme biçimini seç.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, 'keep'), child: const Text('Kitabı sil, vurgu ve kelimeler kalsın')),
        TextButton(onPressed: () => Navigator.pop(c, 'all'), child: const Text('Kitabı, vurguları ve kelimeleriyle sil', style: TextStyle(color: Colors.red))),
        TextButton(onPressed: () => Navigator.pop(c, 'everywhere'), child: const Text('Her yerden sil (Drive ve diğer cihazlar dahil)', style: TextStyle(color: Colors.red))),
        TextButton(onPressed: () => Navigator.pop(c), child: const Text('Vazgeç')),
      ],
    ),
  );
  if (v == null) return;
  if (v == 'all' || v == 'everywhere') {
    app.highlights.deleteBook(book.id);
    app.vocab.deleteBook(book.id);
    app.bookmarks.deleteBook(book.id);
    app.bookCards.deleteBook(book.id);
    app.journal.deleteBook(book.id);
  }
  if (v == 'everywhere') {
    await app.library.deleteEverywhere(book);
  } else {
    await app.library.delete(book);
  }
}

class TagEditorDialog extends StatefulWidget {
  final String bookId;
  const TagEditorDialog({super.key, required this.bookId});

  @override
  State<TagEditorDialog> createState() => _TagEditorDialogState();
}

class _TagEditorDialogState extends State<TagEditorDialog> {
  final _c = TextEditingController();

  @override
  Widget build(BuildContext context) {
    final lib = context.watch<LibraryStore>();
    final book = lib.book(widget.bookId);
    if (book == null) return const SizedBox();
    final tags = book.tags ?? const <String>[];
    void add() {
      final t = _c.text.trim();
      if (t.isEmpty || tags.any((x) => x.toLowerCase() == t.toLowerCase())) return;
      lib.setTags(book.id, [...tags, t]);
      _c.clear();
    }

    final others = lib.allTags.where((t) => !tags.contains(t)).toList();
    return AlertDialog(
      title: const Text('Etiketler'),
      content: SizedBox(
        width: 420,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: TextField(controller: _c, decoration: const InputDecoration(hintText: 'ör. okunacak, teknik, roman'), onSubmitted: (_) => add())),
            TextButton(onPressed: add, child: const Text('Ekle')),
          ]),
          const SizedBox(height: 12),
          if (tags.isEmpty && others.isEmpty) const Text('Henüz etiket yok'),
          Wrap(spacing: 8, children: [
            for (final t in tags) InputChip(label: Text(t), onDeleted: () => lib.setTags(book.id, tags.where((x) => x != t).toList())),
            for (final t in others) ActionChip(label: Text('+ $t'), onPressed: () => lib.setTags(book.id, [...tags, t])),
          ]),
        ]),
      ),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Bitti'))],
    );
  }
}

/// Seri adı + sırası ve koleksiyonlar (elle düzenlenen raflar).
class SeriesDialog extends StatefulWidget {
  final String bookId;
  const SeriesDialog({super.key, required this.bookId});

  @override
  State<SeriesDialog> createState() => _SeriesDialogState();
}

class _SeriesDialogState extends State<SeriesDialog> {
  late final Book _b = context.read<LibraryStore>().book(widget.bookId)!;
  late final _series = TextEditingController(text: _b.series ?? '');
  late final _index = TextEditingController(text: _b.seriesIndex == null ? '' : (_b.seriesIndex == _b.seriesIndex!.roundToDouble() ? '${_b.seriesIndex!.round()}' : '${_b.seriesIndex}'));
  late final _newCollection = TextEditingController();
  late List<String> _collections = [...(_b.collections ?? const <String>[])];

  void _addCollection() {
    final t = _newCollection.text.trim();
    if (t.isEmpty || _collections.any((x) => x.toLowerCase() == t.toLowerCase())) return;
    setState(() => _collections.add(t));
    _newCollection.clear();
  }

  @override
  Widget build(BuildContext context) {
    final lib = context.read<LibraryStore>();
    final known = lib.allSeries;
    final others = lib.allCollections.where((c) => !_collections.contains(c)).toList();
    return AlertDialog(
      title: const Text('Seri ve koleksiyonlar'),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(
                child: Autocomplete<String>(
                  initialValue: TextEditingValue(text: _series.text),
                  optionsBuilder: (v) => known.where((k) => k.toLowerCase().contains(v.text.toLowerCase())),
                  onSelected: (v) => _series.text = v,
                  fieldViewBuilder: (c, ctrl, focus, _) => TextField(
                    controller: ctrl,
                    focusNode: focus,
                    onChanged: (v) => _series.text = v,
                    decoration: const InputDecoration(labelText: 'Seri adı (ör. Dune)'),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              SizedBox(width: 90, child: TextField(controller: _index, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Sırası'))),
            ]),
            const SizedBox(height: 20),
            Text('Koleksiyonlar', style: Theme.of(context).textTheme.titleSmall),
            Row(children: [
              Expanded(child: TextField(controller: _newCollection, decoration: const InputDecoration(hintText: 'Yeni koleksiyon (ör. Yaz tatili)'), onSubmitted: (_) => _addCollection())),
              TextButton(onPressed: _addCollection, child: const Text('Ekle')),
            ]),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 4, children: [
              for (final c in _collections) InputChip(avatar: const Icon(Icons.folder_outlined, size: 16), label: Text(c), onDeleted: () => setState(() => _collections.remove(c))),
              for (final c in others) ActionChip(label: Text('+ $c'), onPressed: () => setState(() => _collections.add(c))),
            ]),
          ]),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Vazgeç')),
        FilledButton(
          onPressed: () {
            lib.setSeries(widget.bookId, _series.text, double.tryParse(_index.text.trim().replaceAll(',', '.')));
            lib.setCollections(widget.bookId, _collections);
            Navigator.pop(context);
          },
          child: const Text('Kaydet'),
        ),
      ],
    );
  }
}

/// "Bu kitap ne hakkında?" için kitabın örnek metnini (içindekiler + başlangıç + son kısım) hazırlar.
class BookPreview {
  static const _headChars = 30000, _tailChars = 6000;

  static Future<String?> sample(LibraryStore lib, Book book) async {
    String s;
    try {
      s = book.isEpub ? await _epubSample(lib, book) : await _pdfSample(lib, book);
    } catch (_) {
      s = '';
    }
    return s.trim().length >= 200 ? s : null;
  }

  static Future<String> _epubSample(LibraryStore lib, Book book) async {
    final pkg = await EpubPackage.load(lib.epubRoot(book));
    final sb = StringBuffer();
    final toc = pkg.toc.map((t) => t.title).where((t) => t.isNotEmpty).toList();
    if (toc.isNotEmpty) sb.write('İÇİNDEKİLER:\n${toc.take(80).map((t) => '- $t').join('\n')}\n\n');
    final head = StringBuffer();
    var used = -1;
    for (var i = 0; i < pkg.spine.length; i++) {
      final t = await HtmlText.extract(pkg.spine[i].file);
      if (t.isEmpty) continue;
      head.write('$t\n\n');
      used = i;
      if (head.length >= _headChars) break;
    }
    final h = head.toString();
    sb.write(h.length > _headChars ? h.substring(0, _headChars) : h);
    if (used < pkg.spine.length - 1) {
      final t = await HtmlText.extract(pkg.spine.last.file);
      if (t.isNotEmpty) sb.write('\n\n[… kitabın son bölümünden …]\n${t.length > _tailChars ? t.substring(t.length - _tailChars) : t}');
    }
    return sb.toString();
  }

  static Future<String> _pdfSample(LibraryStore lib, Book book) async {
    final doc = await PdfDocument.openFile(lib.pdfFile(book).path);
    try {
      final n = doc.pages.length;
      Future<String> pages(int from, int to) async {
        final b = StringBuffer();
        for (var i = from; i <= to && i <= n; i++) {
          final t = await doc.pages[i - 1].loadText();
          b.write('${t?.fullText ?? ''}\n');
        }
        return b.toString();
      }

      final head = StringBuffer();
      var p = 1;
      while (p <= n && head.length < _headChars) {
        head.write('${await pages(p, math.min(p + 4, n))}\n\n');
        p += 5;
      }
      final h = head.toString();
      final out = StringBuffer(h.length > _headChars ? h.substring(0, _headChars) : h);
      if (p <= n) {
        final tail = await pages(math.max(p, n - 4), n);
        if (tail.trim().isNotEmpty) out.write('\n\n[… kitabın son sayfalarından …]\n${tail.length > _tailChars ? tail.substring(tail.length - _tailChars) : tail}');
      }
      return out.toString();
    } finally {
      await doc.dispose();
    }
  }
}

class BookPreviewDialog extends StatefulWidget {
  final Book book;
  const BookPreviewDialog({super.key, required this.book});

  @override
  State<BookPreviewDialog> createState() => _BookPreviewDialogState();
}

class _BookPreviewDialogState extends State<BookPreviewDialog> {
  late final AIAssistant ai = context.read<AppState>().newAssistant();

  @override
  void initState() {
    super.initState();
    _run();
  }

  Future<void> _run() async {
    final app = context.read<AppState>();
    final sample = await BookPreview.sample(app.library, widget.book);
    if (!mounted) return;
    if (sample == null) {
      ai.showError(widget.book.title, 'Kitaptan metin çıkarılamadı (taranmış PDF olabilir).');
      return;
    }
    final (prov, model) = app.settings.state.config(LLMTier.smart);
    final cfg = LLMConfig(prov, model);
    ai.start(AIRequest(
      title: 'Ne hakkında: ${widget.book.title}',
      system: Prompts.summarySystem,
      user: Prompts.bookPreview(widget.book.title, widget.book.author, sample),
      config: cfg,
      maxTokens: 1500,
      cacheKey: ResponseCache.key(['preview', cfg.cacheID, widget.book.id, Prompts.lang]),
    ));
  }

  @override
  void dispose() {
    ai.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Dialog(
        child: SizedBox(width: 640, height: 560, child: AIPanel(ai: ai)),
      );
}

/// Kitap karnesi: okuma süresi, gün/oturum, vurgu-not-kelime sayıları ve vurgulardan yapay zekâ kapanış özeti.
class BookWrapUpDialog extends StatefulWidget {
  final Book book;
  const BookWrapUpDialog({super.key, required this.book});

  @override
  State<BookWrapUpDialog> createState() => _BookWrapUpDialogState();
}

class _BookWrapUpDialogState extends State<BookWrapUpDialog> {
  late final AIAssistant ai = context.read<AppState>().newAssistant();
  bool _showAi = false;

  @override
  void dispose() {
    ai.dispose();
    super.dispose();
  }

  Widget _tile(String value, String label) => Expanded(
        child: Card(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 6),
            child: Column(children: [
              Text(value, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w600)),
              Text(label, textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodySmall),
            ]),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final book = widget.book;
    final entries = app.tracker.entriesFor(book.id);
    final seconds = entries.fold<double>(0, (a, e) => a + e.seconds);
    final sessions = entries.fold<int>(0, (a, e) => a + e.sessions);
    final days = entries.map((e) => e.day).toSet();
    final dates = days.map(DateTime.tryParse).whereType<DateTime>().toList()..sort();
    final span = dates.isEmpty ? 0 : dates.last.difference(dates.first).inDays + 1;
    final marks = app.highlights.forBook(book.id).where((h) => !h.isInsight).toList();
    final notes = marks.where((h) => h.note.isNotEmpty).length;
    final journalEntries = app.journal.forBook(book.id);
    final words = app.vocab.items.where((e) => e.bookID?.toUpperCase() == book.id.toUpperCase() && !e.isCard).length;
    final cards = app.vocab.items.where((e) => e.bookID?.toUpperCase() == book.id.toUpperCase() && e.isCard).length;

    void summarize() {
      final sb = StringBuffer();
      for (final h in marks) {
        sb.write('- "${h.text.replaceAll('\n', ' ')}"');
        if (h.note.isNotEmpty) sb.write(' — not: ${h.note}');
        sb.write('\n');
      }
      if (journalEntries.isNotEmpty) {
        sb.write('\nOkurun bölüm sonu günlüğü:\n');
        for (final j in journalEntries) {
          sb.write('- ${j.chapterTitle}${j.mood != null ? ' (${j.mood})' : ''}: ${j.note}\n');
        }
      }
      final body = sb.toString();
      final clipped = body.length > 60000 ? body.substring(0, 60000) : body;
      final (prov, model) = app.settings.state.config(LLMTier.smart);
      final cfg = LLMConfig(prov, model);
      setState(() => _showAi = true);
      ai.start(AIRequest(
        title: 'Kapanış özeti: ${book.title}',
        system: Prompts.summarySystem,
        user: Prompts.wrapUp(book.title, book.author, clipped),
        config: cfg,
        maxTokens: 2048,
        cacheKey: ResponseCache.key(['wrapup', cfg.cacheID, book.id, clipped]),
      ));
    }

    return Dialog(
      child: SizedBox(
        width: 640,
        height: _showAi ? 640 : (journalEntries.isEmpty ? 460 : 580),
        child: _showAi
            ? AIPanel(ai: ai)
            : Padding(
                padding: const EdgeInsets.all(20),
                child: Column(children: [
                  const Text('🎉', style: TextStyle(fontSize: 44)),
                  Text(book.isFinished ? 'Kitabı tamamladın!' : 'Kitap karnesi', style: Theme.of(context).textTheme.titleLarge),
                  Text(book.title, textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleMedium),
                  if (book.author.isNotEmpty) Text(book.author),
                  const SizedBox(height: 12),
                  Row(children: [
                    _tile(durationText(seconds), 'okuma süresi'),
                    _tile('${span > 0 ? span : days.length}', span > 1 ? 'günde (${days.length} gün okudun)' : 'gün'),
                    _tile('$sessions', 'oturum'),
                  ]),
                  Row(children: [
                    _tile('${marks.length}', 'vurgu ($notes not)'),
                    _tile('$words', 'öğrenilen kelime'),
                    _tile('${journalEntries.length}', 'bölüm günlüğü'),
                    _tile('$cards', 'tekrar kartı'),
                  ]),
                  if (journalEntries.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Align(alignment: Alignment.centerLeft, child: Text('Okuma günlüğün', style: Theme.of(context).textTheme.titleSmall)),
                    const SizedBox(height: 4),
                    Expanded(
                      child: ListView(children: [
                        for (final j in journalEntries)
                          ListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            leading: Text(j.mood ?? '✍️', style: const TextStyle(fontSize: 18)),
                            title: Text(j.chapterTitle, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                            subtitle: j.note.isEmpty ? null : Text(j.note),
                          ),
                      ]),
                    ),
                  ] else
                    const Spacer(),
                  if (marks.isEmpty && journalEntries.isEmpty) const Text('Bu kitaptan henüz vurgu ya da bölüm notu olmadığı için özet oluşturulamıyor.'),
                  Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                    OutlinedButton.icon(
                      icon: const Icon(Icons.description_outlined, size: 16),
                      label: const Text('Obsidian / Markdown'),
                      onPressed: () async {
                        final md = BookMarkdownExporter.export(
                          book: book,
                          totalSeconds: seconds,
                          highlights: app.highlights.forBook(book.id),
                          journal: journalEntries,
                          cards: app.bookCards.forBook(book.id),
                        );
                        final saved = await FilePicker.saveFile(
                          dialogTitle: 'Markdown olarak kaydet',
                          fileName: BookMarkdownExporter.suggestedFileName(book),
                          bytes: Uint8List.fromList(utf8.encode(md)),
                        );
                        if (saved != null) {
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Kaydedildi: $saved')));
                          }
                        } else {
                          await Clipboard.setData(ClipboardData(text: md));
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Markdown panoya kopyalandı')));
                          }
                        }
                      },
                    ),
                    const Spacer(),
                    TextButton(onPressed: () => Navigator.pop(context), child: const Text('Kapat')),
                    FilledButton(onPressed: (marks.isEmpty && journalEntries.isEmpty) ? null : summarize, child: const Text('Vurgularımdan kapanış özeti')),
                  ]),
                ]),
              ),
      ),
    );
  }
}

/// Bölüm sonu nefes anı: 1-2 cümlelik serbest izlenim ve duygu etiketi.
class ChapterJournalDialog extends StatefulWidget {
  final String bookId;
  final int chapter;
  final String chapterTitle;
  final String? nextEstimate;
  const ChapterJournalDialog({super.key, required this.bookId, required this.chapter, required this.chapterTitle, this.nextEstimate});

  @override
  State<ChapterJournalDialog> createState() => _ChapterJournalDialogState();
}

class _ChapterJournalDialogState extends State<ChapterJournalDialog> {
  late final TextEditingController _c;
  String? _mood;

  @override
  void initState() {
    super.initState();
    final existing = context.read<JournalStore>().forChapter(widget.bookId, widget.chapter);
    _c = TextEditingController(text: existing?.note ?? '');
    _mood = existing?.mood;
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Bölüm sonu nefes anı'),
        content: SizedBox(
          width: 440,
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(widget.chapterTitle, style: Theme.of(context).textTheme.titleSmall),
            if (widget.nextEstimate != null)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text('Sıradaki bölüm ~${widget.nextEstimate}', style: Theme.of(context).textTheme.bodySmall),
              ),
            const SizedBox(height: 12),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final (emoji, label) in JournalEntry.moods)
                ChoiceChip(
                  label: Text('$emoji $label'),
                  selected: _mood == emoji,
                  onSelected: (_) => setState(() => _mood = _mood == emoji ? null : emoji),
                ),
            ]),
            const SizedBox(height: 12),
            TextField(
              controller: _c,
              autofocus: true,
              maxLines: 3,
              decoration: const InputDecoration(
                hintText: 'Bu bölümde aklında ne kaldı veya ne hissettin?',
                border: OutlineInputBorder(),
              ),
            ),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Kapat')),
          FilledButton(
            onPressed: () {
              context.read<JournalStore>().upsert(
                    bookID: widget.bookId,
                    chapter: widget.chapter,
                    chapterTitle: widget.chapterTitle,
                    mood: _mood,
                    note: _c.text,
                  );
              Navigator.pop(context, true);
            },
            child: const Text('Günlüğe kaydet'),
          ),
        ],
      );
}

/// Yardımcı: MarkdownText'i dışa aktar (başka dosyalarda tekrar import gerekmesin).
Widget markdownBody(String t) => MarkdownText(t);
