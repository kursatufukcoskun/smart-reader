import 'dart:async';

import 'package:flutter/foundation.dart';

import '../model/vocab.dart';
import 'llm_client.dart';
import 'prompts.dart';

class AIRequest {
  final String title, system, user;
  final LLMConfig config;
  final int maxTokens;
  final String? cacheKey;
  final VocabDraft? vocab;
  final String? imageBase64;
  final String imageMime;
  const AIRequest({
    required this.title,
    required this.system,
    required this.user,
    required this.config,
    this.maxTokens = 2048,
    this.cacheKey,
    this.vocab,
    this.imageBase64,
    this.imageMime = 'image/png',
  });
}

class AIFollowUp {
  final bool isUser;
  String text;
  AIFollowUp({required this.isUser, required this.text});
}

/// Seçili metin için açıklama/çeviri paneli: akışlı yanıt, takip sohbeti, önbellek ve hata/yeniden dene.
class AIAssistant extends ChangeNotifier {
  final LLMClient client;
  final ResponseCache cache;
  AIAssistant(this.client, this.cache);

  bool isPresented = false;
  String title = '';
  String text = '';
  List<AIFollowUp> followUps = [];
  bool isStreaming = false;
  String? error;
  VocabDraft? vocabDraft;

  StreamSubscription<String>? _sub;
  AIRequest? _last;
  int _gen = 0;

  bool get canFollowUp => _last != null && text.isNotEmpty && error == null;

  void start(AIRequest req) {
    _sub?.cancel();
    _last = req;
    final gen = ++_gen;
    vocabDraft = req.vocab;
    title = req.title;
    text = '';
    followUps = [];
    error = null;
    isPresented = true;

    final key = req.cacheKey;
    if (key != null) {
      final cached = cache.get(key);
      if (cached != null) {
        text = cached;
        isStreaming = false;
        notifyListeners();
        return;
      }
    }
    isStreaming = true;
    notifyListeners();
    final sb = StringBuffer();
    _sub = client
        .stream(req.config, system: req.system, user: req.user, maxTokens: req.maxTokens, imageBase64: req.imageBase64, imageMime: req.imageMime)
        .listen(
      (chunk) {
        if (gen != _gen) return;
        sb.write(chunk);
        text = sb.toString();
        notifyListeners();
      },
      onError: (Object e) {
        if (gen != _gen) return;
        error = e is LLMException ? e.message : '$e';
        isStreaming = false;
        notifyListeners();
      },
      onDone: () {
        if (gen != _gen) return;
        final s = sb.toString();
        if (key != null && s.isNotEmpty) cache.set(key, s);
        isStreaming = false;
        notifyListeners();
      },
      cancelOnError: true,
    );
  }

  /// Mevcut açıklama/izleme bağlamında takip sorusu sorar.
  void askFollowUp(String question) {
    final trimmed = question.trim();
    final req = _last;
    if (trimmed.isEmpty || isStreaming || req == null || text.isEmpty) return;

    _sub?.cancel();
    final gen = ++_gen;
    error = null;
    followUps = [...followUps, AIFollowUp(isUser: true, text: trimmed)];
    final turns = <ChatTurn>[
      ChatTurn(true, req.user),
      ChatTurn(false, text),
      for (final m in followUps)
        if (m.text.isNotEmpty) ChatTurn(m.isUser, m.text),
    ];
    final reply = AIFollowUp(isUser: false, text: '');
    followUps = [...followUps, reply];
    isStreaming = true;
    notifyListeners();

    final sb = StringBuffer();
    _sub = client.streamChat(req.config, system: Prompts.technicalSystem, context: '', turns: turns, maxTokens: req.maxTokens).listen(
      (chunk) {
        if (gen != _gen) return;
        sb.write(chunk);
        reply.text = sb.toString();
        notifyListeners();
      },
      onError: (Object e) {
        if (gen != _gen) return;
        error = e is LLMException ? e.message : '$e';
        if (reply.text.isEmpty) followUps = followUps.where((x) => !identical(x, reply)).toList();
        isStreaming = false;
        notifyListeners();
      },
      onDone: () {
        if (gen != _gen) return;
        isStreaming = false;
        notifyListeners();
      },
      cancelOnError: true,
    );
  }

  void showError(String t, String message) {
    cancel();
    _last = null;
    vocabDraft = null;
    title = t;
    text = '';
    followUps = [];
    error = message;
    isPresented = true;
    notifyListeners();
  }

  void retry() {
    final r = _last;
    if (r != null) start(r);
  }

  void dismiss() {
    isPresented = false;
    cancel();
    notifyListeners();
  }

  void cancel() {
    _gen++;
    _sub?.cancel();
    _sub = null;
    isStreaming = false;
  }
}
