import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../ai/assistant.dart';
import '../../ai/flashcards.dart';
import '../../ai/llm_client.dart';
import '../../ai/prompts.dart';
import '../../app/app_state.dart';
import '../../core/iso_date.dart';
import '../../model/enums.dart';
import '../../model/highlight.dart';
import '../../model/highlight_reviews.dart';
import '../../model/vocab.dart';
import '../ai/ai_panel.dart';
import '../open_book.dart';
import '../shared/markdown_text.dart';

/// Vurgulardan öğrenme akışı: dönemin özeti (kitaplar arası bağlantılarla) → hatırlama destesi (FSRS) → zayıf kalanlardan kart üretme.
class ReviewFlowView extends StatefulWidget {
  const ReviewFlowView({super.key});

  @override
  State<ReviewFlowView> createState() => _ReviewFlowViewState();
}

class _ReviewFlowViewState extends State<ReviewFlowView> {
  int _days = 7;
  AIAssistant? _ai;

  @override
  void dispose() {
    _ai?.dispose();
    super.dispose();
  }

  List<Highlight> _period(HighlightStore store) {
    final cutoff = DateTime.now().toUtc().subtract(Duration(days: _days));
    return store.items.where((h) => !h.isInsight && IsoDate.parse(h.createdAt).isAfter(cutoff)).toList();
  }

  void _synthesize(List<Highlight> period, List<Highlight> all) {
    final app = context.read<AppState>();
    String fmt(Highlight h) {
      final sb = StringBuffer('- [${h.bookTitle}] "${h.text.replaceAll('\n', ' ')}"');
      if (h.note.isNotEmpty) sb.write(' — not: ${h.note}');
      return sb.toString();
    }

    final older = all.where((h) => !h.isInsight && !period.any((p) => p.id == h.id)).toList();
    final pairs = RelatedHighlights.find(period, older);
    final text = period.map(fmt).join('\n');
    final related = pairs.map((p) => '- [${p.$2.bookTitle}] "${p.$2.text.replaceAll('\n', ' ')}" (bağlantılı: [${p.$1.bookTitle}])').join('\n');
    final scope = _days == 7 ? 'bu hafta' : _days == 30 ? 'son 30 gün' : 'son $_days gün';
    final (prov, model) = app.settings.state.config(LLMTier.smart);
    final cfg = LLMConfig(prov, model);
    _ai?.dispose();
    _ai = app.newAssistant();
    final clipped = text.length > 50000 ? text.substring(0, 50000) : text;
    _ai!.start(AIRequest(
      title: 'Gözden geçirme: $scope',
      system: Prompts.summarySystem,
      user: Prompts.weeklyReview(scope, clipped, related),
      config: cfg,
      maxTokens: 3072,
      cacheKey: ResponseCache.key(['weekly', cfg.cacheID, clipped, related]),
    ));
    showDialog<void>(context: context, builder: (_) => Dialog(child: SizedBox(width: 680, height: 620, child: AIPanel(ai: _ai!))));
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<HighlightStore>();
    final reviews = context.watch<HighlightReviewStore>();
    final period = _period(store);
    final deck = reviews.deck(store.items, days: _days);
    final byBook = <String, int>{};
    for (final h in period) {
      byBook[h.bookTitle] = (byBook[h.bookTitle] ?? 0) + 1;
    }
    final dueCount = store.items.where(reviews.isDue).length;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Gözden geçir', style: TextStyle(fontWeight: FontWeight.bold)),
        actions: [
          SegmentedButton<int>(
            showSelectedIcon: false,
            segments: const [ButtonSegment(value: 7, label: Text('7 gün')), ButtonSegment(value: 30, label: Text('30 gün')), ButtonSegment(value: 90, label: Text('90 gün'))],
            selected: {_days},
            onSelectionChanged: (s) => setState(() => _days = s.first),
          ),
          const SizedBox(width: 16),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: ListView(padding: const EdgeInsets.all(16), children: [
            _step(
              context,
              n: 1,
              title: 'Dönemin özeti',
              subtitle: period.isEmpty ? 'Bu dönemde vurgu yapmamışsın.' : '${period.length} vurgu · ${byBook.length} kitap',
              body: period.isEmpty
                  ? null
                  : Wrap(spacing: 8, runSpacing: 4, children: [for (final e in byBook.entries) Chip(label: Text('${e.key} · ${e.value}'), visualDensity: VisualDensity.compact)]),
              action: FilledButton.icon(
                onPressed: period.isEmpty ? null : () => _synthesize(period, store.items),
                icon: const Icon(Icons.auto_awesome),
                label: const Text('Özet ve bağlantılar'),
              ),
            ),
            _step(
              context,
              n: 2,
              title: 'Hatırla',
              subtitle: deck.isEmpty ? 'Şu an tekrar edilecek vurgu yok.' : '${deck.length} vurgu hazır · $dueCount tanesinin tekrar zamanı geldi',
              body: const Text('Vurgunun bir kısmını görürsün; neyi anlattığını hatırlamaya çalış. Cevabına göre bir sonraki karşılaşma zamanı ayarlanır (FSRS).'),
              action: FilledButton.icon(
                onPressed: deck.isEmpty ? null : () => showDialog<void>(context: context, barrierDismissible: false, builder: (_) => RecallDialog(deck: deck)),
                icon: const Icon(Icons.psychology_outlined),
                label: const Text('Başla'),
              ),
            ),
            _step(
              context,
              n: 3,
              title: 'Kartlar',
              subtitle: 'Hatırlayamadıkların kelime defterine soru/cevap kartı olarak eklenebilir.',
              body: null,
              action: null,
            ),
          ]),
        ),
      ),
    );
  }

  Widget _step(BuildContext context, {required int n, required String title, required String subtitle, Widget? body, Widget? action}) => Card(
        margin: const EdgeInsets.only(bottom: 12),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            CircleAvatar(radius: 14, child: Text('$n')),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: Theme.of(context).textTheme.titleMedium),
                Text(subtitle, style: Theme.of(context).textTheme.bodySmall),
                if (body != null) Padding(padding: const EdgeInsets.only(top: 8), child: body),
              ]),
            ),
            if (action != null) Padding(padding: const EdgeInsets.only(left: 12), child: action),
          ]),
        ),
      );
}

/// Hatırlama destesi: pasajın başı gösterilir, cevabı göster → derecelendir. Zayıf kalanlar sonda karta çevrilebilir.
class RecallDialog extends StatefulWidget {
  final List<Highlight> deck;
  const RecallDialog({super.key, required this.deck});

  @override
  State<RecallDialog> createState() => _RecallDialogState();
}

class _RecallDialogState extends State<RecallDialog> {
  late final List<Highlight> _queue = [...widget.deck];
  final List<Highlight> _weak = [];
  final Set<String> _picked = {};
  bool _revealed = false;
  int _done = 0;
  bool _making = false;
  String? _result;

  static String _stem(String t) {
    final flat = t.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (flat.length <= 90) return '${flat.substring(0, flat.length ~/ 2)}…';
    final cut = flat.lastIndexOf(' ', 90);
    return '${flat.substring(0, cut > 40 ? cut : 90)}…';
  }

  void _grade(HighlightReviewStore reviews, ReviewGrade g) {
    final h = _queue.first;
    reviews.review(h, g);
    setState(() {
      _queue.removeAt(0);
      if (g == ReviewGrade.again || g == ReviewGrade.hard) {
        _weak.add(h);
        _picked.add(h.id);
      }
      if (g == ReviewGrade.again) _queue.add(h);
      _done++;
      _revealed = false;
    });
  }

  Future<void> _makeCards() async {
    final app = context.read<AppState>();
    setState(() {
      _making = true;
      _result = null;
    });
    var ok = 0;
    for (final h in _weak.where((h) => _picked.contains(h.id))) {
      final r = await makeFlashcardFromHighlight(app, h);
      if (r == 'Karta eklendi') ok++;
    }
    if (mounted) {
      setState(() {
        _making = false;
        _result = '$ok kart kelime defterine eklendi.';
        _weak.clear();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final reviews = context.read<HighlightReviewStore>();
    final total = widget.deck.length;
    final cur = _queue.isEmpty ? null : _queue.first;
    Widget grade(String t, Color c, ReviewGrade g) => Expanded(child: Padding(padding: const EdgeInsets.symmetric(horizontal: 4), child: FilledButton(style: FilledButton.styleFrom(backgroundColor: c), onPressed: () => _grade(reviews, g), child: Text(t))));
    return Dialog.fullscreen(
      child: Scaffold(
        appBar: AppBar(title: const Text('Hatırla'), leading: IconButton(icon: const Icon(Icons.close), onPressed: () => Navigator.pop(context))),
        body: Padding(
          padding: const EdgeInsets.all(24),
          child: cur != null
              ? Column(children: [
                  LinearProgressIndicator(value: (_done / (total + 1)).clamp(0.0, 1.0)),
                  Expanded(
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 720),
                        child: Card(
                          elevation: 6,
                          child: InkWell(
                            onTap: () => setState(() => _revealed = true),
                            child: Padding(
                              padding: const EdgeInsets.all(28),
                              child: SingleChildScrollView(
                                child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                                  Text(_revealed ? cur.text : _stem(cur.text), style: const TextStyle(fontFamily: 'serif', fontSize: 22, height: 1.4)),
                                  const SizedBox(height: 16),
                                  if (!_revealed) const Text('Bu pasaj neyi anlatıyordu? Hangi kitaptandı? Aklından tamamlamaya çalış.', style: TextStyle(fontStyle: FontStyle.italic)),
                                  if (_revealed) ...[
                                    const Divider(height: 28),
                                    Text('${cur.bookTitle}${cur.location.isEmpty ? '' : ' · ${cur.location}'}', style: Theme.of(context).textTheme.labelLarge),
                                    if (cur.note.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: MarkdownText('✎ ${cur.note}')),
                                    TextButton(onPressed: () => openBook(context, cur.bookID, highlightId: cur.id), child: const Text('Kitapta aç')),
                                  ],
                                ]),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  _revealed
                      ? Row(children: [
                          grade('Hatırlamıyorum', const Color(0xFFFF3B30), ReviewGrade.again),
                          grade('Belirsiz', const Color(0xFFFF9500), ReviewGrade.hard),
                          grade('Hatırlıyorum', const Color(0xFF34C759), ReviewGrade.good),
                          grade('Çok net', const Color(0xFF007AFF), ReviewGrade.easy),
                        ])
                      : SizedBox(width: 280, child: FilledButton(onPressed: () => setState(() => _revealed = true), child: const Text('Cevabı göster'))),
                ])
              : Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 640),
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      const Icon(Icons.check_circle, size: 56, color: Colors.green),
                      const SizedBox(height: 8),
                      Text('Tamamlandı', style: Theme.of(context).textTheme.headlineSmall),
                      Text('$total vurgu gözden geçirildi.'),
                      if (_weak.isNotEmpty) ...[
                        const SizedBox(height: 20),
                        Align(alignment: Alignment.centerLeft, child: Text('Zayıf kalanlar — kart yapılsın mı?', style: Theme.of(context).textTheme.titleSmall)),
                        Flexible(
                          child: ListView(shrinkWrap: true, children: [
                            for (final h in _weak)
                              CheckboxListTile(
                                dense: true,
                                value: _picked.contains(h.id),
                                onChanged: (v) => setState(() => v == true ? _picked.add(h.id) : _picked.remove(h.id)),
                                title: Text(h.text, maxLines: 2, overflow: TextOverflow.ellipsis),
                                subtitle: Text(h.bookTitle),
                              ),
                          ]),
                        ),
                        const SizedBox(height: 8),
                        FilledButton.icon(
                          onPressed: _making || _picked.isEmpty ? null : _makeCards,
                          icon: _making ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.style_outlined),
                          label: Text('Seçilenlerden kart üret (${_picked.length})'),
                        ),
                      ],
                      if (_result != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(_result!)),
                      const SizedBox(height: 16),
                      FilledButton.tonal(onPressed: () => Navigator.pop(context), child: const Text('Bitir')),
                    ]),
                  ),
                ),
        ),
      ),
    );
  }
}
