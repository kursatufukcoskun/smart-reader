import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../model/bookmark.dart';
import '../../model/enums.dart';
import '../../model/highlight.dart';
import '../../model/settings.dart';
import '../../reader/epub_reader_model.dart';
import '../shared/markdown_text.dart';
import '../shared/quote_card.dart';
import '../shared/speech_bar.dart';
import '../../model/library_store.dart';
import '../../model/known_words.dart';

/// İçindekiler, yer imleri ve vurgular (yan panel).
class ContentsPanel extends StatelessWidget {
  final EpubReaderModel model;
  final VoidCallback onClose;
  const ContentsPanel({super.key, required this.model, required this.onClose});

  @override
  Widget build(BuildContext context) => DefaultTabController(
        length: 3,
        child: Material(
          color: Theme.of(context).colorScheme.surface,
          child: Column(children: [
            Row(children: [
              const Expanded(child: TabBar(tabs: [Tab(text: 'İçindekiler'), Tab(text: 'Yer imleri'), Tab(text: 'Vurgular')])),
              IconButton(tooltip: 'Kapat', icon: const Icon(Icons.close), onPressed: onClose),
            ]),
            Expanded(
              child: TabBarView(children: [
                _Toc(model: model, onClose: onClose),
                _Bookmarks(model: model, onClose: onClose),
                _Highlights(model: model, onClose: onClose),
              ]),
            ),
          ]),
        ),
      );
}

class _Toc extends StatelessWidget {
  final EpubReaderModel model;
  final VoidCallback onClose;
  const _Toc({required this.model, required this.onClose});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: model,
        builder: (context, _) => ListView(children: [
          for (final t in model.pkg.toc)
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.only(left: 16.0 + 16 * t.level, right: 16),
              selected: t.spineIndex == model.chapterIndex,
              title: Text(t.title),
              onTap: () => model.openToc(t),
            ),
        ]),
      );
}

class _Bookmarks extends StatelessWidget {
  final EpubReaderModel model;
  final VoidCallback onClose;
  const _Bookmarks({required this.model, required this.onClose});

  @override
  Widget build(BuildContext context) {
    final store = context.watch<BookmarkStore>();
    final list = store.forBook(model.bookId);
    if (list.isEmpty) return const Center(child: Text('Yer imi yok'));
    return ListView(children: [
      for (final b in list)
        ListTile(
          leading: Icon(b.isNote == true ? Icons.push_pin_outlined : Icons.bookmark_outline),
          title: Text(b.location),
          subtitle: b.snippet.isEmpty ? null : Text(b.snippet, maxLines: 3, overflow: TextOverflow.ellipsis),
          onTap: () => model.goToBookmark(b),
          trailing: IconButton(icon: const Icon(Icons.delete_outline), onPressed: () => store.deleteIds([b.id])),
        ),
    ]);
  }
}

class _Highlights extends StatelessWidget {
  final EpubReaderModel model;
  final VoidCallback onClose;
  const _Highlights({required this.model, required this.onClose});

  @override
  Widget build(BuildContext context) {
    final store = context.watch<HighlightStore>();
    final list = store.forBook(model.bookId);
    if (list.isEmpty) return const Center(child: Text('Vurgu yok'));
    return ListView(children: [
      for (final h in list)
        ListTile(
          leading: h.isInsight ? const Icon(Icons.auto_awesome, color: Color(0xFFFF9500)) : Icon(Icons.circle, color: h.color.color, size: 16),
          title: Text(h.text, maxLines: 4, overflow: TextOverflow.ellipsis),
          subtitle: Text([h.location, if (h.note.isNotEmpty) '✎ ${h.note}'].join('\n'), maxLines: 3, overflow: TextOverflow.ellipsis),
          isThreeLine: h.note.isNotEmpty,
          onTap: () => model.goToHighlight(h),
          trailing: IconButton(icon: const Icon(Icons.edit_outlined), onPressed: () => model.setEditing(h)),
        ),
    ]);
  }
}

/// Kitapta arama paneli.
class SearchPanel extends StatefulWidget {
  final EpubReaderModel model;
  final VoidCallback onClose;
  const SearchPanel({super.key, required this.model, required this.onClose});

  @override
  State<SearchPanel> createState() => _SearchPanelState();
}

class _SearchPanelState extends State<SearchPanel> {
  late final _c = TextEditingController(text: widget.model.searchQuery);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.model;
    return ListenableBuilder(
      listenable: m,
      builder: (context, _) => Material(
        color: Theme.of(context).colorScheme.surface,
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 4, 0),
            child: Row(children: [
              Expanded(
                child: TextField(
                  controller: _c,
                  autofocus: true,
                  decoration: const InputDecoration(labelText: 'Kitapta ara', border: OutlineInputBorder(), isDense: true),
                  onChanged: m.setSearchQuery,
                ),
              ),
              IconButton(
                tooltip: 'Kapat',
                icon: const Icon(Icons.close),
                onPressed: () {
                  m.clearFind();
                  widget.onClose();
                },
              ),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.all(8),
            child: Row(children: [
              if (m.searching) const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
              const SizedBox(width: 8),
              Text(m.searchMessage ?? '', style: Theme.of(context).textTheme.bodySmall),
            ]),
          ),
          Expanded(
            child: ListView(children: [
              for (final h in m.searchHits)
                ListTile(
                  dense: true,
                  title: Text.rich(TextSpan(children: [
                    TextSpan(text: '…${h.before}'),
                    TextSpan(text: h.match, style: const TextStyle(fontWeight: FontWeight.bold, backgroundColor: Color(0x66FF9500))),
                    TextSpan(text: '${h.after}…'),
                  ])),
                  subtitle: Text(h.location),
                  onTap: () => m.openSearchHit(h),
                ),
            ]),
          ),
        ]),
      ),
    );
  }
}

/// Okuma görünümü ayarları.
class ReaderSettingsPanel extends StatelessWidget {
  final VoidCallback onClose;
  const ReaderSettingsPanel({super.key, required this.onClose});

  @override
  Widget build(BuildContext context) {
    final rs = context.watch<ReaderSettings>();
    final s = rs.state;
    Widget section(String t) => Padding(padding: const EdgeInsets.fromLTRB(16, 16, 16, 4), child: Text(t, style: Theme.of(context).textTheme.titleSmall));
    Widget slider(String label, double v, double min, double max, ValueChanged<double> f, String shown) => ListTile(
          dense: true,
          title: Text('$label: $shown'),
          subtitle: Slider(value: v.clamp(min, max), min: min, max: max, onChanged: f),
        );
    Widget enumChips<T extends Enum>(List<T> values, T cur, String Function(T) title, ValueChanged<T> f) => Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Wrap(spacing: 8, runSpacing: 4, children: [
            for (final v in values) ChoiceChip(label: Text(title(v)), selected: v == cur, onSelected: (_) => f(v)),
          ]),
        );
    return Material(
      color: Theme.of(context).colorScheme.surface,
      child: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 8, 0),
          child: Row(children: [
            Expanded(child: Text('Görünüm', style: Theme.of(context).textTheme.titleMedium)),
            IconButton(tooltip: 'Kapat', icon: const Icon(Icons.close), onPressed: onClose),
          ]),
        ),
        Expanded(
          child: ListView(children: [
            section('Tema'),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Wrap(spacing: 8, runSpacing: 8, children: [
                for (final t in ReaderTheme.values)
                  InkWell(
                    onTap: () => rs.chooseTheme(t),
                    child: Container(
                      width: 72,
                      height: 44,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: t.bg,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: t == s.theme ? const Color(0xFFFF9500) : Colors.grey, width: t == s.theme ? 3 : 1),
                      ),
                      child: Text('Aa', style: TextStyle(color: t.text, fontWeight: FontWeight.bold)),
                    ),
                  ),
              ]),
            ),
            SwitchListTile(
              dense: true,
              title: const Text('Sistem görünümünü izle (gündüz/gece)'),
              value: s.followSystem,
              onChanged: (v) => rs.update((x) {
                final n = x.copyWith(followSystem: v);
                if (!v) return n;
                return x.theme.isDark ? n.copyWith(nightTheme: x.theme) : n.copyWith(dayTheme: x.theme);
              }),
            ),
            section('Yazı tipi'),
            enumChips<ReaderFont>(ReaderFont.values, s.font, (e) => e.title, (v) => rs.update((x) => x.copyWith(font: v))),
            slider('Punto', s.fontScale, 0.7, 2.2, (v) => rs.update((x) => x.copyWith(fontScale: v)), '${(s.fontScale * 100).round()}%'),
            slider('Satır aralığı', s.lineHeight, 1.1, 2.2, (v) => rs.update((x) => x.copyWith(lineHeight: v)), s.lineHeight.toStringAsFixed(2)),
            slider('Kenar boşluğu', s.margin, 2, 25, (v) => rs.update((x) => x.copyWith(margin: v)), '%${s.margin.round()}'),
            section('Hizalama ve tireleme'),
            enumChips<TextAlignMode>(TextAlignMode.values, s.textAlign, (e) => e.title, (v) => rs.update((x) => x.copyWith(textAlign: v))),
            const SizedBox(height: 8),
            enumChips<HyphenMode>(HyphenMode.values, s.hyphenation, (e) => 'Tireleme: ${e.title}', (v) => rs.update((x) => x.copyWith(hyphenation: v))),
            section('Okuma modu'),
            enumChips<ReadingMode>(ReadingMode.values, s.readingMode, (e) => e.title, (v) => rs.update((x) => x.copyWith(readingMode: v))),
            const SizedBox(height: 8),
            enumChips<ColumnMode>(ColumnMode.values, s.columns, (e) => e.title, (v) => rs.update((x) => x.copyWith(columns: v))),
            section('Çeviri düzeni'),
            enumChips<TranslationLayout>(TranslationLayout.values, s.translationLayout, (e) => e.title, (v) => rs.update((x) => x.copyWith(translationLayout: v))),
            section('Okuma yardımcıları'),
            SwitchListTile(dense: true, title: const Text('Biyonik okuma'), value: s.bionic, onChanged: (v) => rs.update((x) => x.copyWith(bionic: v))),
            SwitchListTile(dense: true, title: const Text('Satır odaklayıcı'), value: s.readingRuler, onChanged: (v) => rs.update((x) => x.copyWith(readingRuler: v))),
            const Padding(padding: EdgeInsets.fromLTRB(16, 8, 16, 0), child: Text('Kelime ipucu yoğunluğu')),
            enumChips<GlossLevel>(GlossLevel.values, s.glossLevel, (e) => e.title, (v) => rs.update((x) => x.copyWith(glossLevel: v))),
            section('Dil öğrenme modu'),
            SwitchListTile(dense: true, title: const Text('Dil öğrenme modu'), subtitle: const Text('İpuçları ve zor kelimeler seviyene göre seçilir; bildiklerin tekrar gösterilmez.'), value: s.learnMode, onChanged: (v) => rs.update((x) => x.copyWith(learnMode: v))),
            if (s.learnMode) ...[
              Padding(padding: const EdgeInsets.fromLTRB(16, 4, 16, 0), child: Text('Okuduğun dildeki seviyen (CEFR)', style: Theme.of(context).textTheme.bodySmall)),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Wrap(spacing: 8, children: [for (final l in const ['A2', 'B1', 'B2', 'C1', 'C2']) ChoiceChip(label: Text(l), selected: s.learnLevel == l, onSelected: (_) => rs.update((x) => x.copyWith(learnLevel: l)))]),
              ),
              SwitchListTile(dense: true, title: const Text('Kaydırınca otomatik ipucu ekle'), value: s.learnAuto, onChanged: (v) => rs.update((x) => x.copyWith(learnAuto: v))),
              Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 0), child: Text('Bilinen kelime sayın: ${context.watch<KnownWordStore>().items.length}', style: Theme.of(context).textTheme.bodySmall)),
            ],
            section('Vurgu rengi'),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Wrap(spacing: 8, children: [
                for (final c in HighlightColor.values)
                  InkWell(
                    onTap: () => rs.update((x) => x.copyWith(highlightColor: c)),
                    child: CircleAvatar(
                      backgroundColor: c.color,
                      radius: 14,
                      child: c == s.highlightColor ? const Icon(Icons.check, size: 16, color: Colors.white) : null,
                    ),
                  ),
              ]),
            ),
            section('Çeviri dili'),
            enumChips<TargetLanguage>(TargetLanguage.values, s.targetLanguage, (e) => e.title, (v) => rs.update((x) => x.copyWith(targetLanguage: v))),
            section('Sesli okuma'),
            const Padding(padding: EdgeInsets.symmetric(horizontal: 16), child: SpeechSettingsCard()),
            const SizedBox(height: 24),
          ]),
        ),
      ]),
    );
  }
}

/// Vurgu düzenleme: not, renk, stil, silme ve tekrar kartı.
class HighlightEditor extends StatefulWidget {
  final EpubReaderModel model;
  final Highlight highlight;
  final bool focusNote;
  const HighlightEditor({super.key, required this.model, required this.highlight, this.focusNote = false});

  @override
  State<HighlightEditor> createState() => _HighlightEditorState();
}

class _HighlightEditorState extends State<HighlightEditor> {
  late final _note = TextEditingController(text: widget.highlight.note);
  late HighlightColor _color = widget.highlight.color;
  late HighlightStyle _style = widget.highlight.effectiveStyle;
  bool _makingCard = false;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Highlight get _edited => widget.highlight.copyWith(note: _note.text, color: _color, style: _style);

  void _save() {
    widget.model.saveHighlight(_edited);
    widget.model.setEditing(null);
  }

  @override
  Widget build(BuildContext context) {
    final h = widget.highlight;
    return AlertDialog(
      title: Text(h.isInsight ? '✨ İçgörü' : 'Vurgu'),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            MarkdownText(h.text),
            const SizedBox(height: 12),
            TextField(
              controller: _note,
              autofocus: widget.focusNote,
              minLines: 2,
              maxLines: 6,
              decoration: const InputDecoration(labelText: 'Not', border: OutlineInputBorder()),
            ),
            const SizedBox(height: 12),
            Wrap(spacing: 8, children: [
              for (final c in HighlightColor.values)
                InkWell(
                  onTap: () => setState(() => _color = c),
                  child: CircleAvatar(backgroundColor: c.color, radius: 14, child: c == _color ? const Icon(Icons.check, size: 16, color: Colors.white) : null),
                ),
            ]),
            const SizedBox(height: 8),
            Wrap(spacing: 8, children: [
              for (final st in HighlightStyle.values) ChoiceChip(label: Text(st.title), selected: st == _style, onSelected: (_) => setState(() => _style = st)),
            ]),
            const SizedBox(height: 8),
            TextButton.icon(
              onPressed: () {
                final lib = context.read<LibraryStore>();
                final b = lib.book(h.bookID);
                QuoteCard.show(context, text: h.text, title: h.bookTitle, author: b?.author ?? '', note: _note.text, cover: b == null ? null : lib.coverOf(b), theme: context.read<ReaderSettings>().state.theme);
              },
              icon: const Icon(Icons.image_outlined),
              label: const Text('Alıntı kartı'),
            ),
            TextButton.icon(
              onPressed: _makingCard ? null : _makeCard,
              icon: _makingCard ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.style_outlined),
              label: const Text('Bu vurgudan kart yap'),
            ),
          ]),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () {
            widget.model.deleteHighlight(h);
            widget.model.setEditing(null);
          },
          child: const Text('Sil'),
        ),
        TextButton(onPressed: () => widget.model.setEditing(null), child: const Text('Vazgeç')),
        FilledButton(onPressed: _save, child: const Text('Kaydet')),
      ],
    );
  }

  Future<void> _makeCard() async {
    final m = widget.model;
    setState(() => _makingCard = true);
    try {
      final r = await m.makeFlashcard(_edited);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(r)));
    } finally {
      if (mounted) setState(() => _makingCard = false);
    }
  }
}
