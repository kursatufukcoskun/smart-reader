import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:provider/provider.dart';

import '../../ai/assistant.dart';
import '../../ai/book_card_service.dart';
import '../../ai/book_chat.dart';
import '../../ai/llm_client.dart';
import '../../ai/prompts.dart';
import '../../app/app_state.dart';
import '../../model/book.dart';
import '../../model/bookmark.dart';
import '../../model/enums.dart';
import '../../model/highlight.dart';
import '../../model/vocab.dart';
import '../ai/ai_panel.dart';
import '../ai/chat_view.dart';
import '../../speech/speech_controller.dart';
import '../shared/markdown_text.dart';
import '../shared/book_cards_panel.dart';
import '../shared/focus_ui.dart';
import '../shared/position_conflict.dart';
import '../shared/speech_bar.dart';

enum _Panel { none, ai, chat, contents, search, cards }

/// PDF okuyucu (pdfrx / PDFium): sayfa sayfa gezinme, metin seçimi, vurgu, yer imi, arama, açıklama/çeviri, sohbet.
class PdfReaderPage extends StatefulWidget {
  final String bookId;
  final String? jumpToHighlightId;
  const PdfReaderPage({super.key, required this.bookId, this.jumpToHighlightId});

  @override
  State<PdfReaderPage> createState() => _PdfReaderPageState();
}

class _PdfReaderPageState extends State<PdfReaderPage> {
  late final AppState app = context.read<AppState>();
  final controller = PdfViewerController();
  late final PdfTextSearcher searcher = PdfTextSearcher(controller)..addListener(_onSearch);
  late final AIAssistant ai = app.newAssistant();
  late final ChatModel chat;
  late final SpeechController speech = app.newSpeech();
  PdfTextSelection? _selection;
  _Panel panel = _Panel.none;
  int page = 1;
  String? toast;
  Timer? _toastTimer;
  bool _invert = false;
  final GlobalKey _captureKey = GlobalKey();
  bool _cropMode = false;
  Offset? _cropStart, _cropNow;
  Uint8List? _pinnedPng;
  bool _pinCollapsed = false;
  Offset _pinOffset = const Offset(16, 16);
  // arXiv / 2 sütunlu akademik makale modu
  bool _columnMode = false;
  int _columnQuad = 0; // 0: Sol Üst, 1: Sol Alt, 2: Sağ Üst, 3: Sağ Alt
  ui.Image? _columnImg;
  int _columnImgKey = -1;
  // Aynı PDF içinde bölünmüş referans bölmesi
  bool _splitRefOpen = false;
  int _splitRefPage = 1;
  ui.Image? _splitRefImg;
  int _splitRefImgPage = -1;
  final _searchController = TextEditingController();
  bool _routeCurrent = true;
  bool _ready = false;

  Book get book => app.library.book(widget.bookId)!;

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_onHardwareKey);
    final b = book;
    page = (b.position + 1).clamp(1, math.max(1, b.pagesTotal ?? 1));
    chat = ChatModel(app.settings, app.llm, b.title)
      ..contextProvider = _buildContext
      ..saveNote = _saveChatNote;
    speech.source = SpeechSource(
      paragraphs: _speechParagraphs,
      highlight: (_) {},
      advance: _speechAdvance,
      title: () => book.title,
      subtitle: () => 'Sayfa $page',
    );
    speech.addListener(_onSpeech);
    app.library.addListener(_onLibrary);
    app.settings.addListener(speech.settingsChanged);
    app.library.touch(b.id);
    app.tracker.begin(b.id, b.position * Book.wordsPerPage);
    ai.addListener(_onAi);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _routeCurrent = ModalRoute.of(context)?.isCurrent ?? true;
  }

  @override
  void dispose() {
    _toastTimer?.cancel();
    _snippetTimer?.cancel();
    _columnImg?.dispose();
    _splitRefImg?.dispose();
    ai.removeListener(_onAi);
    app.library.removeListener(_onLibrary);
    speech.removeListener(_onSpeech);
    app.settings.removeListener(speech.settingsChanged);
    speech.dispose();
    app.tracker.end();
    searcher.removeListener(_onSearch);
    searcher.dispose();
    ai.dispose();
    chat.dispose();
    _searchController.dispose();
    HardwareKeyboard.instance.removeHandler(_onHardwareKey);
    super.dispose();
  }

  bool _isEditingText() {
    final ctx = FocusManager.instance.primaryFocus?.context;
    if (ctx == null) return false;
    return ctx.widget is EditableText || ctx.findAncestorWidgetOfExactType<EditableText>() != null;
  }

  bool _onHardwareKey(KeyEvent e) {
    if (!mounted || !_ready || !_routeCurrent || e is KeyUpEvent) return false;
    if (HardwareKeyboard.instance.isControlPressed ||
        HardwareKeyboard.instance.isAltPressed ||
        HardwareKeyboard.instance.isMetaPressed) {
      return false;
    }
    if (_isEditingText()) return false;
    final k = e.logicalKey;
    final total = book.pagesTotal ?? 0;
    if (k == LogicalKeyboardKey.arrowRight || k == LogicalKeyboardKey.pageDown) {
      if (_columnMode) {
        _stepColumn(1);
      } else if (total == 0 || page < total) {
        controller.goToPage(pageNumber: page + 1);
      }
      return true;
    }
    if (k == LogicalKeyboardKey.arrowLeft || k == LogicalKeyboardKey.pageUp) {
      if (_columnMode) {
        _stepColumn(-1);
      } else if (page > 1) {
        controller.goToPage(pageNumber: page - 1);
      }
      return true;
    }
    return false;
  }

  void _onAi() {
    if (!mounted) return;
    if (ai.isPresented && panel != _Panel.ai) {
      setState(() => panel = _Panel.ai);
    } else if (!ai.isPresented && panel == _Panel.ai) {
      setState(() => panel = _Panel.none);
    }
  }

  String? _conflictFor;

  void _onLibrary() {
    final o = app.library.remoteOffers[widget.bookId.toUpperCase()];
    if (o == null || !mounted || _conflictFor == o.updatedAt) return;
    _conflictFor = o.updatedAt;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      final b = book;
      final c = await showPositionConflict(
        context,
        local: PosInfo(where: 'Sayfa ${b.position + 1}', progress: b.progress, whenIso: b.progressUpdatedAt, snippet: b.snippet),
        remote: PosInfo(where: 'Sayfa ${o.position + 1}', progress: o.progress, whenIso: o.updatedAt, snippet: o.snippet, device: o.device),
      );
      if (c == null) return;
      if (c == ConflictChoice.stay) {
        app.library.keepLocalProgress(b.id);
        return;
      }
      if (c == ConflictChoice.jumpAndBookmark) {
        app.bookmarks.add(Bookmark(bookID: b.id, bookTitle: b.title, snippet: b.snippet ?? '', page: page - 1, location: '↩ Sayfa $page'));
      }
      app.library.clearRemoteOffer(b.id);
      app.library.applyRemoteProgress(b.id, o.position, 0, o.updatedAt);
      controller.goToPage(pageNumber: o.position + 1);
    });
  }

  Timer? _snippetTimer;

  void _captureSnippet() {
    _snippetTimer?.cancel();
    _snippetTimer = Timer(const Duration(seconds: 3), () async {
      if (!mounted || !_ready) return;
      final t = await controller.document.pages[page - 1].loadText();
      final text = (t?.fullText ?? '').replaceAll(RegExp(r'\s+'), ' ').trim();
      if (text.isNotEmpty) app.library.setSnippet(book.id, text);
    });
  }

  void _onSpeech() {
    if (mounted) setState(() {});
  }

  /// Sayfa metnini paragraflara böler (boş satır; yoksa ~450 karakterlik cümle grupları).
  Future<(List<SpeechUnit>, int)> _speechParagraphs() async {
    final t = await controller.document.pages[page - 1].loadText();
    final raw = (t?.fullText ?? '').replaceAll('\r', '');
    var parts = raw.split(RegExp(r'\n\s*\n')).map((e) => e.replaceAll(RegExp(r'\s+'), ' ').trim()).where((e) => e.length > 1).toList();
    if (parts.length <= 1) {
      final flat = raw.replaceAll(RegExp(r'\s+'), ' ').trim();
      parts = [];
      var cur = StringBuffer();
      for (final sent in flat.split(RegExp(r'(?<=[.!?])\s+'))) {
        cur.write('$sent ');
        if (cur.length > 450) {
          parts.add(cur.toString().trim());
          cur = StringBuffer();
        }
      }
      if (cur.toString().trim().isNotEmpty) parts.add(cur.toString().trim());
    }
    return ([for (var i = 0; i < parts.length; i++) SpeechUnit(i, parts[i])], 0);
  }

  Future<bool> _speechAdvance() async {
    final total = controller.pageCount;
    if (page >= total) return false;
    await controller.goToPage(pageNumber: page + 1);
    page = page + 1;
    await Future.delayed(const Duration(milliseconds: 600));
    return true;
  }

  void _onSearch() {
    if (mounted) setState(() {});
  }

  void _toast(String m) {
    setState(() => toast = m);
    _toastTimer?.cancel();
    _toastTimer = Timer(const Duration(seconds: 2), () {
      if (mounted) setState(() => toast = null);
    });
  }

  LLMConfig _cfg(LLMTier t) {
    final (p, m) = app.settings.state.config(t);
    return LLMConfig(p, m);
  }

  void _onPageChanged(int? n) {
    if (n == null) return;
    page = n;
    app.library.saveProgress(book.id, n - 1, 0);
    app.tracker.moved(n * Book.wordsPerPage.toDouble());
    _captureSnippet();
    if (mounted) setState(() {});
  }

  // ---- Seçim ----

  Future<List<PdfPageTextRange>> _ranges() async => await controller.textSelectionDelegate.getSelectedTextRanges();

  Future<(String, String)?> _selectionText() async {
    final r = await _ranges();
    if (r.isEmpty) return null;
    final text = r.map((e) => e.text).join(' ').replaceAll(RegExp(r'\s+'), ' ').trim();
    if (text.isEmpty) return null;
    final full = r.first.pageText.fullText.replaceAll(RegExp(r'\s+'), ' ');
    var para = full;
    final i = full.indexOf(text.length > 30 ? text.substring(0, 30) : text);
    if (para.length > 3500) {
      final from = math.max(0, (i < 0 ? 0 : i) - 1500);
      para = para.substring(from, math.min(full.length, from + 3500));
    }
    return (text, para);
  }

  Future<void> _highlight({bool openNote = false}) async {
    final ranges = await _ranges();
    if (ranges.isEmpty) return;
    final b = book;
    for (final r in ranges) {
      final rects = _lineRects(r);
      if (rects.isEmpty) continue;
      final h = Highlight(
        bookID: b.id,
        bookTitle: b.title,
        text: r.text.replaceAll(RegExp(r'\s+'), ' ').trim(),
        color: app.settings.state.highlightColor,
        page: r.pageNumber - 1,
        rects: rects,
        location: 'Sayfa ${r.pageNumber}',
      );
      app.highlights.add(h);
      if (openNote && r == ranges.first) _editNote(h);
    }
    await controller.textSelectionDelegate.clearTextSelection();
    setState(() {});
  }

  /// Seçili aralığın satır satır dikdörtgenleri: [x, y, genişlik, yükseklik] (sayfa koordinatı, sol-alt orijin).
  List<List<double>> _lineRects(PdfPageTextRange r) {
    final rects = r.pageText.charRects.sublist(r.start, r.end);
    final out = <PdfRect>[];
    for (final c in rects) {
      if (c.width <= 0 || c.height <= 0) continue;
      if (out.isNotEmpty) {
        final last = out.last;
        final sameLine = (c.bottom - last.bottom).abs() < last.height * 0.5 && c.left <= last.right + last.height;
        if (sameLine) {
          out[out.length - 1] = last.merge(c);
          continue;
        }
      }
      out.add(c);
    }
    return [for (final c in out) [c.left, c.bottom, c.right - c.left, c.top - c.bottom]];
  }

  void _editNote(Highlight h) {
    final c = TextEditingController(text: h.note);
    var color = h.color;
    showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: Text(h.isInsight ? '✨ İçgörü' : 'Vurgu'),
          content: SizedBox(
            width: 440,
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              MarkdownText(h.text),
              const SizedBox(height: 12),
              TextField(controller: c, autofocus: true, minLines: 2, maxLines: 6, decoration: const InputDecoration(labelText: 'Not', border: OutlineInputBorder())),
              const SizedBox(height: 12),
              Wrap(spacing: 8, children: [
                for (final k in HighlightColor.values)
                  InkWell(onTap: () => set(() => color = k), child: CircleAvatar(backgroundColor: k.color, radius: 14, child: k == color ? const Icon(Icons.check, size: 16, color: Colors.white) : null)),
              ]),
            ]),
          ),
          actions: [
            TextButton(
              onPressed: () {
                app.highlights.deleteIds([h.id]);
                Navigator.pop(ctx);
                setState(() {});
              },
              child: const Text('Sil'),
            ),
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Vazgeç')),
            FilledButton(
              onPressed: () {
                app.highlights.update(h.copyWith(note: c.text, color: color));
                app.settings.update((s) => s.copyWith(highlightColor: color));
                Navigator.pop(ctx);
                setState(() {});
              },
              child: const Text('Kaydet'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _perform(String action) async {
    final sel = await _selectionText();
    if (sel == null) return;
    final (text, para) = sel;
    final fast = _cfg(LLMTier.fast);
    final b = book;
    final short = text.length > 40 ? '${text.substring(0, 40)}…' : text;
    switch (action) {
      case 'explain':
        ai.start(AIRequest(
          title: short,
          system: Prompts.assistantSystem,
          user: Prompts.explain(text, para, b.title),
          config: fast,
          cacheKey: ResponseCache.key(['explain', fast.cacheID, text, para]),
          vocab: VocabDraft.make(text, para, b),
        ));
      case 'grammar':
        final words = text.split(RegExp(r'\s+')).length;
        final target = words >= 4 ? text : para;
        ai.start(AIRequest(
          title: 'Cümle çözümü',
          system: Prompts.assistantSystem,
          user: Prompts.grammar(target, b.title),
          config: fast,
          cacheKey: ResponseCache.key(['grammar', fast.cacheID, target]),
        ));
      case 'translate':
        ai.start(AIRequest(
          title: 'Paragraf çevirisi',
          system: Prompts.translatorSystem,
          user: Prompts.translateParagraph(para),
          config: fast,
          cacheKey: ResponseCache.key(['para', fast.cacheID, para]),
        ));
      case 'xray':
        chat.pendingPrompt = Prompts.xray(text);
        setState(() => panel = _Panel.chat);
      case 'critique':
        final smart = _cfg(LLMTier.smart);
        ai.start(AIRequest(
          title: 'Eleştirel okuma',
          system: Prompts.assistantSystem,
          user: Prompts.critique(text, para, b.title),
          config: smart,
          cacheKey: ResponseCache.key(['critique', smart.cacheID, text, para]),
        ));
      case 'trace':
        final smart = _cfg(LLMTier.smart);
        ai.start(AIRequest(
          title: 'Örnekle izle',
          system: Prompts.technicalSystem,
          user: Prompts.trace(text, para, b.title),
          config: smart,
          maxTokens: 2048,
          cacheKey: ResponseCache.key(['trace2', smart.cacheID, text, para]),
        ));
    }
  }

  String? _focusCard;

  Future<String?> _updateCards() async {
    try {
      final ctx = await _buildContext(250000);
      final (a, u) = await BookCardService.updateAll(app, book, ctx, page: page - 1);
      return a + u == 0 ? 'Yeni kart çıkmadı.' : '$a kart eklendi, $u kart güncellendi.';
    } catch (e) {
      return e is LLMException ? e.message : '$e';
    }
  }

  Future<void> _cardFromSelection() async {
    final sel = await _selectionText();
    if (sel == null) return;
    final term = sel.$1.length > 60 ? sel.$1.substring(0, 60) : sel.$1;
    _toast('“$term” için kart hazırlanıyor…');
    try {
      final ctx = await _buildContext(250000);
      final card = await BookCardService.forTerm(app, book, term, ctx, page: page - 1);
      await controller.textSelectionDelegate.clearTextSelection();
      setState(() {
        _focusCard = card.id;
        panel = _Panel.cards;
      });
      _toast('Kart kaydedildi: ${card.name}');
    } catch (e) {
      _toast(e is LLMException ? e.message : '$e');
    }
  }

  Future<void> _translatePage() async {
    final doc = controller.document;
    final t = await doc.pages[page - 1].loadText();
    final text = t?.fullText.trim() ?? '';
    if (text.isEmpty) {
      _toast('Bu sayfada metin yok (taranmış PDF olabilir)');
      return;
    }
    final fast = _cfg(LLMTier.fast);
    ai.start(AIRequest(
      title: 'Sayfa $page çevirisi',
      system: Prompts.translatorSystem,
      user: Prompts.translatePdfPage(text),
      config: fast,
      maxTokens: 4096,
      cacheKey: ResponseCache.key(['pdfpage', fast.cacheID, book.id, '$page']),
    ));
  }

  // ---- Yer imi ----

  Bookmark? get _bookmarkHere => app.bookmarks.forBook(book.id).where((x) => x.isNote != true && x.page == page - 1).firstOrNull;

  Future<void> _toggleBookmark() async {
    final ex = _bookmarkHere;
    if (ex != null) {
      app.bookmarks.deleteIds([ex.id]);
      _toast('Yer imi kaldırıldı');
    } else {
      final t = await controller.document.pages[page - 1].loadText();
      final snip = (t?.fullText ?? '').replaceAll(RegExp(r'\s+'), ' ').trim();
      app.bookmarks.add(Bookmark(
        bookID: book.id,
        bookTitle: book.title,
        snippet: snip.length > 110 ? snip.substring(0, 110) : snip,
        page: page - 1,
        location: 'Sayfa $page',
      ));
      _toast('Yer imi eklendi');
    }
    setState(() {});
  }

  void _saveChatNote(String text) {
    final clean = text.replaceAll('**', '');
    app.bookmarks.add(Bookmark(
      bookID: book.id,
      bookTitle: book.title,
      snippet: clean.length > 1500 ? clean.substring(0, 1500) : clean,
      page: page - 1,
      location: '📌 Sayfa $page',
      isNote: true,
    ));
    _toast('Not kaydedildi');
  }

  Future<BookContext> _buildContext(int budget) async {
    final doc = controller.document;
    final sections = <(String, String)>[];
    for (var i = 0; i < page; i++) {
      final t = await doc.pages[i].loadText();
      sections.add(('Sayfa ${i + 1}', t?.fullText ?? ''));
    }
    return BookContext.assemble(sections, budget, 'Sayfa $page/${doc.pages.length}');
  }

  // ---- Çizim ----

  void _paintHighlights(Canvas canvas, Rect pageRect, PdfPage pg) {
    final list = app.highlights.items.where((h) => h.bookID.toUpperCase() == book.id.toUpperCase() && h.page == pg.pageNumber - 1 && h.rects != null);
    for (final h in list) {
      final fill = Paint()..color = h.color.color.withValues(alpha: 0.38);
      for (final r in h.rects!) {
        if (r.length < 4) continue;
        final x = pageRect.left + r[0] / pg.width * pageRect.width;
        final top = pageRect.top + (1 - (r[1] + r[3]) / pg.height) * pageRect.height;
        final rect = Rect.fromLTWH(x, top, r[2] / pg.width * pageRect.width, r[3] / pg.height * pageRect.height);
        if (h.effectiveStyle == HighlightStyle.highlight) {
          canvas.drawRect(rect, fill);
        } else {
          final line = Paint()
            ..color = h.color.color
            ..strokeWidth = 2;
          canvas.drawLine(rect.bottomLeft, rect.bottomRight, line);
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final b = book;
    final theme = app.settings.state.theme;
    final width = MediaQuery.sizeOf(context).width;
    final total = b.pagesTotal ?? 0;
    return Scaffold(
      appBar: AppBar(
        title: Text(b.title, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15)),
        actions: [
          IconButton(
            tooltip: _bookmarkHere != null ? 'Yer imini kaldır' : 'Yer imi ekle',
            icon: Icon(_bookmarkHere != null ? Icons.bookmark : Icons.bookmark_outline),
            onPressed: _ready ? _toggleBookmark : null,
          ),
          IconButton(tooltip: 'Yer imleri ve vurgular', icon: const Icon(Icons.list), onPressed: () => setState(() => panel = panel == _Panel.contents ? _Panel.none : _Panel.contents)),
          IconButton(tooltip: 'Kitap kartları', icon: const Icon(Icons.badge_outlined), onPressed: () => setState(() => panel = panel == _Panel.cards ? _Panel.none : _Panel.cards)),
          IconButton(tooltip: 'Ara', icon: const Icon(Icons.search), onPressed: () => setState(() => panel = panel == _Panel.search ? _Panel.none : _Panel.search)),
          IconButton(tooltip: 'Sayfayı çevir', icon: const Icon(Icons.translate), onPressed: _ready ? _translatePage : null),
          IconButton(
            tooltip: _cropMode ? 'Kırpmadan çık' : 'Şekil / formül kırp (Vision / Sabitle)',
            icon: Icon(_cropMode ? Icons.close : Icons.crop_free),
            onPressed: _ready ? () => setState(() { _cropMode = !_cropMode; _cropStart = null; _cropNow = null; }) : null,
          ),
          IconButton(
            tooltip: _columnMode ? 'Akademik 2 sütun modundan çık' : 'Akademik 2 sütun modu (arXiv)',
            icon: Icon(_columnMode ? Icons.view_column : Icons.view_column_outlined),
            onPressed: _ready
                ? () {
                    setState(() {
                      _columnMode = !_columnMode;
                      _columnQuad = 0;
                    });
                    if (_columnMode) _renderColumnQuad();
                  }
                : null,
          ),
          IconButton(
            tooltip: _splitRefOpen ? 'Referans bölmesini kapat' : 'Referans bölmesi (bölünmüş görünüm)',
            icon: Icon(_splitRefOpen ? Icons.vertical_split : Icons.vertical_split_outlined),
            onPressed: _ready
                ? () {
                    setState(() {
                      _splitRefOpen = !_splitRefOpen;
                      if (_splitRefOpen) _splitRefPage = page;
                    });
                    if (_splitRefOpen) _renderSplitRef();
                  }
                : null,
          ),
          const FocusButton(),
          IconButton(
            tooltip: speech.isActive ? 'Sesli okumayı durdur' : 'Sesli oku',
            icon: Icon(speech.isActive ? Icons.headset_off_outlined : Icons.headphones_outlined),
            onPressed: !_ready ? null : (speech.isActive ? speech.stop : speech.start),
          ),
          IconButton(tooltip: 'Kitapla sohbet', icon: const Icon(Icons.chat_bubble_outline), onPressed: () => setState(() => panel = panel == _Panel.chat ? _Panel.none : _Panel.chat)),
          IconButton(tooltip: 'Koyu görünüm', icon: Icon(_invert ? Icons.light_mode : Icons.dark_mode_outlined), onPressed: () => setState(() => _invert = !_invert)),
        ],
      ),
      body: Row(children: [
        Expanded(
          child: Stack(children: [
            Positioned.fill(
              child: RepaintBoundary(
                key: _captureKey,
                child: ColorFiltered(
                  colorFilter: _invert || theme.isDark
                      ? const ColorFilter.matrix([-1, 0, 0, 0, 255, 0, -1, 0, 0, 255, 0, 0, -1, 0, 255, 0, 0, 0, 1, 0])
                      : const ColorFilter.mode(Colors.transparent, BlendMode.dst),
                  child: PdfViewer.file(
                    app.library.pdfFile(b).path,
                    controller: controller,
                    initialPageNumber: page,
                    params: PdfViewerParams(
                      backgroundColor: theme.bg,
                      onPageChanged: _onPageChanged,
                      onViewerReady: (doc, c) {
                        if (mounted) setState(() => _ready = true);
                        _onLibrary();
                      },
                      pagePaintCallbacks: [_paintHighlights, searcher.pageTextMatchPaintCallback],
                      textSelectionParams: PdfTextSelectionParams(
                        onTextSelectionChange: (s) {
                          _selection = s;
                          if (mounted) setState(() {});
                        },
                      ),
                    ),
                  ),
                ),
              ),
            ),
            if (_columnMode) _columnModeOverlay(theme, total),
            if (_cropMode) _cropOverlay(),
            if (_pinnedPng != null) _pinnedCard(),
            if (_selection?.hasSelectedText == true)
              Positioned(
                top: 8,
                left: 0,
                right: 0,
                child: Center(child: _selectionBar()),
              ),
            Positioned(left: 12, right: 12, bottom: 8, child: SpeechBar(speech: speech)),
            if (toast != null)
              Positioned(
                bottom: 90,
                left: 0,
                right: 0,
                child: Center(child: Material(color: Colors.black87, borderRadius: BorderRadius.circular(20), child: Padding(padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8), child: Text(toast!, style: const TextStyle(color: Colors.white))))),
              ),
          ]),
        ),
        if (_splitRefOpen) ...[const VerticalDivider(width: 1), SizedBox(width: math.min(500, width * 0.44), child: _splitRefPane(theme, total))],
        if (panel != _Panel.none) ...[const VerticalDivider(width: 1), SizedBox(width: math.min(460, width * 0.45), child: _panelBody())],
      ]),
      bottomNavigationBar: BottomAppBar(
        height: 44,
        child: Row(children: [
          IconButton(icon: const Icon(Icons.chevron_left), onPressed: _ready && page > 1 ? () => controller.goToPage(pageNumber: page - 1) : null),
          Expanded(child: Text('Sayfa $page / $total  ·  %${(b.progress * 100).round()}', textAlign: TextAlign.center, style: const TextStyle(fontSize: 12))),
          IconButton(icon: const Icon(Icons.chevron_right), onPressed: _ready && (total == 0 || page < total) ? () => controller.goToPage(pageNumber: page + 1) : null),
        ]),
      ),
    );
  }

  Widget _selectionBar() {
    Widget b(String l, IconData i, VoidCallback f) => TextButton.icon(onPressed: f, icon: Icon(i, size: 18), label: Text(l));
    return Material(
      elevation: 6,
      borderRadius: BorderRadius.circular(12),
      color: Theme.of(context).colorScheme.surfaceContainerHigh,
      child: Wrap(children: [
        b('Vurgula', Icons.border_color, _highlight),
        b('Not', Icons.edit_note, () => _highlight(openNote: true)),
        b('Açıkla', Icons.lightbulb_outline, () => _perform('explain')),
        b('Paragrafı çevir', Icons.translate, () => _perform('translate')),
        b('Cümleyi çöz', Icons.account_tree_outlined, () => _perform('grammar')),
        b('Kim/Ne?', Icons.person_search, () => _perform('xray')),
        b('Kart', Icons.badge_outlined, _cardFromSelection),
        b('Eleştir', Icons.psychology_alt_outlined, () => _perform('critique')),
        b('Örnekle izle', Icons.route_outlined, () => _perform('trace')),
      ]),
    );
  }

  Widget _panelBody() => switch (panel) {
        _Panel.ai => AIPanel(ai: ai),
        _Panel.chat => ChatView(chat: chat, onClose: () => setState(() => panel = _Panel.none)),
        _Panel.contents => _contents(),
        _Panel.search => _search(),
        _Panel.cards => BookCardsPanel(
              bookId: book.id,
              page: page - 1,
              onUpdate: _updateCards,
              focusCardId: _focusCard,
              onJump: (_, pg) {
                if (pg != null) controller.goToPage(pageNumber: pg + 1);
              },
              onClose: () => setState(() => panel = _Panel.none),
            ),
        _Panel.none => const SizedBox(),
      };

  Widget _contents() {
    final bms = context.watch<BookmarkStore>().forBook(book.id);
    final hls = context.watch<HighlightStore>().forBook(book.id);
    return DefaultTabController(
      length: 2,
      child: Material(
        child: Column(children: [
          Row(children: [
            const Expanded(child: TabBar(tabs: [Tab(text: 'Yer imleri'), Tab(text: 'Vurgular')])),
            IconButton(icon: const Icon(Icons.close), onPressed: () => setState(() => panel = _Panel.none)),
          ]),
          Expanded(
            child: TabBarView(children: [
              ListView(children: [
                for (final x in bms)
                  ListTile(
                    leading: Icon(x.isNote == true ? Icons.push_pin_outlined : Icons.bookmark_outline),
                    title: Text(x.location),
                    subtitle: Text(x.snippet, maxLines: 3, overflow: TextOverflow.ellipsis),
                    onTap: () => controller.goToPage(pageNumber: (x.page ?? 0) + 1),
                    trailing: IconButton(icon: const Icon(Icons.delete_outline), onPressed: () => app.bookmarks.deleteIds([x.id])),
                  ),
              ]),
              ListView(children: [
                for (final h in hls)
                  ListTile(
                    leading: h.isInsight ? const Icon(Icons.auto_awesome) : Icon(Icons.circle, size: 16, color: h.color.color),
                    title: Text(h.text, maxLines: 4, overflow: TextOverflow.ellipsis),
                    subtitle: Text([h.location, if (h.note.isNotEmpty) '✎ ${h.note}'].join('\n')),
                    onTap: () {
                      if (h.page != null) controller.goToPage(pageNumber: h.page! + 1);
                    },
                    trailing: IconButton(icon: const Icon(Icons.edit_outlined), onPressed: () => _editNote(h)),
                  ),
              ]),
            ]),
          ),
        ]),
      ),
    );
  }

  Widget _search() => Material(
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 4, 0),
            child: Row(children: [
              Expanded(
                child: TextField(
                  controller: _searchController,
                  autofocus: true,
                  decoration: const InputDecoration(labelText: 'PDF içinde ara', isDense: true, border: OutlineInputBorder()),
                  onSubmitted: (v) => v.trim().length < 2 ? searcher.resetTextSearch() : searcher.startTextSearch(v.trim(), caseInsensitive: true),
                ),
              ),
              IconButton(
                icon: const Icon(Icons.close),
                onPressed: () {
                  searcher.resetTextSearch();
                  setState(() => panel = _Panel.none);
                },
              ),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.all(8),
            child: Row(children: [
              Text(searcher.isSearching ? 'Aranıyor…' : '${searcher.matches.length} sonuç'),
              const Spacer(),
              IconButton(icon: const Icon(Icons.keyboard_arrow_up), onPressed: searcher.matches.isEmpty ? null : searcher.goToPrevMatch),
              IconButton(icon: const Icon(Icons.keyboard_arrow_down), onPressed: searcher.matches.isEmpty ? null : searcher.goToNextMatch),
            ]),
          ),
          Expanded(
            child: ListView(children: [
              for (var i = 0; i < searcher.matches.length && i < 200; i++)
                ListTile(
                  dense: true,
                  selected: searcher.currentIndex == i,
                  title: Text(searcher.matches[i].text, maxLines: 2, overflow: TextOverflow.ellipsis),
                  subtitle: Text('Sayfa ${searcher.matches[i].pageNumber}'),
                  onTap: () => searcher.goToMatchOfIndex(i),
                ),
            ]),
          ),
        ]),
      );

  Widget _cropOverlay() {
    final rect = (_cropStart != null && _cropNow != null) ? Rect.fromPoints(_cropStart!, _cropNow!) : null;
    return Positioned.fill(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onPanStart: (d) => setState(() {
          _cropStart = d.localPosition;
          _cropNow = d.localPosition;
        }),
        onPanUpdate: (d) => setState(() => _cropNow = d.localPosition),
        onPanEnd: (_) async {
          final r = (_cropStart != null && _cropNow != null) ? Rect.fromPoints(_cropStart!, _cropNow!) : null;
          setState(() {
            _cropMode = false;
            _cropStart = null;
            _cropNow = null;
          });
          if (r == null || r.width < 24 || r.height < 24) return;
          await _captureAndPrompt(r);
        },
        child: Stack(children: [
          Container(color: Colors.black.withValues(alpha: 0.22)),
          if (rect != null)
            Positioned.fromRect(
              rect: rect,
              child: Container(
                decoration: BoxDecoration(
                  color: Colors.deepOrange.withValues(alpha: 0.14),
                  border: Border.all(color: Colors.deepOrange, width: 2),
                  borderRadius: BorderRadius.circular(6),
                ),
              ),
            ),
          Positioned(
            top: 12,
            left: 0,
            right: 0,
            child: Center(
              child: Material(
                color: Colors.black87,
                borderRadius: BorderRadius.circular(20),
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  child: Text('Diyagram veya formülün etrafını sürükleyerek seç', style: TextStyle(color: Colors.white, fontSize: 13)),
                ),
              ),
            ),
          ),
        ]),
      ),
    );
  }

  Future<void> _captureAndPrompt(Rect rect) async {
    try {
      final boundary = _captureKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      if (boundary == null) return;
      const ratio = 2.0;
      final full = await boundary.toImage(pixelRatio: ratio);
      final src = Rect.fromLTWH(
        (rect.left * ratio).clamp(0, full.width.toDouble()),
        (rect.top * ratio).clamp(0, full.height.toDouble()),
        (rect.width * ratio).clamp(1, full.width.toDouble()),
        (rect.height * ratio).clamp(1, full.height.toDouble()),
      );
      final w = math.max(1, src.width.round());
      final h = math.max(1, src.height.round());
      final rec = ui.PictureRecorder();
      final canvas = Canvas(rec);
      canvas.drawImageRect(full, src, Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()), Paint());
      final cropped = await rec.endRecording().toImage(w, h);
      final data = await cropped.toByteData(format: ui.ImageByteFormat.png);
      full.dispose();
      cropped.dispose();
      if (data == null || !mounted) return;
      final png = data.buffer.asUint8List();
      await _showVisionDialog(png);
    } catch (e) {
      if (mounted) _toast('Görsel kırpılamadı: $e');
    }
  }

  Future<void> _showVisionDialog(Uint8List png) async {
    final custom = TextEditingController();
    final b64 = base64Encode(png);
    final action = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Seçili şekil / formül'),
        content: SizedBox(
          width: 480,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 240),
              child: ClipRRect(borderRadius: BorderRadius.circular(8), child: Image.memory(png, fit: BoxFit.contain)),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: custom,
              decoration: const InputDecoration(hintText: 'İsteğe bağlı özel soru…', border: OutlineInputBorder(), isDense: true),
            ),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, 'pin'), child: const Text('📌 Ekrana sabitle')),
          TextButton(onPressed: () => Navigator.pop(ctx, 'formula'), child: const Text('Formülü çöz')),
          ValueListenableBuilder<TextEditingValue>(
            valueListenable: custom,
            builder: (_, val, __) => FilledButton(
              onPressed: () => Navigator.pop(ctx, val.text.trim().isNotEmpty ? 'custom' : 'diagram'),
              child: Text(val.text.trim().isNotEmpty ? 'Soruyu sor' : 'Diyagramı anlat'),
            ),
          ),
        ],
      ),
    );
    if (action == null || !mounted) return;
    if (action == 'pin') {
      setState(() {
        _pinnedPng = png;
        _pinCollapsed = false;
      });
      return;
    }
    final smart = _cfg(LLMTier.smart);
    setState(() => panel = _Panel.ai);
    ai.start(AIRequest(
      title: action == 'formula' ? 'Formül çözümü' : 'Diyagram analizi',
      system: Prompts.technicalSystem,
      user: Prompts.visionAnalyze(action, book.title, custom: custom.text),
      config: smart,
      maxTokens: 2048,
      imageBase64: b64,
    ));
  }

  Widget _pinnedCard() => Positioned(
        left: _pinOffset.dx,
        top: _pinOffset.dy,
        child: GestureDetector(
          onPanUpdate: (d) => setState(() {
            _pinOffset = Offset(math.max(4, _pinOffset.dx + d.delta.dx), math.max(4, _pinOffset.dy + d.delta.dy));
          }),
          child: Material(
            elevation: 8,
            borderRadius: BorderRadius.circular(12),
            color: const Color(0xF018181C),
            child: SizedBox(
              width: _pinCollapsed ? 180 : 340,
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  child: Row(children: [
                    const Expanded(child: Text('📌 Sabit şekil', style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600))),
                    InkWell(
                      onTap: () => setState(() => _pinCollapsed = !_pinCollapsed),
                      child: Padding(padding: const EdgeInsets.symmetric(horizontal: 6), child: Text(_pinCollapsed ? '+' : '−', style: const TextStyle(color: Colors.white))),
                    ),
                    InkWell(
                      onTap: () => setState(() => _pinnedPng = null),
                      child: const Padding(padding: EdgeInsets.symmetric(horizontal: 6), child: Text('✕', style: TextStyle(color: Colors.white))),
                    ),
                  ]),
                ),
                if (!_pinCollapsed)
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 280),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                      child: ClipRRect(borderRadius: BorderRadius.circular(8), child: Image.memory(_pinnedPng!, fit: BoxFit.contain)),
                    ),
                  ),
              ]),
            ),
          ),
        ),
      );

  // ---- arXiv / 2 sütunlu akademik makale modu & bölünmüş referans bölmesi ----

  static const _quadLabels = ['Sol Üst', 'Sol Alt', 'Sağ Üst', 'Sağ Alt'];

  Future<ui.Image> _decodePdfImage(PdfImage raw) {
    final c = Completer<ui.Image>();
    ui.decodeImageFromPixels(raw.pixels, raw.width, raw.height, ui.PixelFormat.bgra8888, c.complete);
    return c.future;
  }

  Future<void> _renderColumnQuad() async {
    if (!_ready || !_columnMode) return;
    final key = page * 10 + _columnQuad;
    if (_columnImgKey == key && _columnImg != null) return;
    final doc = controller.document;
    if (page < 1 || page > doc.pages.length) return;
    final p = doc.pages[page - 1];
    final fullW = 2000.0;
    final fullH = math.max(1.0, fullW * p.height / p.width);
    final q = _columnQuad;
    final x = q < 2 ? 0 : (fullW * 0.485).round();
    final w = q < 2 ? (fullW * 0.515).round() : (fullW.round() - x);
    final y = (q % 2 == 0) ? 0 : (fullH * 0.45).round();
    final h = (q % 2 == 0) ? (fullH * 0.55).round() : (fullH.round() - y);
    final raw = await p.render(x: x, y: y, width: w, height: h, fullWidth: fullW, fullHeight: fullH);
    if (raw == null || !mounted) return;
    final img = await _decodePdfImage(raw);
    raw.dispose();
    if (!mounted) {
      img.dispose();
      return;
    }
    _columnImg?.dispose();
    setState(() {
      _columnImg = img;
      _columnImgKey = key;
    });
  }

  void _stepColumn(int delta) {
    final total = book.pagesTotal ?? controller.document.pages.length;
    final next = _columnQuad + delta;
    if (next >= 0 && next <= 3) {
      setState(() => _columnQuad = next);
      _renderColumnQuad();
    } else if (next > 3 && page < total) {
      setState(() {
        _columnQuad = 0;
        page += 1;
      });
      controller.goToPage(pageNumber: page);
      _renderColumnQuad();
    } else if (next < 0 && page > 1) {
      setState(() {
        _columnQuad = 3;
        page -= 1;
      });
      controller.goToPage(pageNumber: page);
      _renderColumnQuad();
    }
  }

  Widget _columnModeOverlay(ReaderTheme theme, int total) => Positioned.fill(
        child: Container(
          color: theme.bg,
          child: Stack(children: [
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onTapUp: (d) {
                  final w = MediaQuery.sizeOf(context).width;
                  if (d.localPosition.dx < w * 0.25) _stepColumn(-1);
                  if (d.localPosition.dx > w * 0.75) _stepColumn(1);
                },
                child: _columnImg == null
                    ? const Center(child: CircularProgressIndicator())
                    : SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(16, 56, 16, 72),
                        child: Center(
                          child: ColorFiltered(
                            colorFilter: _invert || theme.isDark
                                ? const ColorFilter.matrix([-1, 0, 0, 0, 255, 0, -1, 0, 0, 255, 0, 0, -1, 0, 255, 0, 0, 0, 1, 0])
                                : const ColorFilter.mode(Colors.transparent, BlendMode.dst),
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 820),
                              child: RawImage(image: _columnImg, fit: BoxFit.fitWidth),
                            ),
                          ),
                        ),
                      ),
              ),
            ),
            Positioned(
              top: 10,
              left: 0,
              right: 0,
              child: Center(
                child: Material(
                  elevation: 6,
                  borderRadius: BorderRadius.circular(99),
                  color: Theme.of(context).colorScheme.surfaceContainerHigh,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Text('Sayfa $page / $total · ${_quadLabels[_columnQuad]} (${_columnQuad + 1}/4)', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                      const SizedBox(width: 8),
                      InkWell(onTap: () => setState(() => _columnMode = false), child: const Icon(Icons.close, size: 18)),
                    ]),
                  ),
                ),
              ),
            ),
            Positioned(
              bottom: 14,
              left: 0,
              right: 0,
              child: Center(
                child: Material(
                  elevation: 6,
                  borderRadius: BorderRadius.circular(99),
                  color: Theme.of(context).colorScheme.surfaceContainerHigh,
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    IconButton(onPressed: (_columnQuad > 0 || page > 1) ? () => _stepColumn(-1) : null, icon: const Icon(Icons.chevron_left)),
                    for (var i = 0; i < 4; i++)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 2),
                        child: ChoiceChip(
                          visualDensity: VisualDensity.compact,
                          label: Text('${i + 1}'),
                          selected: i == _columnQuad,
                          onSelected: (_) {
                            setState(() => _columnQuad = i);
                            _renderColumnQuad();
                          },
                        ),
                      ),
                    IconButton(onPressed: (_columnQuad < 3 || page < total) ? () => _stepColumn(1) : null, icon: const Icon(Icons.chevron_right)),
                  ]),
                ),
              ),
            ),
          ]),
        ),
      );

  Future<void> _renderSplitRef() async {
    if (!_ready || !_splitRefOpen) return;
    final doc = controller.document;
    final pNum = _splitRefPage.clamp(1, doc.pages.length);
    if (_splitRefImgPage == pNum && _splitRefImg != null) return;
    final p = doc.pages[pNum - 1];
    final w = 1200;
    final h = math.max(1, (w * p.height / p.width).round());
    final raw = await p.render(fullWidth: w.toDouble(), fullHeight: h.toDouble());
    if (raw == null || !mounted) return;
    final img = await _decodePdfImage(raw);
    raw.dispose();
    if (!mounted) {
      img.dispose();
      return;
    }
    _splitRefImg?.dispose();
    setState(() {
      _splitRefImg = img;
      _splitRefImgPage = pNum;
    });
  }

  Widget _splitRefPane(ReaderTheme theme, int total) => Material(
        color: theme.bg,
        child: Column(children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            color: Theme.of(context).colorScheme.surfaceContainerHigh,
            child: Row(children: [
              Expanded(child: Text('Referans · Sayfa $_splitRefPage / $total', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600))),
              IconButton(
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.chevron_left, size: 18),
                onPressed: _splitRefPage > 1
                    ? () {
                        setState(() => _splitRefPage -= 1);
                        _renderSplitRef();
                      }
                    : null,
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.chevron_right, size: 18),
                onPressed: _splitRefPage < total
                    ? () {
                        setState(() => _splitRefPage += 1);
                        _renderSplitRef();
                      }
                    : null,
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.close, size: 18),
                onPressed: () => setState(() => _splitRefOpen = false),
              ),
            ]),
          ),
          Expanded(
            child: _splitRefImg == null
                ? const Center(child: CircularProgressIndicator())
                : SingleChildScrollView(
                    padding: const EdgeInsets.all(8),
                    child: ColorFiltered(
                      colorFilter: _invert || theme.isDark
                          ? const ColorFilter.matrix([-1, 0, 0, 0, 255, 0, -1, 0, 0, 255, 0, 0, -1, 0, 255, 0, 0, 0, 1, 0])
                          : const ColorFilter.mode(Colors.transparent, BlendMode.dst),
                      child: RawImage(image: _splitRefImg, fit: BoxFit.fitWidth),
                    ),
                  ),
          ),
        ]),
      );
}

