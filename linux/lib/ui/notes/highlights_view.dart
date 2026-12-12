import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';

import '../../ai/assistant.dart';
import '../../ai/llm_client.dart';
import '../../ai/prompts.dart';
import '../../app/app_state.dart';
import '../../model/enums.dart';
import '../../model/highlight.dart';
import '../../model/library_store.dart';
import '../ai/ai_panel.dart';
import '../open_book.dart';
import '../shared/markdown_text.dart';
import '../shared/quote_card.dart';
import '../../model/settings.dart';

/// Tüm kitaplardaki vurgular ve notlar: arama, etikete göre süzme, yapay zekâ sentezi, Markdown dışa aktarma.
class HighlightsView extends StatefulWidget {
  const HighlightsView({super.key});

  @override
  State<HighlightsView> createState() => _HighlightsViewState();
}

class _HighlightsViewState extends State<HighlightsView> {
  String _search = '';
  String? _tag;
  AIAssistant? _ai;
  bool _selecting = false;
  final Set<String> _sel = {};

  @override
  void dispose() {
    _ai?.dispose();
    super.dispose();
  }

  Future<void> _export(HighlightStore store) async {
    final messenger = ScaffoldMessenger.of(context);
    final md = store.exportMarkdown();
    final dir = await getDownloadsDirectory() ?? await getApplicationDocumentsDirectory();
    final f = File(p.join(dir.path, 'vurgular.md'));
    await f.writeAsString(md);
    await Clipboard.setData(ClipboardData(text: md));
    messenger.showSnackBar(SnackBar(content: Text('Kaydedildi: ${f.path} (panoya da kopyalandı)')));
  }

  void _makeCards(HighlightStore store, LibraryStore lib) {
    final theme = context.read<ReaderSettings>().state.theme;
    final items = [
      for (final h in store.items.where((h) => _sel.contains(h.id)))
        QuoteItem(h.text, h.bookTitle, lib.book(h.bookID)?.author ?? '', h.note, lib.book(h.bookID) == null ? null : lib.coverOf(lib.book(h.bookID)!)),
    ];
    showDialog<void>(context: context, builder: (_) => QuoteCardDialog(items: items, theme: theme));
  }

  void _synthesize(List<(String, List<Highlight>)> groups) {
    final app = context.read<AppState>();
    final sb = StringBuffer();
    for (final (title, list) in groups) {
      sb.write('\n## $title\n');
      for (final h in list) {
        if (h.isInsight) continue;
        sb.write('- "${h.text.replaceAll('\n', ' ')}"');
        if (h.note.isNotEmpty) sb.write(' — not: ${h.note}');
        sb.write('\n');
      }
    }
    final s = sb.toString();
    final text = s.length > 60000 ? s.substring(0, 60000) : s;
    final scope = _tag != null ? '#$_tag' : (_search.isEmpty ? 'tüm kitaplar' : '“$_search”');
    final (prov, model) = app.settings.state.config(LLMTier.smart);
    final cfg = LLMConfig(prov, model);
    _ai ??= app.newAssistant();
    _ai!.start(AIRequest(
      title: 'Vurgu sentezi: $scope',
      system: Prompts.summarySystem,
      user: Prompts.highlightSynthesis(text, scope),
      config: cfg,
      maxTokens: 3072,
      cacheKey: ResponseCache.key(['hlsyn', cfg.cacheID, text]),
    ));
    showDialog<void>(context: context, builder: (_) => Dialog(child: SizedBox(width: 640, height: 600, child: AIPanel(ai: _ai!))));
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<HighlightStore>();
    final lib = context.watch<LibraryStore>();
    final q = _search.toLowerCase();
    final tagged = _tag == null ? null : lib.books.where((b) => b.tags?.contains(_tag) == true).map((b) => b.id.toUpperCase()).toSet();
    final filtered = store.items.where((h) {
      if (tagged != null && !tagged.contains(h.bookID.toUpperCase())) return false;
      return q.isEmpty || h.text.toLowerCase().contains(q) || h.note.toLowerCase().contains(q) || h.bookTitle.toLowerCase().contains(q);
    }).toList();
    final byBook = <String, List<Highlight>>{};
    for (final h in filtered) {
      byBook.putIfAbsent(h.bookID.toUpperCase(), () => []).add(h);
    }
    final groups = [
      for (final l in byBook.values)
        (l.first.bookTitle, ([...l]..sort((a, b) {
          final c = a.sortKey.$1.compareTo(b.sortKey.$1);
          return c != 0 ? c : a.sortKey.$2.compareTo(b.sortKey.$2);
        }))),
    ]..sort((a, b) => a.$1.compareTo(b.$1));

    return Scaffold(
      appBar: AppBar(
        title: const Text('Vurgular ve notlar', style: TextStyle(fontWeight: FontWeight.bold)),
        actions: [
          SizedBox(
            width: 260,
            child: TextField(decoration: const InputDecoration(hintText: 'Vurgu, not veya kitap ara', prefixIcon: Icon(Icons.search), border: InputBorder.none), onChanged: (v) => setState(() => _search = v)),
          ),
          PopupMenuButton<String?>(
            tooltip: 'Etikete göre süz',
            icon: Icon(Icons.label_outline, color: _tag != null ? Theme.of(context).colorScheme.primary : null),
            onSelected: (v) => setState(() => _tag = v),
            itemBuilder: (_) => [const PopupMenuItem(value: null, child: Text('Tüm kitaplar')), for (final t in lib.allTags) PopupMenuItem(value: t, child: Text('#$t'))],
          ),
          IconButton(
            tooltip: _selecting ? 'Seçimi kapat' : 'Seç (toplu alıntı kartı)',
            icon: Icon(_selecting ? Icons.close : Icons.checklist),
            onPressed: () => setState(() {
              _selecting = !_selecting;
              _sel.clear();
            }),
          ),
          if (_selecting)
            FilledButton.icon(
              onPressed: _sel.isEmpty ? null : () => _makeCards(store, lib),
              icon: const Icon(Icons.image_outlined),
              label: Text('Kart yap (${_sel.length})'),
            ),
          IconButton(tooltip: 'Yapay zekâ ile sentezle', icon: const Icon(Icons.auto_awesome), onPressed: filtered.isEmpty ? null : () => _synthesize(groups)),
          IconButton(tooltip: 'Markdown olarak dışa aktar', icon: const Icon(Icons.ios_share), onPressed: store.items.isEmpty ? null : () => _export(store)),
        ],
      ),
      body: store.items.isEmpty
          ? const Center(child: Text('Henüz vurgu yok'))
          : ListView(padding: const EdgeInsets.all(16), children: [
              for (final (title, list) in groups) ...[
                Padding(padding: const EdgeInsets.fromLTRB(0, 12, 0, 6), child: Text(title, style: Theme.of(context).textTheme.titleMedium)),
                for (final h in list)
                  _HighlightTile(
                    h: h,
                    selecting: _selecting,
                    selected: _sel.contains(h.id),
                    onToggle: () => setState(() => _sel.contains(h.id) ? _sel.remove(h.id) : _sel.add(h.id)),
                  ),
              ],
            ]),
    );
  }
}

class _HighlightTile extends StatelessWidget {
  final Highlight h;
  final bool selecting, selected;
  final VoidCallback? onToggle;
  const _HighlightTile({required this.h, this.selecting = false, this.selected = false, this.onToggle});

  @override
  Widget build(BuildContext context) {
    final store = context.read<HighlightStore>();
    return Card(
      child: InkWell(
        onTap: selecting ? onToggle : () => openBook(context, h.bookID, highlightId: h.id),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (selecting) Checkbox(value: selected, onChanged: (_) => onToggle?.call()),
            h.isInsight ? const Text('✨ ') : Container(width: 4, height: 40, margin: const EdgeInsets.only(right: 10), color: h.color.color),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                if (h.isInsight) Text('Yapay zekâ içgörüsü', style: Theme.of(context).textTheme.labelSmall?.copyWith(color: Theme.of(context).colorScheme.tertiary)),
                Text(h.text, maxLines: 6, overflow: TextOverflow.ellipsis),
                if (h.note.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4), child: MarkdownText('✎ ${h.note}', style: Theme.of(context).textTheme.bodySmall)),
                if (h.location.isNotEmpty) Text(h.location, style: Theme.of(context).textTheme.labelSmall),
              ]),
            ),
            IconButton(
              tooltip: 'Alıntı kartı',
              icon: const Icon(Icons.image_outlined),
              onPressed: () {
                final lib = context.read<LibraryStore>();
                final b = lib.book(h.bookID);
                QuoteCard.show(context, text: h.text, title: h.bookTitle, author: b?.author ?? '', note: h.note, cover: b == null ? null : lib.coverOf(b), theme: context.read<ReaderSettings>().state.theme);
              },
            ),
            IconButton(tooltip: 'Sil', icon: const Icon(Icons.delete_outline), onPressed: () => store.deleteIds([h.id])),
          ]),
        ),
      ),
    );
  }
}
