import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../model/highlight.dart';
import '../../model/library_store.dart';
import '../../model/settings.dart';
import '../shared/quote_card.dart';

/// Kitaplık ekranında her gün eski bir vurguyla yeniden karşılaşma kartı.
class DailyHighlightCard extends StatefulWidget {
  final void Function(Highlight) onOpen;
  const DailyHighlightCard({super.key, required this.onOpen});

  @override
  State<DailyHighlightCard> createState() => _DailyHighlightCardState();
}

class _DailyHighlightCardState extends State<DailyHighlightCard> {
  int _shift = 0;

  @override
  Widget build(BuildContext context) {
    final store = context.watch<HighlightStore>();
    final lib = context.watch<LibraryStore>();
    final settings = context.watch<ReaderSettings>();
    final pool = store.items.where((h) => !h.isInsight && h.text.length >= 30 && h.text.length <= 400).toList()
      ..sort((a, b) => a.id.compareTo(b.id));
    if (pool.isEmpty) return const SizedBox();
    final day = DateTime.now().difference(DateTime(1970)).inDays;
    final h = pool[(day * 7 + _shift) % pool.length];
    final author = lib.book(h.bookID)?.author ?? '';
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            Text('Günün vurgusu', style: theme.textTheme.labelLarge),
            TextButton(onPressed: () => setState(() => _shift++), child: const Text('Başka')),
          ]),
          Text(h.text.replaceAll('\n', ' '), maxLines: 6, overflow: TextOverflow.ellipsis, style: const TextStyle(fontFamily: 'serif', fontSize: 17)),
          if (h.note.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text('📝 ${h.note}', maxLines: 2, overflow: TextOverflow.ellipsis, style: theme.textTheme.bodyMedium)),
          Text(h.bookTitle, style: theme.textTheme.labelSmall),
          Row(children: [
            TextButton(onPressed: () => widget.onOpen(h), child: const Text('Kitapta aç')),
            TextButton(onPressed: () => QuoteCard.show(context, text: h.text, title: h.bookTitle, author: author, note: h.note, cover: lib.book(h.bookID) == null ? null : lib.coverOf(lib.book(h.bookID)!), theme: settings.state.theme), child: const Text('Alıntı kartı')),
          ]),
        ]),
      ),
    );
  }
}
