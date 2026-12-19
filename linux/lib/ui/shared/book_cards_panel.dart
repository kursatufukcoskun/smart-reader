import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../app/app_state.dart';
import '../../model/book_cards.dart';
import 'markdown_text.dart';

/// Kitap kartları listesi: arama, tür süzgeci, spoiler korumalı görünüm, düzenleme/silme.
class BookCardsPanel extends StatefulWidget {
  final String bookId;

  /// Mevcut okuma konumu (spoiler koruması); ikisi de null ise tüm kartlar gösterilir.
  final int? chapter, page;
  final Future<String?> Function()? onUpdate; // sonuç mesajı döner
  final VoidCallback? onClose;
  final String? focusCardId;
  final void Function(int? chapter, int? page)? onJump;
  const BookCardsPanel({super.key, required this.bookId, this.chapter, this.page, this.onUpdate, this.onClose, this.focusCardId, this.onJump});

  @override
  State<BookCardsPanel> createState() => _BookCardsPanelState();
}

class _BookCardsPanelState extends State<BookCardsPanel> {
  String _q = '';
  CardKind? _kind;
  bool _all = false;
  bool _busy = false;
  String? _msg;

  bool get _guard => widget.chapter != null || widget.page != null;

  Future<void> _update() async {
    setState(() {
      _busy = true;
      _msg = null;
    });
    final m = await widget.onUpdate!();
    if (mounted) {
      setState(() {
        _busy = false;
        _msg = m;
      });
    }
  }

  Future<void> _edit(BookCard c) async {
    final store = context.read<BookCardStore>();
    final name = TextEditingController(text: c.name), summary = TextEditingController(text: c.summary), aliases = TextEditingController(text: c.aliases.join(', '));
    var kind = c.kind;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: const Text('Kartı düzenle'),
          content: SizedBox(
            width: 460,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(controller: name, decoration: const InputDecoration(labelText: 'Ad')),
              TextField(controller: aliases, decoration: const InputDecoration(labelText: 'Diğer adlar (virgülle)')),
              const SizedBox(height: 8),
              Wrap(spacing: 8, children: [for (final k in CardKind.values) ChoiceChip(label: Text(k.title), selected: kind == k, onSelected: (_) => set(() => kind = k))]),
              const SizedBox(height: 8),
              TextField(controller: summary, minLines: 3, maxLines: 8, decoration: const InputDecoration(labelText: 'Özet', border: OutlineInputBorder())),
            ]),
          ),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Vazgeç')), FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Kaydet'))],
        ),
      ),
    );
    if (ok == true && name.text.trim().isNotEmpty) {
      store.update(c.copyWith(name: name.text.trim(), summary: summary.text.trim(), kind: kind, aliases: aliases.text.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty).toList()));
    }
  }

  Future<void> _showNetwork(BuildContext context, AppState app) async {
    final shared = app.bookCards.sharedConcepts(app.library.books);
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Kitaplar arası bilgi ağı (${shared.length})'),
        content: SizedBox(
          width: 520,
          height: 440,
          child: shared.isEmpty
              ? const Center(
                  child: Text(
                    'Henüz birden fazla kitapta ortak geçen kavram kartı yok.\nFarklı kitaplarda “Kitap kartları → Güncelle” kullandıkça ortak kavramlar burada otomatik bağlanır.',
                    textAlign: TextAlign.center,
                  ),
                )
              : ListView(children: [
                  for (final sc in shared)
                    Card(
                      margin: const EdgeInsets.only(bottom: 8),
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Row(children: [
                            Expanded(child: Text(sc.name, style: const TextStyle(fontWeight: FontWeight.w700))),
                            Chip(visualDensity: VisualDensity.compact, label: Text('${sc.mentions.length} kitap')),
                          ]),
                          const SizedBox(height: 6),
                          for (final m in sc.mentions)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 6),
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Text('• ${m.$1}', style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12)),
                                if (m.$2.isNotEmpty) Text(m.$2, style: Theme.of(ctx).textTheme.bodySmall),
                              ]),
                            ),
                        ]),
                      ),
                    ),
                ]),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Kapat'))],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final store = app.bookCards;
    final all = store.forBook(widget.bookId);
    final visible = (_guard && !_all) ? all.where((c) => c.visibleAt(chapter: widget.chapter, page: widget.page)).toList() : all;
    final hidden = all.length - visible.length;
    final q = _q.toLowerCase();
    final list = visible.where((c) => (_kind == null || c.kind == _kind) && (q.isEmpty || c.name.toLowerCase().contains(q) || c.summary.toLowerCase().contains(q) || c.aliases.any((a) => a.toLowerCase().contains(q)))).toList();
    return Material(
      color: Theme.of(context).colorScheme.surface,
      child: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 8, 0),
          child: Row(children: [
            Expanded(child: Text('Kitap kartları (${visible.length})', style: Theme.of(context).textTheme.titleMedium)),
            IconButton(
              tooltip: 'Kitaplar arası bilgi ağı',
              icon: const Icon(Icons.hub_outlined, size: 20),
              onPressed: () => _showNetwork(context, app),
            ),
            if (widget.onUpdate != null)
              TextButton.icon(
                onPressed: _busy ? null : _update,
                icon: _busy ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.auto_awesome, size: 18),
                label: const Text('Güncelle'),
              ),
            if (widget.onClose != null) IconButton(tooltip: 'Kapat', icon: const Icon(Icons.close), onPressed: widget.onClose),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: TextField(decoration: const InputDecoration(hintText: 'Kart ara', prefixIcon: Icon(Icons.search), isDense: true), onChanged: (v) => setState(() => _q = v)),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: Wrap(spacing: 6, runSpacing: 0, children: [
            for (final k in CardKind.values) FilterChip(visualDensity: VisualDensity.compact, label: Text(k.title), selected: _kind == k, onSelected: (_) => setState(() => _kind = _kind == k ? null : k)),
          ]),
        ),
        if (_msg != null) Padding(padding: const EdgeInsets.fromLTRB(16, 6, 16, 0), child: Text(_msg!, style: Theme.of(context).textTheme.bodySmall)),
        if (_guard && hidden > 0)
          SwitchListTile(
            dense: true,
            title: Text('Henüz okumadığın $hidden kartı göster'),
            subtitle: const Text('Spoiler içerebilir'),
            value: _all,
            onChanged: (v) => setState(() => _all = v),
          ),
        const Divider(height: 8),
        Expanded(
          child: list.isEmpty
              ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(all.isEmpty ? 'Henüz kart yok. “Güncelle” ile okuduğun kısımdan kişi, yer ve kavram kartları çıkar; ya da bir kelimeyi seçip “Kart” de.' : 'Eşleşen kart yok.', textAlign: TextAlign.center)))
              : ListView(children: [
                  for (final c in list)
                    ExpansionTile(
                      key: ValueKey(c.id),
                      initiallyExpanded: c.id == widget.focusCardId,
                      leading: Icon(switch (c.kind) { CardKind.person => Icons.person_outline, CardKind.place => Icons.place_outlined, CardKind.concept => Icons.lightbulb_outline, CardKind.org => Icons.groups_outlined, CardKind.other => Icons.label_outline }),
                      title: Text(c.name),
                      subtitle: Text(c.summary, maxLines: 2, overflow: TextOverflow.ellipsis),
                      childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                      expandedCrossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        MarkdownText(c.summary),
                        if (c.aliases.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text('Diğer adlar: ${c.aliases.join(', ')}', style: Theme.of(context).textTheme.bodySmall)),
                        Builder(builder: (context) {
                          final cross = store.crossBookMatches(c, books: app.library.books, highlights: app.highlights.items, journal: app.journal.items);
                          if (cross.isEmpty) return const SizedBox.shrink();
                          return Container(
                            margin: const EdgeInsets.only(top: 8),
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: Theme.of(context).colorScheme.primaryContainer.withValues(alpha: 0.25),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text('Diğer kitaplarından bağlantılar (${cross.length})', style: Theme.of(context).textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w700)),
                              const SizedBox(height: 4),
                              for (final m in cross)
                                Padding(
                                  padding: const EdgeInsets.only(top: 4),
                                  child: Text('• ${m.bookTitle} (${m.sourceKind}): ${m.snippet}', maxLines: 3, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.bodySmall),
                                ),
                            ]),
                          );
                        }),
                        Row(children: [
                          if (widget.onJump != null && (c.firstChapter != null || c.firstPage != null))
                            TextButton.icon(
                              onPressed: () => widget.onJump!(c.firstChapter, c.firstPage),
                              icon: const Icon(Icons.my_location, size: 16),
                              label: Text(c.firstChapter != null ? 'İlk tanım (Bölüm ${c.firstChapter! + 1})' : 'İlk tanım (Sayfa ${c.firstPage! + 1})'),
                            ),
                          TextButton.icon(onPressed: () => _edit(c), icon: const Icon(Icons.edit_outlined, size: 16), label: const Text('Düzenle')),
                          TextButton.icon(onPressed: () => store.deleteIds([c.id]), icon: const Icon(Icons.delete_outline, size: 16), label: const Text('Sil')),
                        ]),
                      ],
                    ),
                ]),
        ),
      ]),
    );
  }
}
