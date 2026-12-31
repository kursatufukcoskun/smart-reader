import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData, rootBundle;
import 'package:path/path.dart' as p;
import 'package:webview_cef/webview_cef.dart';

import '../ai/assistant.dart';
import '../ai/book_card_service.dart';
import '../ai/book_chat.dart';
import '../ai/flashcards.dart';
import '../ai/llm_client.dart';
import '../ai/prompts.dart';
import '../ai/study.dart';
import '../app/app_state.dart';
import '../core/html_text.dart';
import '../core/iso_date.dart';
import '../core/json_file.dart';
import '../core/search_text.dart';
import '../epub/epub_package.dart';
import '../model/book.dart';
import '../model/bookmark.dart';
import '../ui/shared/position_conflict.dart';
import '../model/engagement.dart';
import '../model/vocab_recall.dart';
import '../model/enums.dart';
import '../model/focus.dart';
import '../model/reading_tracker.dart' show durationText;
import '../model/highlight.dart';
import '../model/known_words.dart';
import '../core/language_detect.dart';
import '../model/library_store.dart';
import '../model/vocab.dart';
import '../speech/speech_controller.dart';
import 'ink_images.dart';

String jsString(String s) => jsonEncode(s);

class SelectionInfo {
  final String text, paragraph;
  const SelectionInfo(this.text, this.paragraph);
}

enum SelectionAction { highlight, note, explain, grammar, translateParagraph, dictionary, xray, critique, trace, range, known, card }

class FootnoteInfo {
  final String text;
  final int chapter;
  final String fragment;
  const FootnoteInfo(this.text, this.chapter, this.fragment);
}

class GlossTap {
  final String word, gloss, paragraph;
  const GlossTap(this.word, this.gloss, this.paragraph);
}

class ReturnPoint {
  final int chapter;
  final double fraction;
  const ReturnPoint(this.chapter, this.fraction);
}

class RangeAnchor {
  final int chapter, start, end;
  final String preview;
  const RangeAnchor(this.chapter, this.start, this.end, this.preview);
}

class _VisiblePara {
  final int id;
  final String text;
  const _VisiblePara(this.id, this.text);
}

/// Okurken araya giren tek soruluk hatırlama kartı.
class CheckpointQuiz {
  final String passage;
  bool loading = true, revealed = false;
  String? question, answer;
  CheckpointQuiz(this.passage);
}

/// EPUB okuyucunun durumu ve mantığı. Android `EPUBReaderModel`'in karşılığı: sayfa gömülü Chromium'da (CEF)
/// çalışan aynı JS (`assets/reader_base.js`) ile sürülür.
class EpubReaderModel extends ChangeNotifier {
  static const _channel = 'LlmBridge';

  final AppState app;
  final String bookId;
  late final EpubPackage pkg;
  late final WebViewController web;
  late final AIAssistant ai = app.newAssistant();
  late final ChatModel chat;
  late final SpeechController speech = app.newSpeech();
  bool _speechLoading = false;

  bool ready = false;
  bool _webInit = false, _pendingFinish = false;
  String? loadError;

  int chapterIndex = 0;
  double scrollFraction = 0;
  int pageCur = 0, pageTotal = 0;
  bool hasSelection = false;
  bool isTranslatingPage = false;
  bool translationsHidden = false;
  bool isGlossing = false;
  bool glossesHidden = false;
  bool isGeneratingInsights = false;
  String? toast, alertMessage;
  (String code, String context)? pendingCodeConvert;
  Highlight? editing;
  bool editingFocusNote = false;
  FootnoteInfo? footnote;
  RangeAnchor? rangeAnchor;
  ReturnPoint? returnPoint;
  int? resumeDays;
  bool openChat = false;
  ChapterStudyModel? study;
  HardWordsModel? hardWords;
  VoidCallback? onCenterTap;

  // Arama
  String searchQuery = '';
  List<SearchHit> searchHits = [];
  bool searching = false;
  String? searchMessage;
  Timer? _searchTimer;
  List<FoldedText>? _searchTexts;
  (String, int, String)? _pendingFind;

  String _baseScript = '', _desktopScript = '', _vocabScript = '';
  double _restoreFraction = 0;
  String? _pendingFragment, _pendingHighlightID;
  bool _restored = false;
  String? _lastCss, _lastMode;
  bool? _appliedBionic, _appliedRuler, _appliedParaFocus;
  bool pacerOpen = false;
  bool pacerRunning = false;
  bool pacerFromTracker = false;
  int pacerWpm = 220;
  Completer<void>? _loadWaiter;
  final InkImages _inkImages = InkImages();
  final Map<int, String> _chapterTexts = {};
  Map<int, int> chapterDensity = {};
  bool _densityLoaded = false;
  Timer? _toastTimer, _resumeTimer;
  bool _disposed = false;

  EpubReaderModel(this.app, this.bookId);

  Book get book => app.library.book(bookId)!;
  LibraryStore get _lib => app.library;
  RemoteProgressOffer? get remoteOffer => _lib.remoteOffers[bookId.toUpperCase()];

  String chapterTitle(int i) => pkg.toc.where((t) => t.spineIndex == i).firstOrNull?.title ?? 'Bölüm ${i + 1}';

  Future<void> init() async {
    try {
      final b = book;
      pkg = await EpubPackage.load(_lib.epubRoot(b));
      chat = ChatModel(app.settings, app.llm, b.title)
        ..contextProvider = buildChatContext
        ..saveNote = saveChatNote;
      speech.source = SpeechSource(
        paragraphs: _speechParagraphs,
        highlight: (id) => js('window.__llmSpeakMark(${id ?? 'null'})'),
        advance: _speechAdvance,
        title: () => book.title,
        subtitle: () => chapterTitle(chapterIndex),
        showTranslation: (id, text) => js('window.__llmInsert($id, ${jsString(text)}); window.__llmShow();'),
      );
      app.settings.addListener(speech.settingsChanged);
      speech.addListener(notifyListeners);
      _baseScript = await rootBundle.loadString('assets/reader_base.js');
      _desktopScript = await rootBundle.loadString('assets/reader_desktop.js');
      _vocabScript = await rootBundle.loadString('assets/reader_vocab.js');
      chapterIndex = b.position.clamp(0, pkg.spine.length - 1);
      scrollFraction = b.scrollFraction;
      _restoreFraction = b.scrollFraction;
      returnPoint = await _loadReturn();
      _lib.touch(bookId);
      app.settings.addListener(_onSettings);
      app.vocab.addListener(_scheduleVocab);
      _lib.addListener(_onLibrary);

      web = WebviewManager().createWebView(loading: null);
      web.setWebviewListener(WebviewEventsListener(
        onLoadEnd: (_, url) {
          if (!_webInit) {
            _pendingFinish = true;
            return;
          }
          _onPageFinished();
        },
        onUrlChanged: (_) => _registerChannel(),
        onLoadStart: (_, __) => _registerChannel(),
      ));
      await web.initialize(_chapterUrl(chapterIndex));
      _webInit = true;
      _registerChannel();
      ready = true;
      if (_pendingFinish) {
        _pendingFinish = false;
        _onPageFinished();
      }
      _computeResume();
      app.tracker.begin(bookId, book.wordPosition);
      _startEngagement();
      notifyListeners();
    } catch (e) {
      loadError = '$e';
      notifyListeners();
    }
  }

  String _chapterUrl(int i) => Uri.file(pkg.spine[i].file.path).toString();

  void _registerChannel() {
    if (!_webInit) return;
    web.setJavaScriptChannels({
      JavascriptChannel(
        name: _channel,
        onMessageReceived: (m) {
          try {
            // Eklenti argümanı bir kez daha JSON'a sarıyor: dize çıkarsa tekrar çöz.
            Object? decoded = jsonDecode(m.message);
            if (decoded is String) decoded = jsonDecode(decoded);
            _handleJs(decoded as Map<String, dynamic>);
          } catch (e, st) {
            debugPrint('reader bridge error: $e\n$st');
          }
          // Kanalı yanıtsız bırakmak CEF tarafında bekleyen çağrı bırakır.
          web.sendJavaScriptChannelCallBack(false, '""', m.callbackId, m.frameId);
        },
      ),
    });
  }

  // ---- JS yardımcıları ----

  void js(String script) {
    if (!ready || _disposed) return;
    web.executeJavaScript(script);
  }

  /// JS ifadesini çalıştırıp JSON olarak dönen metni çözer (`JSON.stringify` ya da düz string).
  Future<String?> evalString(String script) async {
    if (!ready || _disposed) return null;
    final raw = await web.evaluateJavascript(script);
    if (raw == null) return null;
    var s = '$raw';
    if (s == 'null' || s == 'undefined' || s.isEmpty) return null;
    if (s.startsWith('"') && s.endsWith('"')) {
      try {
        s = jsonDecode(s) as String;
      } catch (_) {}
    }
    return s;
  }

  Future<Map<String, dynamic>?> _evalJson(String script) async {
    final s = await evalString(script);
    if (s == null) return null;
    try {
      return jsonDecode(s) as Map<String, dynamic>;
    } catch (_) {
      return null;
    }
  }

  // ---- Sayfa yaşam döngüsü ----

  String get _modeJs {
    final s = app.settings.state;
    final paged = s.readingMode == ReadingMode.paged;
    final smooth = !s.theme.isEink;
    final cols = s.columns == ColumnMode.double ? 2 : 1;
    return 'window.__llmSetMode($paged, ${s.edgeTap}, $smooth, ${s.margin}, $cols); window.__llmSetLayout(${jsString(s.translationLayout.name)});';
  }

  Future<void> _onPageFinished() async {
    if (!ready || _disposed) return;
    final css = app.settings.css;
    final mjs = _modeJs;
    _lastCss = css;
    _lastMode = mjs;
    web.executeJavaScript('$_baseScript\n$_desktopScript\n$_vocabScript\nwindow.__llmSetStyle(${jsString(css)}); $mjs');
    await Future.delayed(const Duration(milliseconds: 60));
    _applyHighlightsToPage();
    final frag = _pendingFragment;
    if (frag != null && frag.isNotEmpty) {
      js('(function(){var e=document.getElementById(${jsString(frag)})||document.getElementsByName(${jsString(frag)})[0]; if(e) e.scrollIntoView(); if(window.__llmSync) window.__llmSync();})()');
    } else if (_restoreFraction > 0 || app.settings.state.readingMode == ReadingMode.paged) {
      js('window.__llmGoFraction($_restoreFraction);');
    }
    final hid = _pendingHighlightID;
    if (hid != null) {
      _pendingHighlightID = null;
      js('window.__llmScrollToHighlight(${jsString(hid)})');
    }
    _applyReadingAids(force: true);
    _applyVocab();
    _markInkImages();
    final find = _pendingFind;
    if (find != null) {
      _pendingFind = null;
      js('window.__llmFindShow(${jsString(find.$1)}, ${find.$2}, ${jsString(find.$3)})');
    }
    _restored = true;
    _maybeOfferPreChapter();
    _loadWaiter?.complete();
    _loadWaiter = null;
  }

  /// Resim formülleri işaretler; CSS onları temanın rengine uydurur.
  Future<void> _markInkImages() async {
    final chapter = chapterIndex;
    final srcs = await _inkImages.find(pkg.spine[chapter].file);
    if (srcs.isEmpty || chapter != chapterIndex) return;
    js('(function(s){document.querySelectorAll("img").forEach(function(i){'
        'if(s.indexOf(i.getAttribute("src"))>=0 && !i.closest("figure")) i.classList.add("llm-ink");});})(${jsonEncode(srcs)})');
  }

  void _onSettings() {
    if (!ready) return;
    final css = app.settings.css, mjs = _modeJs;
    if (css != _lastCss || mjs != _lastMode) {
      _lastCss = css;
      _lastMode = mjs;
      js('if (window.__llmSetStyle) { window.__llmSetStyle(${jsString(css)}); $mjs }');
    }
    _applyReadingAids();
    _checkpoint.every = app.settings.state.checkpointWords;
    _scheduleVocab();
    notifyListeners();
  }

  void _onLibrary() => notifyListeners();

  void _applyReadingAids({bool force = false}) {
    final s = app.settings.state;
    if (force) {
      _appliedBionic = null;
      _appliedRuler = null;
      _appliedParaFocus = null;
    }
    if (_appliedBionic != s.bionic) {
      _appliedBionic = s.bionic;
      js('window.__llmSetBionic(${s.bionic})');
    }
    if (_appliedRuler != s.readingRuler) {
      _appliedRuler = s.readingRuler;
      js('window.__llmSetRuler(${s.readingRuler}, ${s.rulerFraction})');
    }
    if (_appliedParaFocus != s.paragraphFocus) {
      _appliedParaFocus = s.paragraphFocus;
      js('if (window.__llmSetParaFocus) window.__llmSetParaFocus(${s.paragraphFocus})');
    }
    if (force && pacerOpen && pacerRunning) {
      js('if (window.__llmSetPacer) window.__llmSetPacer(true, $pacerWpm)');
    }
  }

  void openPacer() {
    if (pacerOpen) {
      closePacer();
      return;
    }
    final saved = app.settings.state.pacerWpm;
    if (saved > 0) {
      pacerWpm = saved.clamp(80, 600);
      pacerFromTracker = false;
    } else if (app.tracker.hasSpeedData) {
      pacerWpm = ((app.tracker.wordsPerMinute / 10).round() * 10).clamp(100, 500);
      pacerFromTracker = true;
    } else {
      pacerWpm = 220;
      pacerFromTracker = false;
    }
    pacerOpen = true;
    pacerRunning = true;
    js('if (window.__llmSetPacer) window.__llmSetPacer(true, $pacerWpm)');
    notifyListeners();
  }

  void togglePacerPlay() {
    if (!pacerOpen) return;
    pacerRunning = !pacerRunning;
    js('if (window.__llmSetPacer) window.__llmSetPacer($pacerRunning, $pacerWpm)');
    notifyListeners();
  }

  void adjustPacerWpm(int delta) {
    pacerWpm = (pacerWpm + delta).clamp(80, 600);
    pacerFromTracker = false;
    app.settings.update((s) => s.copyWith(pacerWpm: pacerWpm));
    js('if (window.__llmSetPacer) window.__llmSetPacer($pacerRunning, $pacerWpm)');
    notifyListeners();
  }

  void closePacer() {
    pacerOpen = false;
    pacerRunning = false;
    js('if (window.__llmSetPacer) window.__llmSetPacer(false, $pacerWpm)');
    notifyListeners();
  }

  void stepParagraph(int dir) => js('if (window.__llmParaStep) window.__llmParaStep($dir)');

  void _handleJs(Map<String, dynamic> m) {
    switch (m['type']) {
      case 'scroll':
        if (!_restored || m['f'] == null) return;
        scrollFraction = (m['f'] as num).toDouble();
        _saveProgress();
        _maybeAutoGloss();
      case 'selection':
        final has = m['has'] == true;
        app.tracker.touch();
        if (has != hasSelection) {
          hasSelection = has;
          notifyListeners();
        }
      case 'page':
        if (m['cur'] != null && m['total'] != null) {
          pageCur = (m['cur'] as num).toInt();
          pageTotal = (m['total'] as num).toInt();
          notifyListeners();
        }
        if (!_restored || m['f'] == null) return;
        scrollFraction = (m['f'] as num).toDouble();
        _saveProgress();
      case 'ruler':
        final f = (m['f'] as num?)?.toDouble() ?? -1;
        if (f > 0.05 && f < 0.95) app.settings.update((s) => s.copyWith(rulerFraction: f));
      case 'note':
        final href = m['href'] as String?;
        if (href != null && href.isNotEmpty) _openNote(href);
      case 'glossTap':
        glossTap = GlossTap('${m['word'] ?? ''}', '${m['gloss'] ?? ''}', '${m['paragraph'] ?? ''}');
        notifyListeners();
      case 'vocabTap':
        vocabHit = _vocabEntry('${m['id']}');
        vocabRevealed = false;
        notifyListeners();
      case 'vocabSeen':
        final e = _vocabEntry('${m['id']}');
        if (e != null) app.encounters.record(e.id, bookId, chapterIndex);
      case 'center':
        onCenterTap?.call();
      case 'hlTap':
        final h = app.highlights.byId('${m['id']}');
        if (h != null) setEditing(h);
      case 'copy':
        final txt = '${m['text'] ?? ''}';
        if (txt.isNotEmpty) {
          Clipboard.setData(ClipboardData(text: txt));
          showToast('Kod kopyalandı');
        }
      case 'codeAnalyze':
        final code = '${m['code'] ?? ''}';
        final ctx = '${m['context'] ?? ''}';
        if (code.isNotEmpty) analyzeCodeBlock(code, ctx);
      case 'codeConvert':
        final code = '${m['code'] ?? ''}';
        final ctx = '${m['context'] ?? ''}';
        if (code.isNotEmpty) {
          pendingCodeConvert = (code, ctx);
          notifyListeners();
        }
      case 'pacerEnd':
        if (pacerOpen && pacerRunning) {
          if (chapterIndex < pkg.spine.length - 1) {
            nextChapter();
          } else {
            pacerRunning = false;
            showToast('Kitap sonuna ulaşıldı');
            notifyListeners();
          }
        }
      case 'edge':
        if (m['dir'] == 'next') {
          nextChapter();
        } else if (chapterIndex > 0) {
          loadChapter(chapterIndex - 1, fraction: 1);
        }
    }
  }

  Timer? _snippetTimer;

  /// Konumdaki kısa metni (çakışma ekranı için) birkaç saniyede bir günceller.
  void _scheduleSnippet() {
    if (_snippetTimer?.isActive == true) return;
    _snippetTimer = Timer(const Duration(seconds: 4), () async {
      if (_disposed || !ready) return;
      final t = await evalString('window.__llmSnippet()');
      if (t != null && t.isNotEmpty && !_disposed) _lib.setSnippet(bookId, t);
    });
  }

  /// Çakışma ekranı için konum açıklamaları.
  PosInfo get localPos {
    final b = book;
    return PosInfo(where: chapterTitle(b.position.clamp(0, pkg.spine.length - 1)), progress: b.progress, whenIso: b.progressUpdatedAt, snippet: b.snippet);
  }

  PosInfo? get remotePos {
    final o = remoteOffer;
    if (o == null) return null;
    return PosInfo(where: chapterTitle(o.position.clamp(0, pkg.spine.length - 1)), progress: o.progress, whenIso: o.updatedAt, snippet: o.snippet, device: o.device);
  }

  void resolveConflict(ConflictChoice c) {
    switch (c) {
      case ConflictChoice.stay:
        keepLocalPosition();
      case ConflictChoice.jump:
        acceptRemote();
      case ConflictChoice.jumpAndBookmark:
        final b = book;
        app.bookmarks.add(Bookmark(
          bookID: b.id,
          bookTitle: b.title,
          snippet: b.snippet ?? '',
          chapter: chapterIndex,
          fraction: scrollFraction,
          location: '↩ ${chapterTitle(chapterIndex)}',
        ));
        acceptRemote();
    }
  }

  void _saveProgress() {
    _scheduleSnippet();
    final b = book;
    _lib.saveProgress(bookId, chapterIndex, scrollFraction);
    final nb = book;
    if (b.chapterWords != null) {
      if (_restored) {
        app.tracker.moved(nb.wordPosition);
      } else {
        app.tracker.jumped(nb.wordPosition);
      }
      _engagePosition(nb.wordPosition, jumped: !_restored);
    }
    if (_restored) {
      app.focus.onReadingProgress(bookID: bookId, chapterIndex: chapterIndex, atChapterEnd: atChapterEnd);
    }
  }

  // ---- Kitap kartları ----

  String? focusCardId;
  bool cardsOpen = false;

  /// Okunan kısımdan tüm kartları çıkarır/günceller. Kullanıcıya gösterilecek sonucu döner.
  Future<String?> updateBookCards() async {
    try {
      final ctx = await buildChatContext(250000);
      final (a, u) = await BookCardService.updateAll(app, book, ctx, chapter: chapterIndex);
      return a + u == 0 ? 'Yeni kart çıkmadı.' : '$a kart eklendi, $u kart güncellendi.';
    } catch (e) {
      return e is LLMException ? e.message : '$e';
    }
  }

  /// Seçili terim için kart oluşturur/günceller ve kart panelinde açar.
  Future<void> makeCardFromSelection() async {
    final sel = await currentSelection();
    if (sel == null) return;
    final term = sel.text.length > 60 ? sel.text.substring(0, 60) : sel.text;
    showToast('“$term” için kart hazırlanıyor…');
    try {
      final ctx = await buildChatContext(250000);
      final card = await BookCardService.forTerm(app, book, term, ctx, chapter: chapterIndex);
      focusCardId = card.id;
      cardsOpen = true;
      js('window.getSelection().removeAllRanges()');
      hasSelection = false;
      showToast('Kart kaydedildi: ${card.name}');
    } catch (e) {
      _alert(e is LLMException ? e.message : '$e');
    }
    notifyListeners();
  }

  void closeCards() {
    cardsOpen = false;
    focusCardId = null;
    notifyListeners();
  }

  // ---- Hız okuma (RSVP) ----

  bool rsvpOpen = false;

  /// Bölüm metni kelime kelime + okuma konumuna denk gelen başlangıç sırası.
  Future<(List<String>, int)> rsvpWords() async {
    final text = await _chapterText();
    final words = text.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    final start = (scrollFraction * words.length).floor().clamp(0, words.isEmpty ? 0 : words.length - 1);
    return (words, start);
  }

  /// Hız okuma bölüm sonuna gelince sonraki bölüme geçer; kitap bittiyse null.
  Future<List<String>?> rsvpNextChapter() async {
    if (chapterIndex >= pkg.spine.length - 1) return null;
    _speechLoading = true;
    _loadWaiter = Completer<void>();
    loadChapter(chapterIndex + 1);
    try {
      await _loadWaiter!.future.timeout(const Duration(seconds: 15));
    } catch (_) {
      _speechLoading = false;
      return null;
    }
    _speechLoading = false;
    await Future.delayed(const Duration(milliseconds: 300));
    final (w, _) = await rsvpWords();
    return w;
  }

  /// Hız okumada ilerleme: konumu kaydeder (okuma süresi/kelime sayacı da işler).
  void rsvpProgress(double fraction) {
    scrollFraction = fraction.clamp(0.0, 1.0);
    _saveProgress();
  }

  void openRsvp() {
    speech.stopIfActive();
    rsvpOpen = true;
    notifyListeners();
  }

  void closeRsvp(double fraction) {
    rsvpOpen = false;
    scrollFraction = fraction.clamp(0.0, 1.0);
    js('window.__llmGoFraction($scrollFraction)');
    _saveProgress();
    notifyListeners();
  }

  // ---- Sesli okuma ----

  Future<(List<SpeechUnit>, int)> _speechParagraphs() async {
    final o = await _evalJson('window.__llmSpeechParagraphs()');
    if (o == null) return (<SpeechUnit>[], 0);
    final list = [for (final p in (o['paras'] as List? ?? [])) SpeechUnit((p['id'] as num).toInt(), '${p['text']}')];
    return (list, (o['start'] as num?)?.toInt() ?? 0);
  }

  Future<bool> _speechAdvance() async {
    if (chapterIndex >= pkg.spine.length - 1) return false;
    _speechLoading = true;
    _loadWaiter = Completer<void>();
    loadChapter(chapterIndex + 1);
    try {
      await _loadWaiter!.future.timeout(const Duration(seconds: 15));
    } catch (_) {
      _speechLoading = false;
      return false;
    }
    _speechLoading = false;
    await Future.delayed(const Duration(milliseconds: 300));
    return true;
  }

  // ---- Bölümler ----

  void loadChapter(int index, {double fraction = 0, String? fragment}) {
    final idx = index.clamp(0, pkg.spine.length - 1);
    if (rangeAnchor != null && rangeAnchor!.chapter != idx) {
      rangeAnchor = null;
      showToast('Bölüm değişti, işaretleme iptal edildi');
    }
    chapterIndex = idx;
    _restoreFraction = fraction;
    scrollFraction = fraction;
    _pendingFragment = fragment;
    _restored = false;
    _lastCss = null;
    _lastMode = null;
    hasSelection = false;
    translationsHidden = false;
    glossesHidden = false;
    vocabHit = null;
    if (!_speechLoading) speech.stopIfActive();
    web.loadUrl(_chapterUrl(idx));
    _saveProgress();
    notifyListeners();
  }

  void openToc(TocEntry e) {
    _markReturnPoint();
    loadChapter(e.spineIndex, fragment: e.fragment);
  }

  void nextChapter() {
    if (chapterIndex < pkg.spine.length - 1) loadChapter(chapterIndex + 1);
  }

  void previousChapter() {
    if (chapterIndex > 0) loadChapter(chapterIndex - 1);
  }

  void turn(int dir) => js('window.__llmTurn($dir)');

  // ---- Dönüş noktası ----

  String get _returnKey => 'epub-$bookId';
  File get _returnFile => File(p.join(app.dir.path, 'return-points.json'));

  Future<ReturnPoint?> _loadReturn() async {
    final j = await JsonFile(_returnFile).read();
    if (j is! Map) return null;
    final raw = j[_returnKey];
    if (raw is! String) return null;
    final parts = raw.split(':');
    final c = int.tryParse(parts.firstOrNull ?? '');
    final f = double.tryParse(parts.length > 1 ? parts[1] : '') ?? 0;
    return (c != null && c >= 0 && c < pkg.spine.length) ? ReturnPoint(c, f) : null;
  }

  Future<void> _setReturn(ReturnPoint? r) async {
    returnPoint = r;
    notifyListeners();
    final j = await JsonFile(_returnFile).read();
    final map = j is Map ? Map<String, dynamic>.from(j) : <String, dynamic>{};
    if (r == null) {
      map.remove(_returnKey);
    } else {
      map[_returnKey] = '${r.chapter}:${r.fraction}';
    }
    await JsonFile(_returnFile).write(map);
  }

  /// İlk atlamada mevcut yeri saklar; arka arkaya atlamalarda en baştaki yer korunur.
  void jumpToChapter(int ch) {
    if (ch < 0 || ch >= pkg.spine.length) return;
    _markReturnPoint();
    loadChapter(ch);
  }

  void _markReturnPoint() {
    if (returnPoint == null) _setReturn(ReturnPoint(chapterIndex, scrollFraction));
  }

  void keepJump() => _setReturn(null);

  void returnFromJump() {
    final r = returnPoint;
    if (r == null) return;
    _setReturn(null);
    loadChapter(r.chapter, fraction: r.fraction);
  }

  String get returnLabel => returnPoint == null ? '' : chapterTitle(returnPoint!.chapter);

  // ---- Başka cihazdaki konum ----

  String get remoteLabel => remoteOffer == null ? '' : chapterTitle(remoteOffer!.position.clamp(0, pkg.spine.length - 1));

  void acceptRemote() {
    final o = remoteOffer;
    if (o == null) return;
    _lib.clearRemoteOffer(bookId);
    _markReturnPoint();
    loadChapter(o.position.clamp(0, pkg.spine.length - 1), fraction: o.scrollFraction);
  }

  void keepLocalPosition() => _lib.keepLocalProgress(bookId);

  void _computeResume() {
    final b = book;
    if (b.isUnread || b.progress >= 0.98) return;
    final t = IsoDate.tryParse(b.progressUpdatedAt);
    if (t == null) return;
    final d = DateTime.now().toUtc().difference(t).inDays;
    if (d < 3) return;
    resumeDays = d;
    _resumeTimer = Timer(const Duration(seconds: 20), () {
      resumeDays = null;
      notifyListeners();
    });
  }

  void askResume() {
    resumeDays = null;
    askBook(Prompts.resume);
  }

  void dismissResume() {
    resumeDays = null;
    notifyListeners();
  }

  void askBook(String prompt) {
    chat.pendingPrompt = prompt;
    openChat = true;
    notifyListeners();
  }

  void chatOpened() => openChat = false;

  // ---- Bildirimler ----

  void showToast(String? msg) {
    toast = msg;
    _toastTimer?.cancel();
    if (msg != null) {
      _toastTimer = Timer(const Duration(seconds: 2), () {
        toast = null;
        notifyListeners();
      });
    }
    notifyListeners();
  }

  void dismissAlert() {
    alertMessage = null;
    notifyListeners();
  }

  void _alert(String m) {
    alertMessage = m;
    notifyListeners();
  }

  // ---- Seçim işlemleri ----

  Future<SelectionInfo?> currentSelection() async {
    final o = await _evalJson('window.__llmSelection()');
    if (o == null) return null;
    final text = '${o['text'] ?? ''}', para = '${o['paragraph'] ?? ''}';
    return text.trim().isEmpty ? null : SelectionInfo(text, para);
  }

  LLMConfig _cfg(LLMTier t) {
    final (prov, model) = app.settings.state.config(t);
    return LLMConfig(prov, model);
  }

  Future<void> perform(SelectionAction action) async {
    if (action == SelectionAction.highlight || action == SelectionAction.note) {
      return _createHighlight(openNote: action == SelectionAction.note);
    }
    if (action == SelectionAction.range) return _handleRange();
    if (action == SelectionAction.known) return markSelectionKnown();
    if (action == SelectionAction.card) return makeCardFromSelection();
    final sel = await currentSelection();
    if (sel == null) return;
    final fast = _cfg(LLMTier.fast);
    final b = book;
    final short = sel.text.length > 40 ? '${sel.text.substring(0, 40)}…' : sel.text;
    switch (action) {
      case SelectionAction.explain:
      case SelectionAction.dictionary:
        ai.start(AIRequest(
          title: short,
          system: Prompts.assistantSystem,
          user: Prompts.explain(sel.text, sel.paragraph, b.title),
          config: fast,
          cacheKey: ResponseCache.key(['explain', fast.cacheID, sel.text, sel.paragraph]),
          vocab: VocabDraft.make(sel.text, sel.paragraph, b),
        ));
      case SelectionAction.grammar:
        final words = sel.text.trim().split(RegExp(r'\s+')).where((e) => e.isNotEmpty).length;
        final target = words >= 4 ? sel.text : sel.paragraph;
        ai.start(AIRequest(
          title: 'Cümle çözümü',
          system: Prompts.assistantSystem,
          user: Prompts.grammar(target, b.title),
          config: fast,
          cacheKey: ResponseCache.key(['grammar', fast.cacheID, target]),
        ));
      case SelectionAction.translateParagraph:
        _translateParagraphAI(sel.paragraph);
      case SelectionAction.xray:
        askBook(Prompts.xray(sel.text));
      case SelectionAction.critique:
        final smart = _cfg(LLMTier.smart);
        ai.start(AIRequest(
          title: 'Eleştirel okuma',
          system: Prompts.assistantSystem,
          user: Prompts.critique(sel.text, sel.paragraph, b.title),
          config: smart,
          cacheKey: ResponseCache.key(['critique', smart.cacheID, sel.text, sel.paragraph]),
        ));
      case SelectionAction.trace:
        final smart = _cfg(LLMTier.smart);
        ai.start(AIRequest(
          title: 'Örnekle izle',
          system: Prompts.technicalSystem,
          user: Prompts.trace(sel.text, sel.paragraph, b.title),
          config: smart,
          maxTokens: 2048,
          cacheKey: ResponseCache.key(['trace2', smart.cacheID, sel.text, sel.paragraph]),
        ));
      default:
        break;
    }
  }

  /// İçindekiler için bölüm teknik yoğunluğu (<pre>, <table>, <img>, <svg>, <math> sayısı).
  Future<void> ensureChapterDensity() async {
    if (_densityLoaded) return;
    _densityLoaded = true;
    final re = RegExp(r'<(?:pre|table|img|svg|math)\b', caseSensitive: false);
    final out = <int, int>{};
    for (var i = 0; i < pkg.spine.length; i++) {
      try {
        final html = await pkg.spine[i].file.readAsString();
        out[i] = re.allMatches(html).length;
      } catch (_) {}
    }
    if (_disposed) return;
    chapterDensity = out;
    notifyListeners();
  }

  /// Bölümdeki metni düz metin olarak döndürür (bölünmüş referans bölmesi ve önbellek için).
  Future<String> chapterPlainText(int index) async {
    if (index < 0 || index >= pkg.spine.length) return '';
    final cached = _chapterTexts[index];
    if (cached != null) return cached;
    try {
      final t = await HtmlText.extract(pkg.spine[index].file);
      _chapterTexts[index] = t;
      return t;
    } catch (_) {
      return '';
    }
  }

  void analyzeCodeBlock(String code, String context) {
    final smart = _cfg(LLMTier.smart);
    ai.start(AIRequest(
      title: 'Kod analizi',
      system: Prompts.technicalSystem,
      user: Prompts.codeAnalyze(code, context, book.title),
      config: smart,
      maxTokens: 2048,
      cacheKey: ResponseCache.key(['code2', smart.cacheID, code]),
    ));
  }

  void dismissCodeConvert() {
    pendingCodeConvert = null;
    notifyListeners();
  }

  void convertCodeBlock(String code, String context, String targetLang) {
    pendingCodeConvert = null;
    notifyListeners();
    final smart = _cfg(LLMTier.smart);
    ai.start(AIRequest(
      title: 'Kod dönüştürme ($targetLang)',
      system: Prompts.codeConvertSystem,
      user: Prompts.codeConvert(code, targetLang, context, book.title),
      config: smart,
      maxTokens: 2400,
      cacheKey: ResponseCache.key(['codeconv', smart.cacheID, targetLang, code]),
    ));
  }

  void _translateParagraphAI(String paragraph) {
    final fast = _cfg(LLMTier.fast);
    ai.start(AIRequest(
      title: 'Paragraf çevirisi',
      system: Prompts.translatorSystem,
      user: Prompts.translateParagraph(paragraph),
      config: fast,
      cacheKey: ResponseCache.key(['para', fast.cacheID, paragraph]),
    ));
  }

  // ---- Vurgular ----

  void _applyHighlightsToPage() {
    final list = app.highlights.forBook(bookId).where((h) => h.chapter == chapterIndex && h.start != null && h.end != null);
    if (list.isEmpty) return;
    final arr = [
      for (final h in list)
        {'id': h.id, 'start': h.start, 'end': h.end, 'color': h.color.name, 'note': h.note.isNotEmpty, 'style': h.effectiveStyle.name}
    ];
    js('window.__llmApplyAll(${jsonEncode(arr)})');
  }

  Future<void> _createHighlight({required bool openNote}) async {
    final o = await _evalJson('window.__llmSelectionRange()');
    if (o == null) return;
    final start = (o['start'] as num).toInt(), end = (o['end'] as num).toInt();
    final b = book;
    final h = Highlight(
      bookID: b.id,
      bookTitle: b.title,
      text: '${o['text']}',
      color: app.settings.state.highlightColor,
      chapter: chapterIndex,
      start: start,
      end: end,
      location: chapterTitle(chapterIndex),
    );
    app.highlights.add(h);
    js("window.__llmApplyHighlight(${jsString(h.id)}, $start, $end, ${jsString(h.color.name)}, false, 'highlight'); window.getSelection().removeAllRanges();");
    hasSelection = false;
    if (openNote) {
      editing = app.highlights.byId(h.id) ?? h;
      editingFocusNote = true;
    }
    notifyListeners();
  }

  void setEditing(Highlight? h, {bool focusNote = false}) {
    editing = h;
    editingFocusNote = focusNote;
    notifyListeners();
  }

  void saveHighlight(Highlight h) {
    app.highlights.update(h);
    app.settings.update((s) => s.copyWith(highlightColor: h.color));
    js('window.__llmStyleHighlight(${jsString(h.id)}, ${jsString(h.color.name)}, ${h.note.isNotEmpty}, ${jsString(h.effectiveStyle.name)})');
  }

  Future<String> makeFlashcard(Highlight h) => makeFlashcardFromHighlight(app, h);

  void deleteHighlight(Highlight h) {
    app.highlights.deleteIds([h.id]);
    js('window.__llmRemoveHighlight(${jsString(h.id)})');
  }

  /// Kitap bir vurguya atlayarak açılırken (günün vurgusu, vurgular listesi).
  void jumpAfterOpen(Highlight h) {
    final c = h.chapter;
    if (c == null) return;
    if (!book.isUnread) _markReturnPoint();
    _pendingHighlightID = h.id;
    loadChapter(c);
  }

  void goToHighlight(Highlight h) {
    final c = h.chapter;
    if (c == null) return;
    if (h.isInsight && c == chapterIndex) return;
    _markReturnPoint();
    if (c == chapterIndex) {
      js('window.__llmScrollToHighlight(${jsString(h.id)})');
    } else {
      _pendingHighlightID = h.id;
      loadChapter(c);
    }
  }

  // ---- Sayfalar arası işaretleme ----

  Future<void> _handleRange() async {
    final r = await _evalJson('window.__llmSelectionRange()');
    final start = (r?['start'] as num?)?.toInt() ?? -1, end = (r?['end'] as num?)?.toInt() ?? -1;
    if (r == null || start < 0 || end <= start) {
      showToast('Önce bir kelime ya da cümle seç');
      return;
    }
    js('window.getSelection().removeAllRanges()');
    hasSelection = false;
    final a = rangeAnchor;
    if (a != null && a.chapter == chapterIndex) {
      final s = math.min(a.start, start), e = math.max(a.end, end);
      rangeAnchor = null;
      js('window.__llmClearAnchor()');
      final text = await evalString('window.__llmOffsetsText($s, $e)') ?? '';
      if (text.isEmpty) {
        notifyListeners();
        return;
      }
      final b = book;
      final h = Highlight(
        bookID: b.id,
        bookTitle: b.title,
        text: text,
        color: app.settings.state.highlightColor,
        chapter: chapterIndex,
        start: s,
        end: e,
        location: chapterTitle(chapterIndex),
      );
      app.highlights.add(h);
      js("window.__llmApplyHighlight(${jsString(h.id)}, $s, $e, ${jsString(h.color.name)}, false, 'highlight')");
      showToast('Vurgu eklendi');
    } else {
      final t = '${r['text'] ?? ''}';
      rangeAnchor = RangeAnchor(chapterIndex, start, end, t.length > 40 ? t.substring(0, 40) : t);
      js('window.__llmMarkAnchor($start, $end)');
      notifyListeners();
    }
  }

  void cancelRange() {
    rangeAnchor = null;
    js('window.__llmClearAnchor()');
    notifyListeners();
  }

  // ---- Yer imleri ----

  Future<void> toggleBookmark() async {
    final b = book;
    final existing = app.bookmarks.forBook(b.id).where((x) => x.isNote != true && x.chapter == chapterIndex && ((x.fraction ?? 0) - scrollFraction).abs() < 0.012).firstOrNull;
    if (existing != null) {
      app.bookmarks.deleteIds([existing.id]);
      showToast('Yer imi kaldırıldı');
      return;
    }
    final snippet = await evalString('window.__llmSnippet()') ?? '';
    final loc = [chapterTitle(chapterIndex), if (b.pageText != null) b.pageText!].join(' · ');
    app.bookmarks.add(Bookmark(
      bookID: b.id,
      bookTitle: b.title,
      snippet: snippet.length > 110 ? snippet.substring(0, 110) : snippet,
      chapter: chapterIndex,
      fraction: scrollFraction,
      location: loc,
    ));
    showToast('Yer imi eklendi');
  }

  bool get hasBookmarkHere => app.bookmarks
      .forBook(bookId)
      .any((x) => x.isNote != true && x.chapter == chapterIndex && ((x.fraction ?? 0) - scrollFraction).abs() < 0.012);

  /// Sohbet yanıtını bulunduğun konuma not olarak yer imlerine kaydeder.
  void saveChatNote(String text) {
    final b = book;
    final clean = text.replaceAll('**', '');
    app.bookmarks.add(Bookmark(
      bookID: b.id,
      bookTitle: b.title,
      snippet: clean.length > 1500 ? clean.substring(0, 1500) : clean,
      chapter: chapterIndex,
      fraction: scrollFraction,
      location: '📌 ${chapterTitle(chapterIndex)}',
      isNote: true,
    ));
    showToast('Not kaydedildi');
  }

  void goToBookmark(Bookmark b) {
    final c = b.chapter;
    if (c == null) return;
    _markReturnPoint();
    loadChapter(c, fraction: b.fraction ?? 0);
  }

  // ---- Dipnotlar ----

  Future<void> _openNote(String href) async {
    final hashAt = href.indexOf('#');
    if (hashAt < 0) return;
    final path = href.substring(0, hashAt);
    String frag;
    try {
      frag = Uri.decodeComponent(href.substring(hashAt + 1));
    } catch (_) {
      frag = href.substring(hashAt + 1);
    }
    if (frag.isEmpty) return;
    var chapter = chapterIndex;
    if (path.isNotEmpty) {
      final base = pkg.spine[chapterIndex].file.parent.path;
      String decoded;
      try {
        decoded = Uri.decodeFull(path);
      } catch (_) {
        return;
      }
      final target = p.normalize(p.join(base, decoded));
      final i = pkg.spine.indexWhere((s) => p.normalize(s.file.path) == target);
      if (i < 0) return;
      chapter = i;
    }
    String? text;
    if (chapter == chapterIndex) {
      final o = await _evalJson('window.__llmNoteText(${jsString(frag)})');
      text = o?['text'] as String?;
    } else {
      try {
        text = HtmlText.elementText(frag, await pkg.spine[chapter].file.readAsString());
      } catch (_) {}
    }
    final t = SearchText.collapse(text ?? '');
    if (t.isEmpty || t.length > 1500) {
      goToFragment(chapter, frag);
    } else {
      footnote = FootnoteInfo(t, chapter, frag);
      notifyListeners();
    }
  }

  void goToFragment(int chapter, String fragment) {
    _markReturnPoint();
    if (chapter == chapterIndex) {
      js('window.__llmScrollToId(${jsString(fragment)})');
    } else {
      loadChapter(chapter, fragment: fragment);
    }
  }

  void dismissFootnote() {
    footnote = null;
    notifyListeners();
  }

  void showFootnoteInText(FootnoteInfo f) {
    dismissFootnote();
    goToFragment(f.chapter, f.fragment);
  }

  void translateFootnote(FootnoteInfo f) {
    dismissFootnote();
    Future.delayed(const Duration(milliseconds: 300), () => _translateParagraphAI(f.text));
  }

  // ---- Kitapta arama ----

  Future<List<FoldedText>> _ensureSearchTexts() async {
    final c = _searchTexts;
    if (c != null) return c;
    final out = <FoldedText>[];
    for (final s in pkg.spine) {
      out.add(FoldedText(SearchText.collapse(await HtmlText.extract(s.file))));
    }
    return _searchTexts = out;
  }

  void setSearchQuery(String q) {
    searchQuery = q;
    _searchTimer?.cancel();
    final clean = SearchText.collapse(q);
    if (clean.length < 2) {
      searchHits = [];
      searchMessage = null;
      searching = false;
      notifyListeners();
      return;
    }
    searching = true;
    searchMessage = null;
    notifyListeners();
    _searchTimer = Timer(const Duration(milliseconds: 350), () async {
      const limit = 200;
      final texts = await _ensureSearchTexts();
      final out = <SearchHit>[];
      for (var i = 0; i < texts.length && out.length < limit; i++) {
        for (final m in SearchText.matches(texts[i], clean, limit - out.length)) {
          out.add(SearchHit(chapterTitle(i), m.before, m.match, m.after, chapter: i, occurrence: m.occurrence));
        }
      }
      if (_disposed || searchQuery != q) return;
      searchHits = out;
      searching = false;
      searchMessage = out.isEmpty ? 'Sonuç yok' : (out.length >= limit ? 'İlk $limit sonuç gösteriliyor' : '${out.length} sonuç');
      notifyListeners();
    });
  }

  void openSearchHit(SearchHit hit) {
    final c = hit.chapter;
    if (c == null) return;
    _markReturnPoint();
    final q = SearchText.collapse(searchQuery);
    final before = hit.before.length > 25 ? hit.before.substring(hit.before.length - 25) : hit.before;
    if (c == chapterIndex) {
      js('window.__llmFindShow(${jsString(q)}, ${hit.occurrence ?? 0}, ${jsString(before)})');
    } else {
      _pendingFind = (q, hit.occurrence ?? 0, before);
      loadChapter(c);
    }
  }

  void clearFind() => js('window.__llmFindClear()');

  // ---- Çeviri, kelime ipuçları ----

  Future<List<_VisiblePara>> _visibleParas(bool forGloss) async {
    final s = await evalString('window.__llmVisibleParagraphs($forGloss)');
    if (s == null || s.isEmpty) return [];
    try {
      return [
        for (final o in (jsonDecode(s) as List)) _VisiblePara((o['id'] as num).toInt(), '${o['text']}'),
      ];
    } catch (_) {
      return [];
    }
  }

  List<List<_VisiblePara>> _batches(List<_VisiblePara> todo, int maxChars, int maxCount) {
    final batches = <List<_VisiblePara>>[];
    var cur = <_VisiblePara>[];
    var size = 0;
    for (final p in todo) {
      if (cur.isNotEmpty && (size + p.text.length > maxChars || cur.length >= maxCount)) {
        batches.add(cur);
        cur = [];
        size = 0;
      }
      cur.add(p);
      size += p.text.length;
    }
    if (cur.isNotEmpty) batches.add(cur);
    return batches;
  }

  Future<void> translateVisible() async {
    if (isTranslatingPage) return;
    isTranslatingPage = true;
    notifyListeners();
    final config = _cfg(LLMTier.fast);
    try {
      final paras = await _visibleParas(false);
      if (paras.isEmpty) {
        _alert('Ekranda çevrilecek yeni paragraf yok.');
        return;
      }
      final todo = <_VisiblePara>[];
      for (final p in paras) {
        final cached = app.cache.get(ResponseCache.key(['pg', config.cacheID, p.text]));
        if (cached != null) {
          _insertTranslation(p.id, cached);
        } else {
          todo.add(p);
        }
      }
      translationsHidden = false;
      js('window.__llmShow()');
      final textById = {for (final p in todo) p.id: p.text};
      String? firstError;
      final results = await Future.wait(_batches(todo, 3000, 10).map((batch) async {
        try {
          final out = await app.llm.complete(config,
              system: Prompts.translatorSystem, user: Prompts.translateBatch([for (final p in batch) (p.id, p.text)]), maxTokens: 4096);
          return (Prompts.parseBatch(out), null as String?);
        } catch (e) {
          return (<(int, String)>[], e is LLMException ? e.message : '$e');
        }
      }));
      for (final (pairs, err) in results) {
        firstError ??= err;
        for (final (id, tr) in pairs) {
          final orig = textById[id];
          if (orig != null) app.cache.set(ResponseCache.key(['pg', config.cacheID, orig]), tr);
          _insertTranslation(id, tr);
        }
      }
      if (firstError != null) _alert(firstError);
    } finally {
      isTranslatingPage = false;
      notifyListeners();
    }
  }

  void _insertTranslation(int id, String text) => js('window.__llmInsert($id, ${jsString(text)})');

  void toggleTranslations() {
    translationsHidden = !translationsHidden;
    js('window.__llmSetHidden($translationsHidden)');
    notifyListeners();
  }

  void clearTranslations() => js('window.__llmClear()');

  Future<void> glossVisible({bool silent = false}) async {
    if (isGlossing) return;
    isGlossing = true;
    notifyListeners();
    final config = _cfg(LLMTier.fast);
    final level = app.settings.state.glossLevel;
    final learn = app.settings.state.learnMode;
    final cefr = learn ? app.settings.state.learnLevel : null;
    try {
      final paras = await _visibleParas(true);
      if (paras.isEmpty) {
        if (!silent) _alert('Ekranda ipucu eklenecek yeni paragraf yok.');
        return;
      }
      final lang = await _bookLang(paras.first.text);
      final knownList = learn ? app.knownWords.items.where((k) => k.lang == lang).map((k) => k.word).toList().reversed.take(150).toList() : const <String>[];
      String gkey(String text) => ResponseCache.key(['gloss', config.cacheID, level.name, cefr ?? '', text]);
      final found = <(int, List<List<String>>)>[];
      final todo = <_VisiblePara>[];
      for (final p in paras) {
        final cached = app.cache.get(gkey(p.text));
        List<List<String>>? pairs;
        if (cached != null) {
          try {
            pairs = [for (final w in (jsonDecode(cached) as List)) [for (final x in (w as List)) '$x']];
          } catch (_) {}
        }
        if (pairs != null) {
          found.add((p.id, pairs));
        } else {
          todo.add(p);
        }
      }
      final textById = {for (final p in todo) p.id: p.text};
      String? firstError;
      final results = await Future.wait(_batches(todo, 3000, 8).map((batch) async {
        try {
          final out = await app.llm.complete(config,
              system: Prompts.assistantSystem, user: Prompts.glossBatch([for (final p in batch) (p.id, p.text)], level.perParagraph, level: cefr, known: knownList), maxTokens: 2048);
          return (Prompts.parseGloss(out), null as String?);
        } catch (e) {
          return (<(int, List<List<String>>)>[], e is LLMException ? e.message : '$e');
        }
      }));
      for (final (list, err) in results) {
        firstError ??= err;
        for (final (id, pairs) in list) {
          found.add((id, pairs));
          final src = textById[id];
          if (src != null) app.cache.set(gkey(src), jsonEncode(pairs));
        }
      }
      // Bilinen kelimelerin ipuçlarını eleme
      final shown = [
        for (final (id, pairs) in found) (id, [for (final pr in pairs) if (!(learn && app.knownWords.isKnown(lang, pr[0]))) pr]),
      ];
      if (shown.any((e) => e.$2.isNotEmpty)) {
        glossesHidden = false;
        js('window.__llmSetGlossHidden(false); window.__llmApplyGlossBatch(${jsonEncode([for (final (id, pairs) in shown) [id, pairs]])})');
      }
      if (firstError != null && !silent) _alert(firstError);
    } finally {
      isGlossing = false;
      notifyListeners();
    }
  }

  String? _lang;

  /// Kitabın dili (ilk metin örneğinden tespit edilir; emin olunamazsa İngilizce).
  Future<String> _bookLang(String sample) async {
    if (_lang != null) return _lang!;
    final d = LanguageDetect.detect(sample.length > 3000 ? sample.substring(0, 3000) : sample);
    return _lang = (d ?? TargetLanguage.en).code;
  }

  Timer? _autoGlossTimer;

  /// Dil öğrenme modunda, kaydırma durunca ekrandaki yeni paragraflara kendiliğinden ipucu ekler.
  void _maybeAutoGloss() {
    final s = app.settings.state;
    if (!s.learnMode || !s.learnAuto) return;
    _autoGlossTimer?.cancel();
    _autoGlossTimer = Timer(const Duration(milliseconds: 1500), () {
      if (!_disposed && !isGlossing) glossVisible(silent: true);
    });
  }

  /// Seçili kelimeleri "biliyorum" olarak işaretler ve sayfadaki ipuçlarını kaldırır.
  Future<void> markSelectionKnown() async {
    final sel = await currentSelection();
    if (sel == null) return;
    final words = RegExp(r"[\p{L}'’-]+", unicode: true).allMatches(sel.text).map((m) => m.group(0)!).toList();
    if (words.isEmpty || words.length > 6) {
      showToast('Bir kelime ya da kısa bir ifade seç');
      return;
    }
    final lang = await _bookLang(sel.paragraph);
    final n = app.knownWords.mark(lang, words);
    js('window.__llmUnGloss(${jsonEncode(words.map(KnownWordStore.normalize).toList())}); window.getSelection().removeAllRanges();');
    hasSelection = false;
    showToast(n > 0 ? '$n kelime bilinenlere eklendi' : 'Zaten biliniyor');
  }

  /// Ruby ipucuna dokunulunca: bilgi ver / deftere ekle seçeneği.
  GlossTap? glossTap;

  Future<void> knowGlossWord(GlossTap t) async {
    final lang = await _bookLang(t.paragraph.isEmpty ? t.word : t.paragraph);
    app.knownWords.mark(lang, [t.word]);
    js('window.__llmUnGloss(${jsonEncode([KnownWordStore.normalize(t.word)])})');
    glossTap = null;
    showToast('“${t.word}” bilinenlere eklendi');
  }

  void addGlossToVocab(GlossTap t) {
    final b = book;
    final d = VocabDraft.make(t.word, t.paragraph, b);
    glossTap = null;
    if (d == null) return;
    app.vocab.addWord(d, '**${t.word}** — ${t.gloss}');
    showToast('Kelime defterine eklendi');
  }

  void dismissGlossTap() {
    glossTap = null;
    notifyListeners();
  }

  // ---- Defterdeki kelimeler metinde ----

  final _recall = VocabRecall();
  Timer? _vocabTimer;

  /// Altı çizili bir defter kelimesine tıklanınca gösterilen kayıt.
  VocabEntry? vocabHit;
  bool vocabRevealed = false;

  VocabEntry? _vocabEntry(String id) => app.vocab.items.where((e) => e.id.toUpperCase() == id.toUpperCase()).firstOrNull;

  void _scheduleVocab() {
    _vocabTimer?.cancel();
    _vocabTimer = Timer(const Duration(milliseconds: 500), _applyVocab);
  }

  /// Liste değişmediyse betik sayfaya dokunmaz; bu yüzden sık çağrılabilir.
  Future<void> _applyVocab() async {
    if (!ready || _disposed) return;
    if (!app.settings.state.vocabRecall || app.vocab.items.isEmpty) {
      js("if (window.__llmVocSet) window.__llmVocSet('en', [])");
      return;
    }
    final chapter = chapterIndex;
    final sample = await evalString('window.__llmChapterText ? window.__llmChapterText().slice(0, 3000) : ""') ?? '';
    if (_disposed || chapter != chapterIndex) return;
    final lang = LanguageDetect.detect(sample)?.code;
    final words = _recall.wordsFor(app.vocab.items, bookId, lang);
    js('if (window.__llmVocSet) window.__llmVocSet(${jsString(lang ?? 'en')}, ${jsonEncode(words)})');
  }

  void revealVocab() {
    vocabRevealed = true;
    notifyListeners();
  }

  void dismissVocab() {
    vocabHit = null;
    notifyListeners();
  }

  /// Okurken verilen cevap, kelime defterindeki gerçek bir tekrar sayılır.
  void gradeVocab(bool remembered) {
    final e = vocabHit;
    if (e == null) return;
    final g = remembered ? ReviewGrade.good : ReviewGrade.again;
    final next = app.vocab.previewInterval(e, g);
    app.vocab.review(e.id, g);
    vocabHit = null;
    showToast('“${e.word}” · sonraki tekrar: $next');
  }

  void toggleGlosses() {
    glossesHidden = !glossesHidden;
    js('window.__llmSetGlossHidden($glossesHidden)');
    notifyListeners();
  }

  void clearGlosses() {
    glossesHidden = false;
    js('window.__llmClearGlosses()');
    notifyListeners();
  }

  // ---- Bölüm yapay zekâ araçları ----

  Future<String> _chapterText() async => await evalString('window.__llmChapterText()') ?? '';

  Future<void> generateInsights() async {
    if (isGeneratingInsights) return;
    isGeneratingInsights = true;
    notifyListeners();
    final config = _cfg(LLMTier.smart);
    final chapter = chapterIndex, name = chapterTitle(chapter);
    try {
      final text = await _chapterText();
      if (text.trim().length <= 300) {
        _alert('Bu bölümde içgörü için yeterli metin yok.');
        return;
      }
      final out = await app.llm.complete(config,
          system: Prompts.assistantSystem,
          user: Prompts.insights(text.length > 80000 ? text.substring(0, 80000) : text, book.title, name),
          maxTokens: 1200);
      final n = app.highlights.addInsights(Prompts.parseInsights(out), bookID: bookId, bookTitle: book.title, chapter: chapter, location: name);
      showToast(n > 0 ? '$n içgörü eklendi' : 'Yeni içgörü çıkmadı');
    } catch (e) {
      _alert(e is LLMException ? e.message : 'İçgörü üretilemedi.');
    } finally {
      isGeneratingInsights = false;
      notifyListeners();
    }
  }

  Future<void> prepareStudy() async {
    final text = await _chapterText();
    if (text.trim().length <= 300) {
      _alert('Bu bölümde çalışma seti için yeterli metin yok.');
      return;
    }
    final idx = chapterIndex, name = chapterTitle(idx);
    study = ChapterStudyModel(
      title: name,
      text: text,
      book: book,
      config: _cfg(LLMTier.smart),
      scopeKey: 'ch$idx',
      client: app.llm,
      cache: app.cache,
    )..insightTarget = InsightTarget(idx, null, name);
    notifyListeners();
  }

  void dismissStudy() {
    study = null;
    notifyListeners();
  }

  Future<void> prepareHardWords() async {
    final text = await _chapterText();
    if (text.trim().isEmpty) {
      _alert('Bu bölümde metin bulunamadı.');
      return;
    }
    final idx = chapterIndex, name = chapterTitle(idx);
    final learn = app.settings.state.learnMode;
    final lang = await _bookLang(text);
    hardWords = HardWordsModel(
      title: 'Zor kelimeler: $name',
      text: text,
      book: book,
      config: _cfg(LLMTier.smart),
      scopeKey: 'ch$idx${learn ? ':${app.settings.state.learnLevel}' : ''}',
      client: app.llm,
      cache: app.cache,
      level: learn ? app.settings.state.learnLevel : null,
      isKnown: (w) => app.knownWords.isKnown(lang, w),
      markKnown: (w) => app.knownWords.mark(lang, [w]),
    );
    notifyListeners();
  }

  void dismissHardWords() {
    hardWords = null;
    notifyListeners();
  }

  Future<void> summarizeChapter() async {
    final text = await _chapterText();
    if (text.trim().isEmpty) {
      _alert('Bu bölümde özetlenecek metin bulunamadı.');
      return;
    }
    final clipped = text.length > 90000 ? text.substring(0, 90000) : text;
    final idx = chapterIndex, name = chapterTitle(idx);
    final smart = _cfg(LLMTier.smart);
    ai.start(AIRequest(
      title: 'Özet: $name',
      system: Prompts.summarySystem,
      user: Prompts.summarize(clipped, name, book.title),
      config: smart,
      cacheKey: ResponseCache.key(['sum', smart.cacheID, book.id, '$idx']),
    ));
  }

  /// Okunan kısmın metni (önceki bölümler + bu bölümde görünür alana kadar) — sohbet ve ilişki haritası bağlamı.
  Future<BookContext> buildChatContext(int budget) async {
    final upto = chapterIndex;
    for (var i = 0; i < upto; i++) {
      _chapterTexts[i] ??= await HtmlText.extract(pkg.spine[i].file);
    }
    final sections = <(String, String)>[
      for (var i = 0; i < upto; i++) (chapterTitle(i), _chapterTexts[i] ?? ''),
      (chapterTitle(upto), await evalString('window.__llmTextUpToViewport()') ?? ''),
    ];
    var label = 'Bölüm ${upto + 1}/${pkg.spine.length}';
    if (app.settings.state.readingMode == ReadingMode.paged && pageTotal > 0) label += ', sayfa $pageCur';
    return BookContext.assemble(sections, budget, label);
  }

  // ---- Sıkılmadan okuma: zorlanma önerisi, bölüm öncesi sorular, ara soru, iyi bırakma yeri ----

  final EngagementMonitor _engage = EngagementMonitor();
  late final CheckpointCounter _checkpoint = CheckpointCounter(app.settings.state.checkpointWords);
  Timer? _engageTick, _struggleTimer, _preTimer;

  /// Gösterilen zorlanma önerisi (bant).
  StruggleKind? struggle;

  /// Bölüm başında "Bu bölüme başlarken" önerisi gösterilen bölüm.
  int? preChapterOffer;
  final Set<int> _preOffered = {};

  /// Okurken araya giren tek soruluk kart.
  CheckpointQuiz? checkpoint;

  /// Odak süresi biterken iyi bırakma yeri önerisi.
  StopHint? stopHint;
  int _stopHintRun = -1;

  void _startEngagement() {
    _engageTick = Timer.periodic(const Duration(seconds: 15), (_) {
      if (_disposed || !_restored || book.chapterWords == null) return;
      if (!app.tracker.isActive || _engageBusy) return;
      _recordEngagement(book.wordPosition);
    });
    app.focus.addListener(_onFocusChanged);
  }

  void _stopEngagement() {
    _engageTick?.cancel();
    _struggleTimer?.cancel();
    _preTimer?.cancel();
    app.focus.removeListener(_onFocusChanged);
  }

  /// Okur başka bir şeyle meşgulken (sesli okuma, hız okuma, pacer, yapay zekâ paneli) izleme yapılmaz.
  bool get _engageBusy => speech.isActive || rsvpOpen || pacerOpen || ai.isPresented || study != null || hasSelection;

  void _engagePosition(double pos, {required bool jumped}) {
    if (jumped) {
      _engage.jumped();
      _checkpoint.jumped(pos);
      return;
    }
    if (_engageBusy) {
      _checkpoint.jumped(pos);
      return;
    }
    _recordEngagement(pos);
    if (_checkpoint.record(pos) && app.settings.state.checkpointWords > 0 && checkpoint == null) _askCheckpoint();
  }

  void _recordEngagement(double pos) {
    if (!app.settings.state.struggleHints || struggle != null) return;
    final k = _engage.record(DateTime.now(), pos, app.tracker.wordsPerMinute);
    if (k == null) return;
    struggle = k;
    _struggleTimer?.cancel();
    _struggleTimer = Timer(const Duration(seconds: 30), () {
      struggle = null;
      notifyListeners();
    });
    notifyListeners();
  }

  String get struggleText => switch (struggle) {
        StruggleKind.skimming => 'Hızlı geçiyorsun, göz gezdiriyor gibisin.',
        StruggleKind.rereading => 'Bu kısma birkaç kez döndün, zor gibi.',
        StruggleKind.slow => 'Bu kısım ağır gidiyor gibi.',
        null => '',
      };

  void dismissStruggle() {
    struggle = null;
    _struggleTimer?.cancel();
    _engage.acknowledged(DateTime.now());
    notifyListeners();
  }

  /// Ekrandaki paragrafları sade bir dille yeniden anlatır.
  Future<void> simplifyVisible() async {
    dismissStruggle();
    final paras = await _visibleParas(false);
    final text = paras.map((p) => p.text).join('\n\n');
    if (text.trim().isEmpty) {
      _alert('Ekranda sadeleştirilecek metin bulunamadı.');
      return;
    }
    final fast = _cfg(LLMTier.fast);
    ai.start(AIRequest(
      title: 'Sade anlatım',
      system: Prompts.assistantSystem,
      user: Prompts.simplify(text.length > 12000 ? text.substring(0, 12000) : text, book.title),
      config: fast,
      cacheKey: ResponseCache.key(['simplify', fast.cacheID, text]),
    ));
  }

  Future<void> struggleSummarize() async {
    dismissStruggle();
    await summarizeChapter();
  }

  void struggleListen() {
    dismissStruggle();
    if (!speech.isActive) speech.start();
  }

  void _maybeOfferPreChapter() {
    final s = app.settings.state;
    final cw = book.chapterWords;
    if (!s.preChapterQuestions || cw == null || chapterIndex >= cw.length) return;
    if (_restoreFraction > 0.02 || cw[chapterIndex] < 600 || !_preOffered.add(chapterIndex)) return;
    preChapterOffer = chapterIndex;
    _preTimer?.cancel();
    _preTimer = Timer(const Duration(seconds: 25), () {
      preChapterOffer = null;
      notifyListeners();
    });
    notifyListeners();
  }

  void dismissPreChapter() {
    preChapterOffer = null;
    _preTimer?.cancel();
    notifyListeners();
  }

  Future<void> showPreChapter() async {
    dismissPreChapter();
    final text = await _chapterText();
    if (text.trim().length < 300) {
      _alert('Bu bölümde soru hazırlamak için yeterli metin yok.');
      return;
    }
    final idx = chapterIndex, name = chapterTitle(idx);
    final fast = _cfg(LLMTier.fast);
    ai.start(AIRequest(
      title: 'Bu bölüme başlarken',
      system: Prompts.assistantSystem,
      user: Prompts.preChapter(text.length > 60000 ? text.substring(0, 60000) : text, name, book.title),
      config: fast,
      cacheKey: ResponseCache.key(['prech', fast.cacheID, book.id, '$idx']),
    ));
  }

  Future<void> _askCheckpoint() async {
    final upto = await evalString('window.__llmTextUpToViewport()') ?? '';
    final maxChars = (_checkpoint.every * 7).clamp(2000, 12000);
    final passage = upto.length > maxChars ? upto.substring(upto.length - maxChars) : upto;
    if (passage.trim().length < 400 || _disposed) return;
    final q = CheckpointQuiz(passage);
    checkpoint = q;
    notifyListeners();
    try {
      final out = await app.llm.complete(_cfg(LLMTier.fast), system: Prompts.assistantSystem, user: Prompts.checkpoint(passage, book.title), maxTokens: 400);
      final card = Prompts.parseFlashcard(out);
      if (card == null) throw const FormatException('Soru üretilemedi.');
      q.question = card.$1;
      q.answer = card.$2;
    } catch (e) {
      // Sessizce vazgeç: ara soru okumayı bölmemeli.
      if (identical(checkpoint, q)) checkpoint = null;
      debugPrint('checkpoint: $e');
    }
    q.loading = false;
    if (!_disposed) notifyListeners();
  }

  void revealCheckpoint() {
    checkpoint?.revealed = true;
    notifyListeners();
  }

  void dismissCheckpoint() {
    checkpoint = null;
    notifyListeners();
  }

  void addCheckpointCard() {
    final q = checkpoint;
    if (q == null || q.question == null || q.answer == null) return;
    final quote = q.passage.length > 300 ? '…${q.passage.substring(q.passage.length - 300)}' : q.passage;
    final ok = app.vocab.addCard(q.question!, q.answer!, quote, book.id, book.title);
    checkpoint = null;
    showToast(ok ? 'Tekrar kartı eklendi' : 'Bu kart zaten ekli');
  }

  void _onFocusChanged() {
    final f = app.focus;
    if (stopHint != null && f.phase != FocusPhase.focus) {
      stopHint = null;
      notifyListeners();
    }
    if (!app.settings.state.stopHints || !_restored || _disposed) return;
    if (f.phase != FocusPhase.focus || f.paused || f.goalKind != FocusGoalKind.timed) return;
    if (app.tracker.currentBook != bookId.toUpperCase()) return;
    final left = f.remaining.inSeconds;
    if (left > 120 || left <= 5 || _stopHintRun == f.runId) return;
    _stopHintRun = f.runId;
    _computeStopHint(left);
  }

  Future<void> _computeStopHint(int remaining) async {
    if (book.chapterWords == null) return;
    final s = await evalString('window.__llmNextBreak ? window.__llmNextBreak() : null');
    double? breakWords;
    if (s != null) {
      try {
        breakWords = ((jsonDecode(s) as Map<String, dynamic>)['words'] as num?)?.toDouble();
      } catch (_) {}
    }
    final t = app.tracker;
    stopHint = planStop(
      breakSeconds: breakWords == null ? null : t.secondsToRead(breakWords),
      chapterSeconds: t.secondsToRead(chapterWordsLeft),
      remainingSeconds: remaining,
    );
    if (!_disposed) notifyListeners();
  }

  String get stopHintText {
    final h = stopHint;
    if (h == null) return '';
    final where = h.isChapterEnd ? 'Bölüm sonuna' : 'Sonraki sahne arasına';
    final d = durationText(h.seconds);
    return switch (h.advice) {
      StopAdvice.withinTime => 'Odak süresi bitiyor · $where ~$d: orada bırakmak iyi olur.',
      StopAdvice.extend => 'Odak süresi bitiyor · $where ~$d var.',
      StopAdvice.far => 'Odak süresi bitiyor · doğal bir ara yakında değil (~$d).',
    };
  }

  void extendFocusToBreak() {
    final h = stopHint;
    stopHint = null;
    if (h != null) app.focus.extend(h.extendMinutes);
    notifyListeners();
  }

  Future<void> stopHintBookmark() async {
    stopHint = null;
    if (!hasBookmarkHere) await toggleBookmark();
    notifyListeners();
  }

  void dismissStopHint() {
    stopHint = null;
    notifyListeners();
  }

  // ---- İlerleme bilgileri ----

  bool get atChapterEnd {
    if (app.settings.state.readingMode == ReadingMode.paged) return pageTotal > 1 && pageCur >= pageTotal;
    final b = book;
    return b.scrollFraction >= 0.96 && !b.isUnread;
  }

  bool get isBookEnd => chapterIndex >= pkg.spine.length - 1 && atChapterEnd;

  double get chapterWordsLeft {
    final w = book.chapterWords;
    if (w == null || chapterIndex >= w.length) return 0;
    return w[chapterIndex] * (1 - book.scrollFraction);
  }

  double get bookWordsLeft => math.max(0, book.totalWords - book.wordPosition);

  @override
  void dispose() {
    _disposed = true;
    _toastTimer?.cancel();
    _autoGlossTimer?.cancel();
    _vocabTimer?.cancel();
    if (ready) app.vocab.removeListener(_scheduleVocab);
    _snippetTimer?.cancel();
    _resumeTimer?.cancel();
    _searchTimer?.cancel();
    if (ready) _stopEngagement();
    app.settings.removeListener(_onSettings);
    if (ready) app.settings.removeListener(speech.settingsChanged);
    _lib.removeListener(_onLibrary);
    app.tracker.end();
    if (ready) _saveProgress();
    speech.dispose();
    ai.dispose();
    if (ready) chat.dispose();
    if (ready) web.dispose();
    super.dispose();
  }
}
