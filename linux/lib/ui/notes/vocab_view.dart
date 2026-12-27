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
import '../../model/vocab.dart';
import '../../model/vocab_recall.dart';
import '../ai/ai_panel.dart';
import '../shared/markdown_text.dart';
import '../shared/pronounce.dart';

/// Kelime defteri: Leitner (0–5 kutu) aralıklı tekrar, Anki uyumlu dışa aktarma, bugünkü kelimelerle hikâye.
class VocabView extends StatefulWidget {
  const VocabView({super.key});

  @override
  State<VocabView> createState() => _VocabViewState();
}

class _VocabViewState extends State<VocabView> {
  String _search = '';
  bool _onlyDue = false;
  AIAssistant? _ai;

  @override
  void dispose() {
    _ai?.dispose();
    super.dispose();
  }

  Future<void> _export(VocabStore vocab) async {
    final messenger = ScaffoldMessenger.of(context);
    final dir = await getDownloadsDirectory() ?? await getApplicationDocumentsDirectory();
    final f = File(p.join(dir.path, 'kelime-defteri.txt'));
    final t = vocab.exportText();
    await f.writeAsString(t);
    await Clipboard.setData(ClipboardData(text: t));
    messenger.showSnackBar(SnackBar(content: Text('Anki için kaydedildi: ${f.path}')));
  }

  void _story(VocabStore vocab) {
    final app = context.read<AppState>();
    final words = (vocab.items.where((e) => e.isDue && !e.isCard).toList()..sort((a, b) => a.dueAt.compareTo(b.dueAt))).take(15).toList();
    if (words.length < 3) return;
    final (prov, model) = app.settings.state.config(LLMTier.smart);
    _ai ??= app.newAssistant();
    _ai!.start(AIRequest(
      title: 'Bugünkü kelimelerle hikâye',
      system: Prompts.assistantSystem,
      user: Prompts.vocabStory([for (final w in words) (w.word, w.gloss)]),
      config: LLMConfig(prov, model),
    ));
    showDialog<void>(context: context, builder: (_) => Dialog(child: SizedBox(width: 640, height: 600, child: AIPanel(ai: _ai!))));
  }

  @override
  Widget build(BuildContext context) {
    final vocab = context.watch<VocabStore>();
    final q = _search.toLowerCase();
    final filtered = vocab.items
        .where((e) => (!_onlyDue || e.isDue) && (q.isEmpty || e.word.toLowerCase().contains(q) || e.gloss.toLowerCase().contains(q) || e.bookTitle.toLowerCase().contains(q)))
        .toList();
    final due = vocab.dueCount;
    final storyWords = vocab.items.where((e) => e.isDue && !e.isCard).length;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Kelime defteri', style: TextStyle(fontWeight: FontWeight.bold)),
        actions: [
          SizedBox(
            width: 240,
            child: TextField(decoration: const InputDecoration(hintText: 'Kelime, anlam veya kitap ara', prefixIcon: Icon(Icons.search), border: InputBorder.none), onChanged: (v) => setState(() => _search = v)),
          ),
          FilterChip(label: Text('Vadesi gelen ($due)'), selected: _onlyDue, onSelected: (v) => setState(() => _onlyDue = v)),
          IconButton(tooltip: 'Bugünkü kelimelerle hikâye', icon: const Icon(Icons.auto_stories), onPressed: storyWords >= 3 ? () => _story(vocab) : null),
          IconButton(tooltip: 'Anki için dışa aktar', icon: const Icon(Icons.ios_share), onPressed: vocab.items.isEmpty ? null : () => _export(vocab)),
          const SizedBox(width: 8),
        ],
      ),
      floatingActionButton: due > 0
          ? FloatingActionButton.extended(
              onPressed: () => showDialog<void>(context: context, barrierDismissible: false, builder: (_) => const ReviewDialog()),
              icon: const Icon(Icons.school),
              label: Text('Tekrar ($due)'),
            )
          : null,
      body: vocab.items.isEmpty
          ? const Center(child: Text('Defter boş. Okurken bir kelimeyi seçip “Açıkla” de ve deftere ekle.'))
          : filtered.isEmpty
              ? const Center(child: Text('Eşleşen kelime yok'))
              : ListView(padding: const EdgeInsets.all(16), children: [
                  for (final e in filtered)
                    Card(
                      child: ListTile(
                        leading: CircleAvatar(radius: 14, child: Text('${e.box}', style: const TextStyle(fontSize: 12))),
                        title: Text(e.word, style: TextStyle(fontWeight: FontWeight.bold, fontSize: e.isCard ? 14 : 17)),
                        subtitle: Text('${e.gloss}\n${e.bookTitle}${e.isDue ? ' · ⏰ tekrar zamanı' : ''}', maxLines: 3, overflow: TextOverflow.ellipsis),
                        isThreeLine: true,
                        onTap: () => showDialog<void>(context: context, builder: (_) => _EntryDialog(entry: e)),
                        trailing: IconButton(icon: const Icon(Icons.delete_outline), onPressed: () => vocab.deleteIds([e.id])),
                      ),
                    ),
                ]),
    );
  }
}

class _EntryDialog extends StatelessWidget {
  final VocabEntry entry;
  const _EntryDialog({required this.entry});

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Row(children: [Expanded(child: Text(entry.word)), if (!entry.isCard) PronounceButton(entry.word, entry.paragraph)]),
        content: SizedBox(
          width: 520,
          child: SingleChildScrollView(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (!entry.isCard && entry.snippet.isNotEmpty) highlightedWordInContext(entry.snippet, entry.word, Theme.of(context).textTheme.bodyMedium!),
              const SizedBox(height: 12),
              MarkdownText(entry.explanation),
              const SizedBox(height: 12),
              Text('Kutu ${entry.box} · ${entry.reviews} tekrar · ${entry.bookTitle}', style: Theme.of(context).textTheme.labelSmall),
              if (!entry.isCard)
                if (context.read<EncounterStore>().summary(entry.id) case final seen?)
                  Padding(padding: const EdgeInsets.only(top: 4), child: Text(seen, style: Theme.of(context).textTheme.labelSmall)),
            ]),
          ),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Kapat'))],
      );
}

/// Vadesi gelen kartları tek tek tekrar ettirir (Bilmiyorum / Zor / Biliyorum / Kolay).
class ReviewDialog extends StatefulWidget {
  const ReviewDialog({super.key});

  @override
  State<ReviewDialog> createState() => _ReviewDialogState();
}

class _ReviewDialogState extends State<ReviewDialog> {
  late List<String> _queue;
  bool _showBack = false;
  int _total = 0, _done = 0;

  @override
  void initState() {
    super.initState();
    final vocab = context.read<VocabStore>();
    _queue = (vocab.items.where((e) => e.isDue).toList()..shuffle()).map((e) => e.id).toList();
    _total = _queue.length;
  }

  void _grade(VocabStore vocab, VocabEntry cur, ReviewGrade g) {
    vocab.review(cur.id, g);
    setState(() {
      if (g == ReviewGrade.again) {
        _queue = [..._queue.skip(1), cur.id];
      } else {
        _queue = _queue.skip(1).toList();
        _done++;
      }
      _showBack = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final vocab = context.watch<VocabStore>();
    final cur = _queue.isEmpty ? null : vocab.items.where((e) => e.id.toUpperCase() == _queue.first.toUpperCase()).firstOrNull;
    Widget grade(String t, Color c, ReviewGrade g) => Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: FilledButton(
              style: FilledButton.styleFrom(backgroundColor: c, padding: const EdgeInsets.symmetric(vertical: 14)),
              onPressed: () => _grade(vocab, cur, g),
              child: Column(mainAxisSize: MainAxisSize.min, children: [Text(t), Text(vocab.previewInterval(cur!, g), style: const TextStyle(fontSize: 11, fontWeight: FontWeight.normal))]),
            ),
          ),
        );
    return Dialog.fullscreen(
      child: Scaffold(
        appBar: AppBar(title: const Text('Tekrar'), leading: IconButton(icon: const Icon(Icons.close), onPressed: () => Navigator.pop(context))),
        body: Padding(
          padding: const EdgeInsets.all(24),
          child: cur == null
              ? Center(
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    const Icon(Icons.check_circle, size: 64, color: Colors.green),
                    const SizedBox(height: 12),
                    Text('Tamamlandı', style: Theme.of(context).textTheme.headlineSmall),
                    Text('$_done kart çalışıldı. Gerisi zamanı gelince tekrar çıkar.'),
                    const SizedBox(height: 16),
                    FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Bitir')),
                  ]),
                )
              : Column(children: [
                  LinearProgressIndicator(value: _done / (_total == 0 ? 1 : _total)),
                  Expanded(
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 720),
                        child: Card(
                          elevation: 6,
                          child: InkWell(
                            onTap: () => setState(() => _showBack = true),
                            child: Padding(
                              padding: const EdgeInsets.all(28),
                              child: SingleChildScrollView(
                                child: Column(mainAxisSize: MainAxisSize.min, children: [
                                  Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                                    Flexible(child: Text(cur.word, textAlign: TextAlign.center, style: TextStyle(fontFamily: 'serif', fontSize: cur.isCard ? 26 : 40, fontWeight: FontWeight.bold))),
                                    if (!cur.isCard) PronounceButton(cur.word, cur.paragraph),
                                  ]),
                                  if (!cur.isCard) ...[
                                    const SizedBox(height: 16),
                                    highlightedWordInContext(cur.snippet, cur.word, const TextStyle(fontFamily: 'serif', fontSize: 18)),
                                  ],
                                  if (_showBack) ...[const Divider(height: 32), MarkdownText(cur.explanation, style: const TextStyle(fontSize: 18, height: 1.4))],
                                ]),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  _showBack
                      ? Row(children: [
                          grade('Bilmiyorum', const Color(0xFFFF3B30), ReviewGrade.again),
                          grade('Zor', const Color(0xFFFF9500), ReviewGrade.hard),
                          grade('Biliyorum', const Color(0xFF34C759), ReviewGrade.good),
                          grade('Kolay', const Color(0xFF007AFF), ReviewGrade.easy),
                        ])
                      : SizedBox(width: 280, child: FilledButton(onPressed: () => setState(() => _showBack = true), child: const Text('Cevabı göster'))),
                ]),
        ),
      ),
    );
  }
}
