import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../model/book.dart';
import '../model/vocab.dart';
import 'llm_client.dart';
import 'prompts.dart';

class StudyConcept {
  final String term, definition;
  const StudyConcept(this.term, this.definition);
}

class QuizQuestion {
  final String question, explanation;
  final List<String> options;
  final int correct;
  const QuizQuestion(this.question, this.options, this.correct, this.explanation);
}

class QAItem {
  final String question, answer;
  const QAItem(this.question, this.answer);
}

class StudyData {
  final List<String> summary;
  final List<StudyConcept> concepts;
  final List<QuizQuestion> quiz;
  final List<QAItem> qa;
  const StudyData(this.summary, this.concepts, this.quiz, this.qa);
}

/// Çalışma setindeki maddeleri "içgörü" olarak vurgulara eklerken kullanılan konum bilgisi.
class InsightTarget {
  final int? chapter, page;
  final String location;
  const InsightTarget(this.chapter, this.page, this.location);
}

/// Bölümü pekiştir: ana noktalar, kavramlar, 8 soruluk quiz, soru-cevap.
class ChapterStudyModel extends ChangeNotifier {
  final String title;
  final String _text;
  final Book book;
  final LLMConfig config;
  final String scopeKey;
  final LLMClient client;
  final ResponseCache cache;
  InsightTarget? insightTarget;

  StudyData? data;
  bool isLoading = false;
  String? error;
  String language = 'Türkçe';

  ChapterStudyModel({
    required this.title,
    required String text,
    required this.book,
    required this.config,
    required this.scopeKey,
    required this.client,
    required this.cache,
  }) : _text = text.length > 80000 ? text.substring(0, 80000) : text;

  String get _cacheKey => ResponseCache.key(['study', config.cacheID, book.id, scopeKey, language]);

  void setLanguage(String l) {
    if (l == language) return;
    language = l;
    data = null;
    notifyListeners();
  }

  /// Feynman modu: okurun kendi cümleleriyle açıklamasını teknik doğruluk açısından değerlendirir.
  Future<String> gradeFeynman(String question, String answer) => client.complete(
        config,
        system: Prompts.assistantSystem,
        user: Prompts.feynmanGrade(question, answer, _text),
        maxTokens: 1500,
      );

  Future<void> load({bool force = false}) async {
    if (isLoading) return;
    if (!force && data != null) return;
    isLoading = true;
    error = null;
    notifyListeners();
    try {
      final raw = (force ? null : cache.get(_cacheKey)) ??
          await client.complete(config, system: Prompts.assistantSystem, user: Prompts.study(_text, book.title, title, language), maxTokens: 7000);
      final parsed = parse(raw);
      if (parsed == null) {
        error = 'Yanıt okunamadı (biçim bozuk). Tekrar deneyin.';
      } else {
        cache.set(_cacheKey, raw);
        data = parsed;
      }
    } catch (e) {
      error = e is LLMException ? e.message : '$e';
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  static StudyData? parse(String raw) {
    final a = raw.indexOf('{'), b = raw.lastIndexOf('}');
    if (a < 0 || b <= a) return null;
    try {
      final obj = jsonDecode(raw.substring(a, b + 1)) as Map<String, dynamic>;
      final summary = [
        for (final s in (obj['summary'] as List? ?? []))
          if ('$s'.trim().isNotEmpty) '$s'.trim()
      ];
      final concepts = <StudyConcept>[];
      for (final c in (obj['concepts'] as List? ?? [])) {
        if (c is! Map) continue;
        final t = '${c['term'] ?? ''}'.trim(), d = '${c['definition'] ?? ''}'.trim();
        if (t.isNotEmpty && d.isNotEmpty) concepts.add(StudyConcept(t, d));
      }
      final quiz = <QuizQuestion>[];
      final rnd = Random();
      for (final q in (obj['quiz'] as List? ?? [])) {
        if (q is! Map) continue;
        final question = '${q['question'] ?? ''}'.trim();
        final opts = (q['options'] as List?)?.map((e) => '$e').toList();
        final ans = (q['answer'] as num?)?.toInt() ?? -1;
        if (question.isEmpty || opts == null || opts.length < 2 || ans < 0 || ans >= opts.length) continue;
        final order = List.generate(opts.length, (i) => i)..shuffle(rnd);
        quiz.add(QuizQuestion(question, order.map((i) => opts[i]).toList(), max(0, order.indexOf(ans)), '${q['explanation'] ?? ''}'));
      }
      final qa = <QAItem>[];
      for (final i in (obj['qa'] as List? ?? [])) {
        if (i is! Map) continue;
        final q = '${i['question'] ?? ''}'.trim(), an = '${i['answer'] ?? ''}'.trim();
        if (q.isNotEmpty && an.isNotEmpty) qa.add(QAItem(q, an));
      }
      if (summary.isEmpty && quiz.isEmpty && qa.isEmpty) return null;
      return StudyData(summary, concepts, quiz, qa);
    } catch (_) {
      return null;
    }
  }
}

class HardWord {
  final String word, pos, meaning, context;
  const HardWord(this.word, this.pos, this.meaning, this.context);
}

/// Bölümdeki zor kelimeleri anlam ve bağlamla çıkarır.
class HardWordsModel extends ChangeNotifier {
  final String title;
  final String _text;
  final Book book;
  final LLMConfig config;
  final LLMClient client;
  final ResponseCache cache;
  final String _cacheKey;

  /// Dil öğrenme modunda CEFR seviyesi; bilinen kelimeleri eleme ve işaretleme bağlantıları.
  final String? level;
  final bool Function(String)? isKnown;
  final void Function(String)? markKnown;

  List<HardWord> items = [];
  bool isLoading = true;
  String? error;

  HardWordsModel({
    required this.title,
    required String text,
    required this.book,
    required this.config,
    required String scopeKey,
    required this.client,
    required this.cache,
    this.level,
    this.isKnown,
    this.markKnown,
  })  : _text = text.length > 60000 ? text.substring(0, 60000) : text,
        _cacheKey = ResponseCache.key(['hardwords', config.cacheID, book.id, scopeKey]);

  Future<void> load() async {
    if (items.isNotEmpty) return;
    isLoading = true;
    error = null;
    notifyListeners();
    try {
      var raw = cache.get(_cacheKey);
      if (raw == null) {
        raw = await client.complete(config, system: Prompts.assistantSystem, user: Prompts.hardWords(_text, book.title, level: level), maxTokens: 3000);
        cache.set(_cacheKey, raw);
      }
      items = parse(raw).where((w) => !(isKnown?.call(w.word) ?? false)).toList();
      if (items.isEmpty) error = 'Kelime listesi çıkarılamadı, tekrar deneyin.';
    } catch (e) {
      error = e is LLMException ? e.message : '$e';
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  /// "Biliyorum": kelimeyi bilinenlere ekler ve listeden kaldırır.
  void know(HardWord w) {
    markKnown?.call(w.word);
    items = items.where((x) => x != w).toList();
    notifyListeners();
  }

  VocabDraft draft(HardWord w) => VocabDraft(w.word, w.context, book.id, book.title);

  String explanation(HardWord w) {
    var s = '**${w.word}** — ${w.pos}; ${w.meaning}';
    if (w.context.isNotEmpty) s += '\n**Bağlam:** ${w.context}';
    return s;
  }

  static final _trim = RegExp(r'^[ \t•\-*]+|[ \t•\-*]+$');

  static List<HardWord> parse(String raw) {
    final out = <HardWord>[];
    for (final line in raw.split('\n')) {
      final parts = line.split('|').map((e) => e.replaceAll(_trim, '')).toList();
      if (parts.length < 3 || parts[0].isEmpty || parts[2].isEmpty) continue;
      out.add(HardWord(parts[0], parts[1], parts[2], parts.length > 3 ? parts[3] : ''));
    }
    return out;
  }
}
