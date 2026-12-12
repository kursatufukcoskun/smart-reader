import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../ai/book_chat.dart';
import '../../ai/prompts.dart';
import '../shared/markdown_text.dart';

/// Kitapla sohbet: yalnızca okunan kısım bağlam olarak gönderilir.
class ChatView extends StatefulWidget {
  final ChatModel chat;
  final VoidCallback onClose;
  const ChatView({super.key, required this.chat, required this.onClose});

  @override
  State<ChatView> createState() => _ChatViewState();
}

class _ChatViewState extends State<ChatView> {
  final _input = TextEditingController();
  final _scroll = ScrollController();

  ChatModel get chat => widget.chat;

  @override
  void initState() {
    super.initState();
    chat.addListener(_onChat);
    _boot();
  }

  Future<void> _boot() async {
    await chat.refreshContext();
    final p = chat.pendingPrompt;
    if (p != null) {
      chat.pendingPrompt = null;
      chat.send(p);
    }
  }

  void _onChat() {
    if (_scroll.hasClients) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scroll.hasClients) _scroll.jumpTo(_scroll.position.maxScrollExtent);
      });
    }
  }

  @override
  void dispose() {
    chat.removeListener(_onChat);
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _send([String? text]) {
    final t = text ?? _input.text;
    chat.send(t);
    _input.clear();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ListenableBuilder(
      listenable: chat,
      builder: (context, _) => Material(
        color: scheme.surface,
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 8, 4),
            child: Row(children: [
              Expanded(child: Text('Kitapla sohbet', style: Theme.of(context).textTheme.titleMedium)),
              SegmentedButton<ChatTier>(
                showSelectedIcon: false,
                style: const ButtonStyle(visualDensity: VisualDensity.compact),
                segments: [for (final t in ChatTier.values) ButtonSegment(value: t, label: Text(t.title))],
                selected: {chat.tier},
                onSelectionChanged: (s) => chat.setTier(s.first),
              ),
              IconButton(tooltip: 'Temizle', icon: const Icon(Icons.delete_sweep_outlined), onPressed: chat.clear),
              IconButton(tooltip: 'Kapat', icon: const Icon(Icons.close), onPressed: widget.onClose),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                chat.isLoadingContext
                    ? 'Bağlam hazırlanıyor…'
                    : chat.info.words == 0
                        ? 'Okunan kısım bağlam olarak gönderilir.'
                        : '${chat.info.label} · ~${chat.info.words} kelime bağlam${chat.info.truncated ? ' (kısaltıldı)' : ''}',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          ),
          const Divider(height: 8),
          Expanded(
            child: chat.messages.isEmpty
                ? ListView(padding: const EdgeInsets.all(16), children: [
                    const Text('Okuduğun kısım hakkında soru sor. Henüz okumadığın yerleri bilmez, spoiler vermez.'),
                    const SizedBox(height: 12),
                    Wrap(spacing: 8, runSpacing: 8, children: [
                      ActionChip(label: const Text('Şimdiye kadar ne oldu?'), onPressed: () => _send(Prompts.recap)),
                      ActionChip(label: const Text('Karakter / kavram rehberi'), onPressed: () => _send(Prompts.cast)),
                    ]),
                  ])
                : ListView(
                    controller: _scroll,
                    padding: const EdgeInsets.all(12),
                    children: [for (final m in chat.messages) _bubble(context, m)],
                  ),
          ),
          if (chat.error != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: Row(children: [
                Expanded(child: Text(chat.error!, style: TextStyle(color: scheme.error))),
                TextButton(onPressed: chat.retry, child: const Text('Tekrar')),
              ]),
            ),
          Padding(
            padding: const EdgeInsets.all(8),
            child: Row(children: [
              Expanded(
                child: TextField(
                  controller: _input,
                  minLines: 1,
                  maxLines: 4,
                  textInputAction: TextInputAction.send,
                  onSubmitted: (_) => _send(),
                  decoration: const InputDecoration(hintText: 'Bir soru sor…', border: OutlineInputBorder(), isDense: true),
                ),
              ),
              const SizedBox(width: 8),
              chat.isStreaming
                  ? IconButton.filledTonal(onPressed: chat.stop, icon: const Icon(Icons.stop))
                  : IconButton.filled(onPressed: chat.isLoadingContext ? null : _send, icon: const Icon(Icons.send)),
            ]),
          ),
        ]),
      ),
    );
  }

  Widget _bubble(BuildContext context, ChatMessage m) {
    final scheme = Theme.of(context).colorScheme;
    final color = m.isUser ? scheme.primaryContainer : scheme.surfaceContainerHighest;
    return Align(
      alignment: m.isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 4),
        padding: const EdgeInsets.all(12),
        constraints: const BoxConstraints(maxWidth: 520),
        decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(14)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          m.text.isEmpty ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)) : MarkdownText(m.text),
          if (!m.isUser && m.text.isNotEmpty && !chat.isStreaming)
            Row(mainAxisSize: MainAxisSize.min, children: [
              IconButton(
                tooltip: 'Kopyala',
                visualDensity: VisualDensity.compact,
                iconSize: 18,
                icon: const Icon(Icons.copy),
                onPressed: () => Clipboard.setData(ClipboardData(text: m.text)),
              ),
              if (chat.saveNote != null)
                IconButton(
                  tooltip: 'Nota kaydet',
                  visualDensity: VisualDensity.compact,
                  iconSize: 18,
                  icon: const Icon(Icons.bookmark_add_outlined),
                  onPressed: () => chat.saveNote!(m.text),
                ),
            ]),
        ]),
      ),
    );
  }
}
