import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:webview_cef/webview_cef.dart';

import '../../ai/prompts.dart';
import '../../app/app_state.dart';
import '../../model/engagement.dart';
import '../../model/enums.dart';
import '../../model/reading_tracker.dart';
import '../../model/settings.dart';
import '../../model/vocab.dart';
import '../../model/vocab_recall.dart';
import '../../reader/epub_reader_model.dart';
import '../ai/ai_panel.dart';
import '../ai/chat_view.dart';
import '../ai/study_views.dart';
import '../shared/book_cards_panel.dart';
import '../shared/book_dialogs.dart';
import '../shared/book_tools.dart';
import '../../model/focus.dart';
import '../shared/focus_ui.dart';
import 'rsvp_overlay.dart';
import '../shared/markdown_text.dart';
import '../shared/position_conflict.dart';
import '../shared/pronounce.dart';
import '../shared/speech_bar.dart';
import 'reader_panels.dart';

enum SidePanel { none, ai, chat, study, hardWords, contents, search, settings, relation, cards }

class ReaderPage extends StatefulWidget {
  final String bookId;
  final String? jumpToHighlightId;
  const ReaderPage({super.key, required this.bookId, this.jumpToHighlightId});

  @override
  State<ReaderPage> createState() => _ReaderPageState();
}

class _ReaderPageState extends State<ReaderPage> {
  late final EpubReaderModel model = EpubReaderModel(context.read<AppState>(), widget.bookId);
  SidePanel panel = SidePanel.none;
  bool _routeCurrent = true;
  bool _paragraphFocus = false;
  bool _splitRefOpen = false;
  int _splitRefChapter = 0;
  String _splitRefText = '';
  bool _splitRefLoading = false;

  Future<void> _loadSplitRef(int ch) async {
    final idx = ch.clamp(0, model.pkg.spine.length - 1);
    setState(() {
      _splitRefChapter = idx;
      _splitRefLoading = true;
    });
    final txt = await model.chapterPlainText(idx);
    if (!mounted) return;
    setState(() {
      _splitRefText = txt;
      _splitRefLoading = false;
    });
  }

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_onHardwareKey);
    model.addListener(_onModel);
    model.init().then((_) {
      final id = widget.jumpToHighlightId;
      final h = id == null || !mounted ? null : model.app.highlights.byId(id);
      if (h != null) model.jumpAfterOpen(h);
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _routeCurrent = ModalRoute.of(context)?.isCurrent ?? true;
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onHardwareKey);
    model.removeListener(_onModel);
    model.dispose();
    super.dispose();
  }

  bool _isEditingText() {
    final ctx = FocusManager.instance.primaryFocus?.context;
    if (ctx == null) return false;
    return ctx.widget is EditableText || ctx.findAncestorWidgetOfExactType<EditableText>() != null;
  }

  bool _onHardwareKey(KeyEvent e) {
    if (!mounted || !model.ready || e is KeyUpEvent) return false;
    if (!_routeCurrent || model.editing != null || model.rsvpOpen) return false;
    if (_isEditingText()) return false;
    final ctrl = HardwareKeyboard.instance.isControlPressed || HardwareKeyboard.instance.isMetaPressed;
    final alt = HardwareKeyboard.instance.isAltPressed;
    final k = e.logicalKey;
    if (ctrl && !alt && k == LogicalKeyboardKey.keyC && model.hasSelection) {
      model.evalString('window.getSelection().toString()').then((t) {
        if (t != null && t.isNotEmpty) Clipboard.setData(ClipboardData(text: t));
      });
      return true;
    }
    if (ctrl || alt) return false;
    if (k == LogicalKeyboardKey.arrowRight ||
        k == LogicalKeyboardKey.pageDown ||
        (k == LogicalKeyboardKey.space && !HardwareKeyboard.instance.isShiftPressed)) {
      model.js('window.__llmTurn(1)');
      return true;
    }
    if (k == LogicalKeyboardKey.arrowLeft ||
        k == LogicalKeyboardKey.pageUp ||
        (k == LogicalKeyboardKey.space && HardwareKeyboard.instance.isShiftPressed)) {
      model.js('window.__llmTurn(-1)');
      return true;
    }
    if (_paragraphFocus && k == LogicalKeyboardKey.arrowDown) {
      model.stepParagraph(1);
      return true;
    }
    if (_paragraphFocus && k == LogicalKeyboardKey.arrowUp) {
      model.stepParagraph(-1);
      return true;
    }
    return false;
  }

  SidePanel? _autoOpened;
  String? _conflictShownFor;

  Future<void> _showConflict() async {
    final r = model.remotePos;
    if (r == null) return;
    final c = await showPositionConflict(context, local: model.localPos, remote: r);
    if (c != null) model.resolveConflict(c);
  }

  void _onModel() {
    if (!mounted) return;
    // Yapay zekâ yanıtı, çalışma seti vb. geldiğinde ilgili paneli aç.
    if (model.ready) {
      if (model.ai.isPresented && panel != SidePanel.ai && _autoOpened != SidePanel.ai) {
        _autoOpened = SidePanel.ai;
        setState(() => panel = SidePanel.ai);
      } else if (!model.ai.isPresented) {
        _autoOpened = null;
        if (panel == SidePanel.ai) setState(() => panel = SidePanel.none);
      }
      if (model.cardsOpen && panel != SidePanel.cards) setState(() => panel = SidePanel.cards);
      if (model.openChat) {
        model.chatOpened();
        setState(() => panel = SidePanel.chat);
      }
      if (model.study != null && panel != SidePanel.study) setState(() => panel = SidePanel.study);
      if (model.hardWords != null && panel != SidePanel.hardWords) setState(() => panel = SidePanel.hardWords);
    }
    final offer = model.ready ? model.remoteOffer : null;
    if (offer != null && _conflictShownFor != offer.updatedAt) {
      _conflictShownFor = offer.updatedAt;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _showConflict();
      });
    }
    final a = model.alertMessage;
    if (a != null) {
      model.dismissAlert();
      showDialog<void>(context: context, builder: (c) => AlertDialog(content: Text(a), actions: [TextButton(onPressed: () => Navigator.pop(c), child: const Text('Tamam'))]));
    }
    setState(() {});
  }

  void _toggle(SidePanel p) => setState(() {
        if (panel == p) {
          panel = SidePanel.none;
        } else {
          panel = p;
        }
      });

  void _closePanel() {
    if (panel == SidePanel.ai) model.ai.dismiss();
    if (panel == SidePanel.study) model.dismissStudy();
    if (panel == SidePanel.hardWords) model.dismissHardWords();
    setState(() => panel = SidePanel.none);
  }

  @override
  Widget build(BuildContext context) {
    final rs = context.watch<ReaderSettings>();
    final theme = rs.state.theme;
    final chromeBrightness = theme.isDark ? Brightness.dark : Brightness.light;
    return Theme(
      data: Theme.of(context).copyWith(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.deepOrange, brightness: chromeBrightness, surface: theme.bg),
        scaffoldBackgroundColor: theme.bg,
      ),
      child: Builder(builder: (context) => _scaffold(context, rs, theme)),
    );
  }

  Widget _scaffold(BuildContext context, ReaderSettings rs, ReaderTheme theme) {
    _paragraphFocus = rs.state.paragraphFocus;
    if (model.loadError != null) {
      return Scaffold(appBar: AppBar(), body: Center(child: Text(model.loadError!)));
    }
    if (!model.ready) {
      return Scaffold(appBar: AppBar(), body: const Center(child: CircularProgressIndicator()));
    }
    final book = model.book;
    final focusing = context.watch<FocusController>().phase == FocusPhase.focus;
    final width = MediaQuery.sizeOf(context).width;
    final panelWidth = math.min(460.0, width * 0.45);
    return Scaffold(
      backgroundColor: theme.bg,
      appBar: focusing
          ? AppBar(
              backgroundColor: theme.bg,
              foregroundColor: theme.text,
              elevation: 0,
              title: Text(model.chapterTitle(model.chapterIndex), style: const TextStyle(fontSize: 14), overflow: TextOverflow.ellipsis),
        actions: [
          FocusButton(
            bookID: model.bookId,
            chapterIndex: model.chapterIndex,
            chapterEstimate: model.book.chapterWords != null ? durationText(context.read<ReadingTracker>().secondsToRead(model.chapterWordsLeft)) : null,
          ),
          const SizedBox(width: 8),
        ],
            )
          : AppBar(
        backgroundColor: theme.bg,
        foregroundColor: theme.text,
        elevation: 0,
        titleSpacing: 0,
        title: Text(model.chapterTitle(model.chapterIndex), style: const TextStyle(fontSize: 15), overflow: TextOverflow.ellipsis),
        actions: [
          IconButton(
            tooltip: model.hasBookmarkHere ? 'Yer imini kaldır' : 'Yer imi ekle',
            icon: Icon(model.hasBookmarkHere ? Icons.bookmark : Icons.bookmark_outline),
            onPressed: model.toggleBookmark,
          ),
          IconButton(tooltip: 'İçindekiler, yer imleri, vurgular', icon: const Icon(Icons.list), onPressed: () => _toggle(SidePanel.contents)),
          IconButton(
            tooltip: _splitRefOpen ? 'Referans bölmesini kapat' : 'Referans bölmesi (bölünmüş görünüm)',
            icon: Icon(_splitRefOpen ? Icons.vertical_split : Icons.vertical_split_outlined),
            onPressed: () {
              final next = !_splitRefOpen;
              setState(() => _splitRefOpen = next);
              if (next) _loadSplitRef(model.chapterIndex);
            },
          ),
          IconButton(tooltip: 'Kitapta ara', icon: const Icon(Icons.search), onPressed: () => _toggle(SidePanel.search)),
          IconButton(
            tooltip: 'Ekranı çevir',
            icon: model.isTranslatingPage ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.translate),
            onPressed: model.isTranslatingPage ? null : model.translateVisible,
          ),
          IconButton(
            tooltip: model.translationsHidden ? 'Çevirileri göster' : 'Çevirileri gizle',
            icon: Icon(model.translationsHidden ? Icons.visibility_off : Icons.visibility_outlined),
            onPressed: model.toggleTranslations,
          ),
          FocusButton(
            bookID: model.bookId,
            chapterIndex: model.chapterIndex,
            chapterEstimate: model.book.chapterWords != null ? durationText(context.read<ReadingTracker>().secondsToRead(model.chapterWordsLeft)) : null,
          ),
          IconButton(
            tooltip: model.pacerOpen ? 'Akıllı pacerı kapat' : 'Akıllı pacer (otomatik akış)',
            icon: Icon(model.pacerOpen ? Icons.slow_motion_video : Icons.play_circle_outline),
            onPressed: model.openPacer,
          ),
          IconButton(tooltip: 'Hız okuma', icon: const Icon(Icons.bolt_outlined), onPressed: model.openRsvp),
          IconButton(
            tooltip: model.speech.isActive ? 'Sesli okumayı durdur' : 'Sesli oku',
            icon: Icon(model.speech.isActive ? Icons.headset_off_outlined : Icons.headphones_outlined),
            onPressed: model.speech.isActive ? model.speech.stop : model.speech.start,
          ),
          IconButton(tooltip: 'Kitapla sohbet', icon: const Icon(Icons.chat_bubble_outline), onPressed: () => _toggle(SidePanel.chat)),
          _aiMenu(),
          IconButton(tooltip: 'Görünüm', icon: const Icon(Icons.text_fields), onPressed: () => _toggle(SidePanel.settings)),
        ],
      ),
      body: Stack(children: [
        Row(children: [
        Expanded(
          child: Stack(children: [
            Positioned.fill(child: WebView(model.web)),
            if (model.rsvpOpen) Positioned.fill(child: RsvpOverlay(model: model)),
            Positioned(top: 8, left: 0, right: 0, child: Center(child: _selectionBar())),
            if (model.atChapterEnd && !model.hasSelection && !model.rsvpOpen && model.study == null)
              Positioned(
                bottom: 24,
                left: 0,
                right: 0,
                child: Center(
                  child: Wrap(spacing: 10, alignment: WrapAlignment.center, children: [
                    Material(
                      elevation: 6,
                      shape: const StadiumBorder(),
                      color: Theme.of(context).colorScheme.surfaceContainerHigh,
                      child: InkWell(
                        customBorder: const StadiumBorder(),
                        onTap: () {
                          final cw = model.book.chapterWords;
                          final nextEst = (cw != null && model.chapterIndex + 1 < cw.length)
                              ? durationText(context.read<ReadingTracker>().secondsToRead(cw[model.chapterIndex + 1].toDouble()))
                              : null;
                          showDialog<void>(
                            context: context,
                            builder: (_) => ChapterJournalDialog(
                              bookId: model.bookId,
                              chapter: model.chapterIndex,
                              chapterTitle: model.chapterTitle(model.chapterIndex),
                              nextEstimate: nextEst,
                            ),
                          );
                        },
                        child: const Padding(
                          padding: EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            Icon(Icons.edit_note, size: 18),
                            SizedBox(width: 6),
                            Text('Bölüm notu', style: TextStyle(fontWeight: FontWeight.w600)),
                          ]),
                        ),
                      ),
                    ),
                    Material(
                      elevation: 6,
                      shape: const StadiumBorder(),
                      color: Theme.of(context).colorScheme.secondaryContainer,
                      child: InkWell(
                        customBorder: const StadiumBorder(),
                        onTap: () => model.isBookEnd
                            ? showDialog<void>(context: context, builder: (_) => BookWrapUpDialog(book: model.book))
                            : model.prepareStudy(),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            Icon(model.isBookEnd ? Icons.celebration : Icons.school, size: 18),
                            const SizedBox(width: 8),
                            Text(model.isBookEnd ? 'Kitabı bitirdin: karneni gör' : 'Bölümü pekiştir', style: const TextStyle(fontWeight: FontWeight.w600)),
                          ]),
                        ),
                      ),
                    ),
                  ]),
                ),
              ),
            Positioned(left: 12, right: 12, bottom: 8, child: Column(mainAxisSize: MainAxisSize.min, children: [if (model.pacerOpen) _pacerBar(), SpeechBar(speech: model.speech), ..._banners()])),
            if (model.toast != null)
              Positioned(
                bottom: 70,
                left: 0,
                right: 0,
                child: Center(child: Material(color: Colors.black87, borderRadius: BorderRadius.circular(20), child: Padding(padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8), child: Text(model.toast!, style: const TextStyle(color: Colors.white))))),
              ),
            if (model.checkpoint != null && !model.rsvpOpen && model.glossTap == null && model.vocabHit == null)
              Positioned(right: 16, bottom: 70, child: _checkpointCard(model.checkpoint!)),
            if (model.glossTap != null) Positioned(left: 24, right: 24, bottom: 70, child: Center(child: _glossCard(model.glossTap!))),
            if (model.vocabHit != null) Positioned(left: 24, right: 24, bottom: 70, child: Center(child: _vocabCard(model.vocabHit!))),
            if (model.pendingCodeConvert != null)
              Positioned(
                left: 24,
                right: 24,
                bottom: 70,
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 440),
                    child: Material(
                      elevation: 10,
                      borderRadius: BorderRadius.circular(14),
                      color: Theme.of(context).colorScheme.surfaceContainerHigh,
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Row(children: [
                            const Icon(Icons.code, size: 18),
                            const SizedBox(width: 8),
                            const Expanded(child: Text('Kodu hangi dile dönüştürelim?', style: TextStyle(fontWeight: FontWeight.w600))),
                            IconButton(visualDensity: VisualDensity.compact, icon: const Icon(Icons.close, size: 18), onPressed: model.dismissCodeConvert),
                          ]),
                          const SizedBox(height: 8),
                          Wrap(spacing: 8, runSpacing: 6, children: [
                            for (final lang in const ['Python / PyTorch', 'Rust', 'C++ (Modern C++20)', 'Go', 'TypeScript'])
                              ActionChip(
                                label: Text(lang),
                                onPressed: () {
                                  final req = model.pendingCodeConvert!;
                                  model.convertCodeBlock(req.$1, req.$2, lang);
                                },
                              ),
                          ]),
                        ]),
                      ),
                    ),
                  ),
                ),
              ),
            if (model.footnote != null) Positioned(left: 24, right: 24, bottom: 60, child: Center(child: _footnoteCard(model.footnote!))),
          ]),
        ),
        if (_splitRefOpen && !focusing) ...[
          const VerticalDivider(width: 1),
          SizedBox(width: math.min(480.0, width * 0.42), child: _splitRefPane(theme)),
        ],
        if (panel != SidePanel.none && !focusing) ...[
          const VerticalDivider(width: 1),
          SizedBox(width: panelWidth, child: _panelBody()),
        ],
      ]),
        if (rs.state.warmth > 0.001)
          Positioned.fill(
            child: IgnorePointer(
              child: Container(
                color: const Color(0xFFFF9E40).withValues(alpha: (0.06 + rs.state.warmth * 0.24).clamp(0.0, 0.35)),
              ),
            ),
          ),
      ]),
      bottomNavigationBar: focusing
          ? _zenProgressBar(book, theme)
          : (rs.state.hideProgress ? _zenProgressBar(book, theme) : _bottomBar(book, theme)),
      // Vurgu düzenleyici
      floatingActionButton: null,
    ).wrapEditor(model, context);
  }

  Widget _aiMenu() => PopupMenuButton<String>(
        tooltip: 'Yapay zekâ araçları',
        icon: const Icon(Icons.auto_awesome),
        onSelected: (v) async {
          switch (v) {
            case 'summary':
              await model.summarizeChapter();
            case 'study':
              await model.prepareStudy();
            case 'hard':
              await model.prepareHardWords();
            case 'insights':
              await model.generateInsights();
            case 'learn':
              model.app.settings.update((x) => x.copyWith(learnMode: !x.learnMode));
            case 'gloss':
              await model.glossVisible();
            case 'glossToggle':
              model.toggleGlosses();
            case 'glossClear':
              model.clearGlosses();
            case 'clearTr':
              model.clearTranslations();
            case 'relation':
              setState(() => panel = SidePanel.relation);
            case 'cards':
              setState(() => panel = SidePanel.cards);
            case 'recap':
              model.askBook(Prompts.recap);
            case 'cast':
              model.askBook(Prompts.cast);
          }
        },
        itemBuilder: (_) => [
          const PopupMenuItem(value: 'summary', child: Text('Bölümü özetle')),
          const PopupMenuItem(value: 'study', child: Text('Bölümü pekiştir (quiz, kavramlar)')),
          const PopupMenuItem(value: 'hard', child: Text('Zor kelimeler')),
          const PopupMenuItem(value: 'insights', child: Text('Bölümün içgörülerini çıkar')),
          const PopupMenuDivider(),
          const PopupMenuItem(value: 'recap', child: Text('Şimdiye kadar ne oldu?')),
          const PopupMenuItem(value: 'cast', child: Text('Karakter / kavram rehberi')),
          const PopupMenuItem(value: 'cards', child: Text('Kitap kartları')),
          const PopupMenuItem(value: 'relation', child: Text('İlişki haritası')),
          const PopupMenuDivider(),
          CheckedPopupMenuItem(value: 'learn', checked: model.app.settings.state.learnMode, child: const Text('Dil öğrenme modu')),
          const PopupMenuItem(value: 'gloss', child: Text('Kelime ipuçları ekle')),
          PopupMenuItem(value: 'glossToggle', child: Text(model.glossesHidden ? 'İpuçlarını göster' : 'İpuçlarını gizle')),
          const PopupMenuItem(value: 'glossClear', child: Text('İpuçlarını sil')),
          const PopupMenuItem(value: 'clearTr', child: Text('Çevirileri sil')),
        ],
      );

  Widget _splitRefPane(ReaderTheme theme) => Material(
        color: theme.bg,
        child: Column(children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            color: theme.text.withValues(alpha: 0.06),
            child: Row(children: [
              Expanded(
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<int>(
                    isExpanded: true,
                    isDense: true,
                    value: _splitRefChapter.clamp(0, math.max(0, model.pkg.spine.length - 1)),
                    dropdownColor: theme.bg,
                    style: TextStyle(color: theme.text, fontSize: 13, fontWeight: FontWeight.w600),
                    items: [
                      for (var i = 0; i < model.pkg.spine.length; i++)
                        DropdownMenuItem(value: i, child: Text(model.chapterTitle(i), overflow: TextOverflow.ellipsis)),
                    ],
                    onChanged: (v) {
                      if (v != null) _loadSplitRef(v);
                    },
                  ),
                ),
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                icon: Icon(Icons.chevron_left, size: 18, color: theme.text),
                onPressed: _splitRefChapter > 0 ? () => _loadSplitRef(_splitRefChapter - 1) : null,
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                icon: Icon(Icons.chevron_right, size: 18, color: theme.text),
                onPressed: _splitRefChapter < model.pkg.spine.length - 1 ? () => _loadSplitRef(_splitRefChapter + 1) : null,
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                icon: Icon(Icons.close, size: 18, color: theme.text),
                onPressed: () => setState(() => _splitRefOpen = false),
              ),
            ]),
          ),
          Expanded(
            child: _splitRefLoading
                ? const Center(child: CircularProgressIndicator())
                : SingleChildScrollView(
                    padding: const EdgeInsets.all(16),
                    child: SelectableText(
                      _splitRefText.isEmpty ? 'Bu bölümde metin bulunamadı.' : _splitRefText,
                      style: TextStyle(color: theme.text, fontSize: 14, height: 1.55),
                    ),
                  ),
          ),
        ]),
      );

  Widget _panelBody() => switch (panel) {
        SidePanel.ai => AIPanel(ai: model.ai),
        SidePanel.chat => ChatView(chat: model.chat, onClose: _closePanel),
        SidePanel.study => model.study == null ? const SizedBox() : ChapterStudyView(model: model.study!, onClose: _closePanel),
        SidePanel.hardWords => model.hardWords == null ? const SizedBox() : HardWordsView(model: model.hardWords!, onClose: _closePanel),
        SidePanel.contents => ContentsPanel(model: model, onClose: _closePanel),
        SidePanel.search => SearchPanel(model: model, onClose: _closePanel),
        SidePanel.settings => ReaderSettingsPanel(onClose: _closePanel),
        SidePanel.cards => BookCardsPanel(
              bookId: model.bookId,
              chapter: model.chapterIndex,
              onUpdate: model.updateBookCards,
              focusCardId: model.focusCardId,
              onJump: (ch, _) {
                if (ch != null) model.jumpToChapter(ch);
              },
              onClose: () {
                model.closeCards();
                _closePanel();
              },
            ),
        SidePanel.relation => RelationMapPanel(app: model.app, bookTitle: model.book.title, contextProvider: model.buildChatContext, onClose: _closePanel),
        SidePanel.none => const SizedBox(),
      };

  Widget _selectionBar() {
    if (!model.hasSelection) return const SizedBox();
    Widget b(String label, IconData icon, SelectionAction a) => TextButton.icon(
          onPressed: () => model.perform(a),
          icon: Icon(icon, size: 18),
          label: Text(label),
        );
    return Material(
      elevation: 6,
      borderRadius: BorderRadius.circular(12),
      color: Theme.of(context).colorScheme.surfaceContainerHigh,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6),
        child: Wrap(children: [
          b('Vurgula', Icons.border_color, SelectionAction.highlight),
          b('Not', Icons.edit_note, SelectionAction.note),
          b('Açıkla', Icons.lightbulb_outline, SelectionAction.explain),
          b('Paragrafı çevir', Icons.translate, SelectionAction.translateParagraph),
          b('Cümleyi çöz', Icons.account_tree_outlined, SelectionAction.grammar),
          b('Kim/Ne?', Icons.person_search, SelectionAction.xray),
          b('Kart', Icons.badge_outlined, SelectionAction.card),
          b('Eleştir', Icons.psychology_alt_outlined, SelectionAction.critique),
          b('Örnekle izle', Icons.route_outlined, SelectionAction.trace),
          if (model.app.settings.state.learnMode) b('Biliyorum', Icons.done_all, SelectionAction.known),
          b(model.rangeAnchor == null ? 'Buradan başla' : 'Burada bitir', Icons.flag_outlined, SelectionAction.range),
        ]),
      ),
    );
  }

  List<Widget> _banners() {
    Widget bar(String text, List<Widget> actions) => Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Material(
            elevation: 4,
            borderRadius: BorderRadius.circular(12),
            color: Theme.of(context).colorScheme.surfaceContainerHigh,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              child: Row(children: [Expanded(child: Text(text)), ...actions]),
            ),
          ),
        );
    return [
      if (model.stopHint != null)
        bar(model.stopHintText, [
          if (model.stopHint!.advice == StopAdvice.extend)
            TextButton(onPressed: model.extendFocusToBreak, child: Text('${model.stopHint!.extendMinutes} dk uzat')),
          if (model.stopHint!.advice == StopAdvice.far) TextButton(onPressed: model.stopHintBookmark, child: const Text('Yer imi bırak')),
          IconButton(icon: const Icon(Icons.close, size: 18), onPressed: model.dismissStopHint),
        ]),
      if (model.struggle != null)
        bar(model.struggleText, [
          if (model.struggle != StruggleKind.skimming) TextButton(onPressed: model.simplifyVisible, child: const Text('Sadeleştir')),
          TextButton(onPressed: model.struggleSummarize, child: const Text('Özetle geç')),
          TextButton(onPressed: model.struggleListen, child: const Text('Sesliye geç')),
          IconButton(icon: const Icon(Icons.close, size: 18), onPressed: model.dismissStruggle),
        ]),
      if (model.preChapterOffer != null)
        bar('Bu bölüme başlarken: aklında tutman için 3 soru', [
          TextButton(onPressed: model.showPreChapter, child: const Text('Göster')),
          IconButton(icon: const Icon(Icons.close, size: 18), onPressed: model.dismissPreChapter),
        ]),
      if (model.remoteOffer != null)
        bar('${model.remoteOffer!.device ?? 'Diğer cihazda'} kaldığın yer: ${model.remoteLabel}', [
          TextButton(onPressed: _showConflict, child: const Text('Karşılaştır')),
          TextButton(onPressed: model.acceptRemote, child: const Text('Oraya geç')),
          TextButton(onPressed: model.keepLocalPosition, child: const Text('Burada kal')),
        ]),
      if (model.returnPoint != null)
        bar('Atladın · önceki yer: ${model.returnLabel}', [
          TextButton(onPressed: model.returnFromJump, child: const Text('Geri dön')),
          TextButton(onPressed: model.keepJump, child: const Text('Kalıcı olsun')),
        ]),
      if (model.rangeAnchor != null)
        bar('İşaretleme başladı: “${model.rangeAnchor!.preview}” — bitireceğin yeri seç', [
          TextButton(onPressed: model.cancelRange, child: const Text('İptal')),
        ]),
      if (model.resumeDays != null)
        bar('${model.resumeDays} gündür bu kitaba bakmadın.', [
          TextButton(onPressed: model.askResume, child: const Text('Kaldığın yeri hatırlat')),
          IconButton(icon: const Icon(Icons.close, size: 18), onPressed: model.dismissResume),
        ]),
    ];
  }

  Widget _checkpointCard(CheckpointQuiz q) {
    final tt = Theme.of(context).textTheme;
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 380),
      child: Material(
        elevation: 8,
        borderRadius: BorderRadius.circular(14),
        color: Theme.of(context).colorScheme.surfaceContainerHigh,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 6, 6),
          child: q.loading
              ? const Row(mainAxisSize: MainAxisSize.min, children: [
                  SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2)),
                  SizedBox(width: 10),
                  Text('Az önce okuduğun için kısa bir soru…'),
                  SizedBox(width: 8),
                ])
              : Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    const Icon(Icons.psychology_outlined, size: 18),
                    const SizedBox(width: 6),
                    Expanded(child: Text('Hatırlıyor musun?', style: tt.labelLarge)),
                    IconButton(visualDensity: VisualDensity.compact, tooltip: 'Geç', icon: const Icon(Icons.close, size: 18), onPressed: model.dismissCheckpoint),
                  ]),
                  Padding(padding: const EdgeInsets.only(right: 8), child: Text(q.question ?? '', style: tt.bodyLarge)),
                  if (q.revealed)
                    Padding(
                      padding: const EdgeInsets.only(top: 8, right: 8),
                      child: Text(q.answer ?? '', style: tt.bodyMedium?.copyWith(fontStyle: FontStyle.italic)),
                    ),
                  Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                    if (!q.revealed) TextButton(onPressed: model.revealCheckpoint, child: const Text('Cevabı göster')),
                    if (q.revealed) TextButton(onPressed: model.addCheckpointCard, child: const Text('Tekrar kartı yap')),
                    if (q.revealed) TextButton(onPressed: model.dismissCheckpoint, child: const Text('Devam')),
                  ]),
                ]),
        ),
      ),
    );
  }

  /// Önce hatırlatmayı dener (ilk görülen cümle), sonra anlamı açar ve cevabı tekrar olarak işler.
  Widget _vocabCard(VocabEntry e) {
    final theme = Theme.of(context);
    final vocab = context.read<VocabStore>();
    final seen = context.read<EncounterStore>().summary(e.id);
    Widget grade(String t, ReviewGrade g, bool ok, {required bool filled}) {
      final child = Text('$t · ${vocab.previewInterval(e, g)}');
      void onTap() => model.gradeVocab(ok);
      return filled ? FilledButton(onPressed: onTap, child: child) : OutlinedButton(style: OutlinedButton.styleFrom(foregroundColor: theme.colorScheme.onSurface), onPressed: onTap, child: child);
    }

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 520),
      child: Material(
        elevation: 8,
        borderRadius: BorderRadius.circular(14),
        color: theme.colorScheme.surfaceContainerHigh,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(
                child: Row(children: [
                  Flexible(child: Text(e.word, style: theme.textTheme.titleLarge)),
                  PronounceButton(e.word, e.paragraph),
                ]),
              ),
              IconButton(tooltip: 'Kapat', visualDensity: VisualDensity.compact, icon: const Icon(Icons.close, size: 18), onPressed: model.dismissVocab),
            ]),
            if (!model.vocabRevealed) Text('Bu kelime defterinde. Hatırlıyor musun?', style: theme.textTheme.bodyMedium),
            if (e.snippet.isNotEmpty) ...[
              const SizedBox(height: 8),
              highlightedWordInContext(e.snippet, e.word, theme.textTheme.bodyMedium!.copyWith(fontFamily: 'serif')),
              Text(e.bookTitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: theme.textTheme.labelSmall),
            ],
            if (model.vocabRevealed) ...[
              const Divider(height: 20),
              ConstrainedBox(constraints: const BoxConstraints(maxHeight: 220), child: SingleChildScrollView(child: MarkdownText(e.explanation))),
              if (seen != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text(seen, style: theme.textTheme.labelSmall)),
            ],
            const SizedBox(height: 10),
            Row(mainAxisAlignment: MainAxisAlignment.end, children: [
              if (!model.vocabRevealed)
                FilledButton(onPressed: model.revealVocab, child: const Text('Anlamı göster'))
              else ...[
                grade('Unuttum', ReviewGrade.again, false, filled: false),
                const SizedBox(width: 8),
                grade('Hatırladım', ReviewGrade.good, true, filled: true),
              ],
            ]),
          ]),
        ),
      ),
    );
  }

  Widget _glossCard(GlossTap t) => ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: Material(
          elevation: 8,
          borderRadius: BorderRadius.circular(14),
          color: Theme.of(context).colorScheme.surfaceContainerHigh,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(t.word, style: Theme.of(context).textTheme.titleLarge),
              Text(t.gloss, style: Theme.of(context).textTheme.bodyLarge),
              const SizedBox(height: 8),
              Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                TextButton(onPressed: model.dismissGlossTap, child: const Text('Kapat')),
                TextButton(onPressed: () => model.addGlossToVocab(t), child: const Text('Deftere ekle')),
                FilledButton(onPressed: () => model.knowGlossWord(t), child: const Text('Biliyorum')),
              ]),
            ]),
          ),
        ),
      );

  Widget _footnoteCard(FootnoteInfo f) => ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560, maxHeight: 280),
        child: Material(
          elevation: 8,
          borderRadius: BorderRadius.circular(14),
          color: Theme.of(context).colorScheme.surfaceContainerHigh,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Flexible(child: SingleChildScrollView(child: SelectableText(f.text))),
              Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                TextButton(onPressed: () => model.translateFootnote(f), child: const Text('Çevir')),
                TextButton(onPressed: () => model.showFootnoteInText(f), child: const Text('Metinde göster')),
                TextButton(onPressed: model.dismissFootnote, child: const Text('Kapat')),
              ]),
            ]),
          ),
        ),
      );

  Widget _pacerBar() => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Material(
          elevation: 6,
          shape: const StadiumBorder(),
          color: Theme.of(context).colorScheme.surfaceContainerHigh,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              IconButton(
                tooltip: model.pacerRunning ? 'Duraklat' : 'Devam et',
                icon: Icon(model.pacerRunning ? Icons.pause : Icons.play_arrow),
                onPressed: model.togglePacerPlay,
              ),
              IconButton(tooltip: 'Yavaşlat', icon: const Icon(Icons.remove, size: 18), onPressed: () => model.adjustPacerWpm(-20)),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Text(
                  '${model.pacerWpm} WPM${model.pacerFromTracker ? ' · hızın' : ''}',
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, fontFeatures: [FontFeature.tabularFigures()]),
                ),
              ),
              IconButton(tooltip: 'Hızlandır', icon: const Icon(Icons.add, size: 18), onPressed: () => model.adjustPacerWpm(20)),
              IconButton(tooltip: 'Kapat', icon: const Icon(Icons.close, size: 18), onPressed: model.closePacer),
            ]),
          ),
        ),
      );

  Widget _zenProgressBar(book, ReaderTheme theme) => Container(
        height: 3,
        color: theme.bg,
        child: LinearProgressIndicator(
          value: (book.progress as num).toDouble().clamp(0.0, 1.0),
          minHeight: 3,
          backgroundColor: theme.text.withValues(alpha: 0.08),
          valueColor: AlwaysStoppedAnimation<Color>(theme.text.withValues(alpha: 0.28)),
        ),
      );

  Widget _bottomBar(book, ReaderTheme theme) {
    final tracker = context.watch<ReadingTracker>();
    final paged = model.app.settings.state.readingMode == ReadingMode.paged;
    final left = tracker.secondsToRead(model.bookWordsLeft);
    final chapLeft = tracker.secondsToRead(model.chapterWordsLeft);
    return BottomAppBar(
      height: 44,
      color: theme.bg,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Row(children: [
        IconButton(tooltip: 'Önceki bölüm', icon: const Icon(Icons.skip_previous), onPressed: model.chapterIndex > 0 ? model.previousChapter : null),
        IconButton(tooltip: 'Önceki sayfa', icon: const Icon(Icons.chevron_left), onPressed: () => model.turn(-1)),
        Expanded(
          child: Text(
            [
              if (book.pageText != null) book.pageText!,
              '%${(book.progress * 100).round()}',
              if (paged && model.pageTotal > 0) 'bölümde ${model.pageCur}/${model.pageTotal}',
              if (book.totalWords > 0) 'bölümde ~${durationText(chapLeft)} · kitapta ~${durationText(left)}',
            ].join('  ·  '),
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12, color: theme.text.withValues(alpha: 0.8)),
            overflow: TextOverflow.ellipsis,
          ),
        ),
        IconButton(tooltip: 'Sonraki sayfa', icon: const Icon(Icons.chevron_right), onPressed: () => model.turn(1)),
        IconButton(tooltip: 'Sonraki bölüm', icon: const Icon(Icons.skip_next), onPressed: model.chapterIndex < model.pkg.spine.length - 1 ? model.nextChapter : null),
      ]),
    );
  }
}

/// Vurgu düzenleyici iletişim kutusunu Scaffold üstüne bağlar.
extension _EditorOverlay on Scaffold {
  Widget wrapEditor(EpubReaderModel model, BuildContext context) {
    final h = model.editing;
    if (h == null) return this;
    return Stack(children: [
      this,
      Positioned.fill(
        child: Container(
          color: Colors.black38,
          alignment: Alignment.center,
          child: HighlightEditor(key: ValueKey(h.id), model: model, highlight: h, focusNote: model.editingFocusNote),
        ),
      ),
    ]);
  }
}
