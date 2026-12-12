import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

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
  const BookCardsPanel({super.key, required this.bookId, this.chapter, this.page, this.onUpdate, this.onClose, this.focusCardId});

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

  @override
  Widget build(BuildContext context) {
    final store = context.watch<BookCardStore>();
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
                        Row(children: [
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
