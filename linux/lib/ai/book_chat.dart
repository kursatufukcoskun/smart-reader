import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../model/enums.dart';
import '../model/settings.dart';
import '../model/synced_store.dart';
import 'llm_client.dart';
import 'prompts.dart';

class BookContext {
  final String text;
  final int words;
  final bool truncated;
  final String label;
  const BookContext(this.text, this.words, this.truncated, this.label);

  static const empty = BookContext('', 0, false, '');

  static BookContext assemble(List<(String, String)> sections, int budget, String label) {
    final sb = StringBuffer();
    for (final (title, body) in sections) {
      if (body.isNotEmpty) sb.write('\n\n=== $title ===\n$body');
    }
    var out = sb.toString();
    var truncated = false;
    if (out.length > budget) {
      truncated = true;
      out = '[… önceki kısımlar uzunluk nedeniyle çıkarıldı …]\n${out.substring(out.length - budget)}';
    }
    final words = out.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).length;
    return BookContext(out, words, truncated, label);
  }
}

class ChatMessage {
  final String id = newId();
  final bool isUser;
  String text;
  ChatMessage(this.isUser, this.text);
}

enum ChatTier {
  fast('Hızlı'),
  smart('Güçlü');

  final String title;
  const ChatTier(this.title);
}

/// "Kitapla sohbet": yalnızca okunan kısım bağlam olarak gönderilir (spoiler yok).
class ChatModel extends ChangeNotifier {
  final ReaderSettings settings;
  final LLMClient client;
  final String bookTitle;
  ChatModel(this.settings, this.client, this.bookTitle);

  void Function(String)? saveNote;
  String? pendingPrompt;
  Future<BookContext> Function(int budget)? contextProvider;

  final List<ChatMessage> messages = [];
  bool isStreaming = false;
  bool isLoadingContext = false;
  String? error;
  BookContext info = BookContext.empty;
  ChatTier tier = ChatTier.smart;

  StreamSubscription<String>? _sub;
  String? _lastFailed;

  int get _budget => settings.state.provider == LLMProvider.gemini ? 1800000 : 450000;

  void setTier(ChatTier t) {
    tier = t;
    notifyListeners();
  }

  Future<void> refreshContext() async {
    if (isStreaming) return;
    isLoadingContext = true;
    notifyListeners();
    info = await contextProvider?.call(_budget) ?? BookContext.empty;
    isLoadingContext = false;
    notifyListeners();
  }

  void send(String raw) {
    final text = raw.trim();
    if (text.isEmpty || isStreaming) return;
    if (info.text.isEmpty) {
      error = 'Okunan kısımdan metin çıkarılamadı (taranmış PDF olabilir).';
      notifyListeners();
      return;
    }
    error = null;
    final reply = ChatMessage(false, '');
    messages
      ..add(ChatMessage(true, text))
      ..add(reply);
    final turns = messages.take(messages.length - 1).map((m) => ChatTurn(m.isUser, m.text)).toList();
    final (prov, model) = settings.state.config(tier == ChatTier.fast ? LLMTier.fast : LLMTier.smart);
    final ctx = 'Aşağıda kitabın, kullanıcının şu ana kadar okuduğu kısmı var:\n<kitap>${info.text}\n</kitap>';
    isStreaming = true;
    notifyListeners();

    final acc = StringBuffer();
    void finish() {
      if (acc.isEmpty) {
        messages.removeWhere((m) => m.id == reply.id);
        if (messages.isNotEmpty && messages.last.isUser) {
          _lastFailed = messages.last.text;
          messages.removeLast();
        }
      }
      isStreaming = false;
      notifyListeners();
    }

    _sub = client.streamChat(LLMConfig(prov, model), system: Prompts.chatSystem(bookTitle), context: ctx, turns: turns).listen(
      (chunk) {
        acc.write(chunk);
        reply.text = acc.toString();
        notifyListeners();
      },
      onError: (Object e) {
        error = e is LLMException ? e.message : '$e';
        finish();
      },
      onDone: finish,
      cancelOnError: true,
    );
  }

  void retry() {
    final q = _lastFailed;
    if (q == null) return;
    _lastFailed = null;
    send(q);
  }

  void stop() {
    _sub?.cancel();
    isStreaming = false;
    notifyListeners();
  }

  void clear() {
    _sub?.cancel();
    isStreaming = false;
    messages.clear();
    error = null;
    notifyListeners();
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }
}

int clampInt(int v, int lo, int hi) => math.max(lo, math.min(v, hi));
