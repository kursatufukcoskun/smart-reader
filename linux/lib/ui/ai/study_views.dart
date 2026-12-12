import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../ai/study.dart';
import '../../model/highlight.dart';
import '../../model/vocab.dart';
import '../shared/markdown_text.dart';

/// Bölümü pekiştir: ana noktalar, kavramlar, quiz, soru-cevap.
class ChapterStudyView extends StatefulWidget {
  final ChapterStudyModel model;
  final VoidCallback onClose;
  const ChapterStudyView({super.key, required this.model, required this.onClose});

  @override
  State<ChapterStudyView> createState() => _ChapterStudyViewState();
}

class _ChapterStudyViewState extends State<ChapterStudyView> with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 4, vsync: this);
  final Map<int, int> _answers = {};

  ChapterStudyModel get m => widget.model;

  @override
  void initState() {
    super.initState();
    m.load();
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: m,
        builder: (context, _) => Material(
          color: Theme.of(context).colorScheme.surface,
          child: Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 8, 0),
              child: Row(children: [
                Expanded(child: Text('Pekiştir: ${m.title}', style: Theme.of(context).textTheme.titleMedium, maxLines: 1, overflow: TextOverflow.ellipsis)),
                DropdownButton<String>(
                  value: m.language,
                  underline: const SizedBox(),
                  items: const [DropdownMenuItem(value: 'Türkçe', child: Text('Türkçe')), DropdownMenuItem(value: 'English', child: Text('English'))],
                  onChanged: (v) {
                    if (v == null) return;
                    m.setLanguage(v);
                    m.load();
                  },
                ),
                IconButton(tooltip: 'Yenile', icon: const Icon(Icons.refresh), onPressed: m.isLoading ? null : () => m.load(force: true)),
                IconButton(tooltip: 'Kapat', icon: const Icon(Icons.close), onPressed: widget.onClose),
              ]),
            ),
            TabBar(controller: _tabs, tabs: const [Tab(text: 'Özet'), Tab(text: 'Kavramlar'), Tab(text: 'Quiz'), Tab(text: 'Soru-cevap')]),
            Expanded(
              child: m.isLoading
                  ? const Center(child: CircularProgressIndicator())
                  : m.error != null
                      ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(m.error!)))
                      : m.data == null
                          ? const SizedBox()
                          : TabBarView(controller: _tabs, children: [_summary(m.data!), _concepts(m.data!), _quiz(m.data!), _qa(m.data!)]),
            ),
          ]),
        ),
      );

  void _addInsight(String text) {
    final t = m.insightTarget;
    if (t == null) return;
    final n = context.read<HighlightStore>().addInsights([text], bookID: m.book.id, bookTitle: m.book.title, chapter: t.chapter, page: t.page, location: t.location);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(n > 0 ? 'Vurgulara eklendi' : 'Zaten ekli')));
  }

  Widget _summary(StudyData d) => ListView(padding: const EdgeInsets.all(16), children: [
        for (final s in d.summary)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('• '),
              Expanded(child: MarkdownText(s)),
              IconButton(tooltip: 'Vurgulara ekle', visualDensity: VisualDensity.compact, icon: const Icon(Icons.auto_awesome, size: 18), onPressed: () => _addInsight(s)),
            ]),
          ),
      ]);

  Widget _concepts(StudyData d) {
    final vocab = context.read<VocabStore>();
    return ListView(padding: const EdgeInsets.all(16), children: [
      for (final c in d.concepts)
        Card(
          child: ListTile(
            title: Text(c.term, style: const TextStyle(fontWeight: FontWeight.bold)),
            subtitle: MarkdownText(c.definition),
            trailing: Wrap(children: [
              IconButton(tooltip: 'Vurgulara ekle', icon: const Icon(Icons.auto_awesome, size: 18), onPressed: () => _addInsight('${c.term}: ${c.definition}')),
              IconButton(
                tooltip: 'Tekrar kartı yap',
                icon: const Icon(Icons.style_outlined, size: 18),
                onPressed: () {
                  final ok = vocab.addCard('${c.term} nedir?', c.definition, '', m.book.id, m.book.title);
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(ok ? 'Karta eklendi' : 'Zaten ekli')));
                },
              ),
            ]),
          ),
        ),
    ]);
  }

  Widget _quiz(StudyData d) {
    final vocab = context.read<VocabStore>();
    final score = _answers.entries.where((e) => d.quiz[e.key].correct == e.value).length;
    return ListView(padding: const EdgeInsets.all(16), children: [
      if (_answers.length == d.quiz.length && d.quiz.isNotEmpty)
        Padding(padding: const EdgeInsets.only(bottom: 12), child: Text('Skor: $score / ${d.quiz.length}', style: Theme.of(context).textTheme.titleMedium)),
      for (var i = 0; i < d.quiz.length; i++) _question(i, d.quiz[i], vocab),
    ]);
  }

  Widget _question(int i, QuizQuestion q, VocabStore vocab) {
    final picked = _answers[i];
    final scheme = Theme.of(context).colorScheme;
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          MarkdownText('${i + 1}. ${q.question}', style: const TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          for (var j = 0; j < q.options.length; j++)
            ListTile(
              dense: true,
              enabled: picked == null,
              tileColor: picked == null ? null : (j == q.correct ? Colors.green.withValues(alpha: 0.2) : (j == picked ? scheme.errorContainer : null)),
              leading: Text(String.fromCharCode(65 + j)),
              title: Text(q.options[j]),
              onTap: () {
                setState(() => _answers[i] = j);
                if (j != q.correct) {
                  vocab.addCard(q.question, '${q.options[q.correct]}\n${q.explanation}', '', m.book.id, m.book.title);
                }
              },
            ),
          if (picked != null) Padding(padding: const EdgeInsets.only(top: 8), child: MarkdownText(q.explanation)),
        ]),
      ),
    );
  }

  Widget _qa(StudyData d) => ListView(padding: const EdgeInsets.all(16), children: [
        for (final item in d.qa)
          Card(
            child: ExpansionTile(
              title: Text(item.question),
              childrenPadding: const EdgeInsets.all(16),
              expandedCrossAxisAlignment: CrossAxisAlignment.start,
              children: [MarkdownText(item.answer)],
            ),
          ),
      ]);
}

/// Bölümdeki zor kelimeler: tek tek ya da hepsi defterine eklenir.
class HardWordsView extends StatefulWidget {
  final HardWordsModel model;
  final VoidCallback onClose;
  const HardWordsView({super.key, required this.model, required this.onClose});

  @override
  State<HardWordsView> createState() => _HardWordsViewState();
}

class _HardWordsViewState extends State<HardWordsView> {
  HardWordsModel get m => widget.model;

  @override
  void initState() {
    super.initState();
    m.load();
  }

  @override
  Widget build(BuildContext context) {
    final vocab = context.watch<VocabStore>();
    return ListenableBuilder(
      listenable: m,
      builder: (context, _) => Material(
        color: Theme.of(context).colorScheme.surface,
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
            child: Row(children: [
              Expanded(child: Text(m.title, style: Theme.of(context).textTheme.titleMedium, maxLines: 1, overflow: TextOverflow.ellipsis)),
              if (m.items.isNotEmpty)
                TextButton(
                  onPressed: () {
                    for (final w in m.items) {
                      final d = m.draft(w);
                      if (!vocab.contains(d)) vocab.addWord(d, m.explanation(w));
                    }
                  },
                  child: const Text('Hepsini ekle'),
                ),
              IconButton(tooltip: 'Kapat', icon: const Icon(Icons.close), onPressed: widget.onClose),
            ]),
          ),
          const Divider(height: 1),
          Expanded(
            child: m.isLoading
                ? const Center(child: CircularProgressIndicator())
                : m.error != null
                    ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(m.error!)))
                    : ListView(children: [
                        for (final w in m.items)
                          ListTile(
                            title: Text(w.word, style: const TextStyle(fontWeight: FontWeight.bold)),
                            subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text('${w.pos} · ${w.meaning}'),
                              if (w.context.isNotEmpty) highlightedWordInContext(w.context, w.word, Theme.of(context).textTheme.bodySmall!),
                            ]),
                            trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                              if (m.markKnown != null) IconButton(tooltip: 'Biliyorum (bir daha gösterme)', icon: const Icon(Icons.done_all), onPressed: () => m.know(w)),
                              vocab.contains(m.draft(w))
                                  ? const Padding(padding: EdgeInsets.all(8), child: Icon(Icons.check_circle, color: Colors.green))
                                  : IconButton(icon: const Icon(Icons.add_circle_outline), onPressed: () => vocab.addWord(m.draft(w), m.explanation(w))),
                            ]),
                          ),
                      ]),
          ),
        ]),
      ),
    );
  }
}
