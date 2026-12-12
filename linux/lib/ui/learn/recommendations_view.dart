import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../ai/llm_client.dart';
import '../../ai/prompts.dart';
import '../../app/app_state.dart';
import '../../model/enums.dart';
import '../../model/library_store.dart';
import '../../model/wishlist.dart';

/// Okuma önerisi: bitirdiğin kitapların ve vurgularının profilinden yapay zekâyla "sıradaki kitap" önerileri.
class RecommendationsView extends StatefulWidget {
  const RecommendationsView({super.key});

  @override
  State<RecommendationsView> createState() => _RecommendationsViewState();
}

class _RecommendationsViewState extends State<RecommendationsView> {
  String _mode = 'mixed';
  bool _busy = false;
  String? _error;

  static const _modes = {'mixed': 'Karışık', 'similar': 'Benzer', 'different': 'Farklı bir yön', 'challenging': 'Zorlayıcı'};

  /// Okur profili: bitirilen/okunan kitaplar + her birinden birkaç vurgu/not.
  String _profile(AppState app) {
    final sb = StringBuffer();
    final books = app.library.books.where((b) => !b.isRemoteOnly || b.progress > 0).toList()
      ..sort((a, b) => b.progress.compareTo(a.progress));
    for (final b in books.take(25)) {
      final status = b.isFinished ? 'bitirdi' : (b.progress >= 0.3 ? 'okuyor (%${(b.progress * 100).round()})' : null);
      if (status == null) continue;
      sb.write('\n## ${b.title}${b.author.isEmpty ? '' : ' — ${b.author}'} [$status]');
      if (b.series != null) sb.write(' (seri: ${b.series})');
      if ((b.tags ?? const []).isNotEmpty) sb.write(' etiketler: ${b.tags!.join(', ')}');
      sb.write('\n');
      final hl = app.highlights.forBook(b.id).where((h) => !h.isInsight).toList()..sort((a, c) => (c.note.isNotEmpty ? 1 : 0).compareTo(a.note.isNotEmpty ? 1 : 0));
      for (final h in hl.take(4)) {
        final t = h.text.replaceAll('\n', ' ');
        sb.write('- "${t.length > 220 ? '${t.substring(0, 220)}…' : t}"${h.note.isEmpty ? '' : ' — not: ${h.note}'}\n');
      }
    }
    final wish = app.recs.wishlist.map((w) => '${w.title} (${w.author})').join('; ');
    if (wish.isNotEmpty) sb.write('\nOkuma listesinde zaten olanlar: $wish\n');
    return sb.toString();
  }

  Future<void> _generate() async {
    final app = context.read<AppState>();
    final profile = _profile(app);
    if (profile.trim().length < 40) {
      setState(() => _error = 'Öneri için önce birkaç kitap okuyup (ya da bitirip) vurgu yapmalısın.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final (prov, model) = app.settings.state.config(LLMTier.smart);
      final avoid = {...app.recs.dismissed.map((k) => k.split('|').first), ...app.library.books.map((b) => b.title.toLowerCase())}.take(80).join('; ');
      final out = await app.llm.complete(LLMConfig(prov, model),
          system: 'You output only valid JSON, with no commentary.', user: Prompts.recommendations(profile, 8, _mode, avoid), maxTokens: 3000);
      final a = out.indexOf('{'), b = out.lastIndexOf('}');
      if (a < 0 || b <= a) throw LLMException('Öneriler okunamadı, tekrar dene.');
      final obj = jsonDecode(out.substring(a, b + 1)) as Map<String, dynamic>;
      final list = <Recommendation>[
        for (final e in (obj['recommendations'] as List? ?? []))
          if (e is Map && '${e['title'] ?? ''}'.trim().isNotEmpty) Recommendation.fromJson(Map<String, dynamic>.from(e)),
      ].where((r) => !app.recs.dismissed.contains(r.key) && !_inLibrary(app.library, r)).toList();
      if (list.isEmpty) throw LLMException('Yeni öneri çıkmadı, farklı bir yön dene.');
      app.recs.setLatest(list);
    } catch (e) {
      if (mounted) setState(() => _error = e is LLMException ? e.message : '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  bool _inLibrary(LibraryStore lib, Recommendation r) => lib.books.any((b) => b.title.toLowerCase().trim() == r.title.toLowerCase().trim());

  Future<void> _search(Recommendation r) => launchUrl(Uri.https('www.google.com', '/search', {'q': '${r.title} ${r.author} kitap'}), mode: LaunchMode.externalApplication);

  @override
  Widget build(BuildContext context) {
    final recs = context.watch<RecommendationStore>();
    final lib = context.watch<LibraryStore>();
    return Scaffold(
      appBar: AppBar(title: const Text('Okuma önerileri', style: TextStyle(fontWeight: FontWeight.bold))),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: ListView(padding: const EdgeInsets.all(16), children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('Bitirdiğin kitaplar ve vurgularından yola çıkarak sıradaki kitabı öner.'),
                  const SizedBox(height: 10),
                  Wrap(spacing: 8, children: [for (final e in _modes.entries) ChoiceChip(label: Text(e.value), selected: _mode == e.key, onSelected: (_) => setState(() => _mode = e.key))]),
                  const SizedBox(height: 12),
                  Row(children: [
                    FilledButton.icon(
                      onPressed: _busy ? null : _generate,
                      icon: _busy ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.auto_awesome),
                      label: Text(recs.latest.isEmpty ? 'Öner' : 'Yeniden öner'),
                    ),
                    const SizedBox(width: 12),
                    if (recs.generatedAt != null) Text('Son öneri: ${recs.generatedAt!.substring(0, 10)}', style: Theme.of(context).textTheme.bodySmall),
                  ]),
                  if (_error != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_error!, style: const TextStyle(color: Colors.red))),
                  const SizedBox(height: 4),
                  Text('Öneriler yapay zekâdan gelir; yanlış ya da olmayan kitap çıkabilir, bu yüzden "Ara" ile doğrula.', style: Theme.of(context).textTheme.bodySmall),
                ]),
              ),
            ),
            const SizedBox(height: 12),
            for (final r in recs.latest) _RecCard(r: r, onSearch: () => _search(r), wished: recs.inWishlist(r), store: recs),
            if (recs.wishlist.isNotEmpty) ...[
              const SizedBox(height: 16),
              Text('Okuma listem', style: Theme.of(context).textTheme.titleMedium),
              for (final w in recs.wishlist)
                ListTile(
                  leading: Icon(_inLibrary(lib, w) ? Icons.check_circle : Icons.bookmark_outline, color: _inLibrary(lib, w) ? Colors.green : null),
                  title: Text(w.title),
                  subtitle: Text(w.author.isEmpty ? w.why : '${w.author}${_inLibrary(lib, w) ? ' · kitaplıkta' : ''}'),
                  trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                    IconButton(tooltip: 'Ara', icon: const Icon(Icons.search), onPressed: () => _search(w)),
                    IconButton(tooltip: 'Listeden çıkar', icon: const Icon(Icons.delete_outline), onPressed: () => recs.removeFromWishlist(w)),
                  ]),
                ),
            ],
          ]),
        ),
      ),
    );
  }
}

class _RecCard extends StatelessWidget {
  final Recommendation r;
  final VoidCallback onSearch;
  final bool wished;
  final RecommendationStore store;
  const _RecCard({required this.r, required this.onSearch, required this.wished, required this.store});

  @override
  Widget build(BuildContext context) {
    final kind = switch (r.kind) { 'different' => ('Farklı yön', Colors.purple), 'challenging' => ('Zorlayıcı', Colors.deepOrange), _ => ('Benzer', Colors.teal) };
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text(r.title, style: Theme.of(context).textTheme.titleMedium)),
            Chip(label: Text(kind.$1, style: const TextStyle(fontSize: 11)), backgroundColor: kind.$2.withValues(alpha: 0.18), visualDensity: VisualDensity.compact),
          ]),
          Text([if (r.author.isNotEmpty) r.author, if (r.year != null) '${r.year}'].join(' · '), style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 6),
          Text(r.why),
          const SizedBox(height: 6),
          Row(children: [
            FilledButton.tonalIcon(
              onPressed: wished ? null : () => store.addToWishlist(r),
              icon: Icon(wished ? Icons.check : Icons.bookmark_add_outlined, size: 18),
              label: Text(wished ? 'Listede' : 'Okuma listeme ekle'),
            ),
            TextButton.icon(onPressed: onSearch, icon: const Icon(Icons.search, size: 18), label: const Text('Ara')),
            TextButton.icon(onPressed: () => store.dismiss(r), icon: const Icon(Icons.thumb_down_outlined, size: 18), label: const Text('İlgimi çekmedi')),
          ]),
        ]),
      ),
    );
  }
}
