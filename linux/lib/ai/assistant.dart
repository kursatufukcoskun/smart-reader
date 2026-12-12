import 'dart:async';

import 'package:flutter/foundation.dart';

import '../model/vocab.dart';
import 'llm_client.dart';

class AIRequest {
  final String title, system, user;
  final LLMConfig config;
  final int maxTokens;
  final String? cacheKey;
  final VocabDraft? vocab;
  const AIRequest({
    required this.title,
    required this.system,
    required this.user,
    required this.config,
    this.maxTokens = 2048,
    this.cacheKey,
    this.vocab,
  });
}

/// Seçili metin için açıklama/çeviri paneli: akışlı yanıt, önbellek ve hata/yeniden dene.
class AIAssistant extends ChangeNotifier {
  final LLMClient client;
  final ResponseCache cache;
  AIAssistant(this.client, this.cache);

  bool isPresented = false;
  String title = '';
  String text = '';
  bool isStreaming = false;
  String? error;
  VocabDraft? vocabDraft;

  StreamSubscription<String>? _sub;
  AIRequest? _last;
  int _gen = 0;

  void start(AIRequest req) {
    _sub?.cancel();
    _last = req;
    final gen = ++_gen;
    vocabDraft = req.vocab;
    title = req.title;
    text = '';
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
    _sub = client.stream(req.config, system: req.system, user: req.user, maxTokens: req.maxTokens).listen(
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

  void showError(String t, String message) {
    cancel();
    vocabDraft = null;
    title = t;
    text = '';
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
