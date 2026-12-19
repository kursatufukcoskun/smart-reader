import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../ai/assistant.dart';
import '../../model/vocab.dart';
import '../shared/markdown_text.dart';

/// Seçili metin için açıklama/çeviri/izleme paneli (yan panel) ve takip sohbeti.
class AIPanel extends StatefulWidget {
  final AIAssistant ai;
  const AIPanel({super.key, required this.ai});

  @override
  State<AIPanel> createState() => _AIPanelState();
}

class _AIPanelState extends State<AIPanel> {
  static const _quickPrompts = [
    'Daha basit anlat',
    'Başka örnekle göster',
    'Kodla göster',
  ];

  final _input = TextEditingController();
  final _scroll = ScrollController();
  int _lastFollowUpCount = 0;

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _send([String? preset]) {
    final raw = preset ?? _input.text;
    final q = raw.trim();
    if (q.isEmpty || widget.ai.isStreaming) return;
    if (preset == null) _input.clear();
    widget.ai.askFollowUp(q);
  }

  String _copyAll(AIAssistant ai) {
    if (ai.followUps.isEmpty) return ai.text;
    final parts = <String>[ai.text];
    for (final m in ai.followUps) {
      if (m.text.isEmpty) continue;
      parts.add('${m.isUser ? 'Soru' : 'Yanıt'}: ${m.text}');
    }
    return parts.join('\n\n---\n\n');
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) return;
      _scroll.animateTo(
        _scroll.position.maxScrollExtent,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
      );
    });
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: widget.ai,
        builder: (context, _) {
          final ai = widget.ai;
          if (ai.followUps.length != _lastFollowUpCount) {
            _lastFollowUpCount = ai.followUps.length;
            if (_lastFollowUpCount > 0) _scrollToBottom();
          }

          final vocab = context.watch<VocabStore>();
          final draft = ai.vocabDraft;
          final added = draft != null && vocab.contains(draft);
          final scheme = Theme.of(context).colorScheme;
          final showComposer = ai.canFollowUp || ai.followUps.isNotEmpty;

          return Material(
            color: scheme.surface,
            child: Column(children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
                child: Row(children: [
                  Expanded(
                    child: Text(
                      ai.title,
                      style: Theme.of(context).textTheme.titleMedium,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (ai.isStreaming)
                    const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
                  IconButton(
                    tooltip: 'Kopyala',
                    icon: const Icon(Icons.copy, size: 20),
                    onPressed: ai.text.isEmpty ? null : () => Clipboard.setData(ClipboardData(text: _copyAll(ai))),
                  ),
                  IconButton(tooltip: 'Kapat', icon: const Icon(Icons.close), onPressed: ai.dismiss),
                ]),
              ),
              const Divider(height: 1),
              Expanded(
                child: ListView(
                  controller: _scroll,
                  padding: const EdgeInsets.all(16),
                  children: [
                    if (ai.error != null && ai.followUps.isEmpty) ...[
                      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Icon(Icons.warning_amber, color: scheme.error),
                        const SizedBox(width: 8),
                        Expanded(child: Text(ai.error!, style: TextStyle(color: scheme.error))),
                      ]),
                      TextButton.icon(
                        onPressed: ai.retry,
                        icon: const Icon(Icons.refresh),
                        label: const Text('Tekrar dene'),
                      ),
                    ],
                    if (ai.text.isNotEmpty)
                      MarkdownText(ai.text, style: Theme.of(context).textTheme.bodyLarge),
                    if (draft != null && ai.text.isNotEmpty && !ai.isStreaming) ...[
                      const SizedBox(height: 16),
                      FilledButton.tonalIcon(
                        onPressed: added ? null : () => vocab.addWord(draft, ai.text),
                        icon: Icon(added ? Icons.check_circle : Icons.add_circle_outline),
                        label: Text(added ? 'Kelime defterinde' : 'Kelime defterine ekle'),
                      ),
                    ],
                    if (ai.followUps.isNotEmpty) ...[
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 14),
                        child: Divider(height: 1),
                      ),
                      for (final msg in ai.followUps) ...[
                        if (msg.isUser)
                          Align(
                            alignment: Alignment.centerRight,
                            child: Container(
                              margin: const EdgeInsets.only(left: 32, bottom: 10),
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                              decoration: BoxDecoration(
                                color: scheme.primaryContainer,
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: SelectableText(
                                msg.text,
                                style: TextStyle(color: scheme.onPrimaryContainer, fontSize: 14),
                              ),
                            ),
                          )
                        else
                          Container(
                            width: double.infinity,
                            margin: const EdgeInsets.only(bottom: 12),
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: scheme.surfaceContainerHighest.withValues(alpha: 0.45),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: msg.text.isEmpty && ai.isStreaming
                                ? Row(children: [
                                    const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2)),
                                    const SizedBox(width: 8),
                                    Text('Yanıtlanıyor…', style: TextStyle(color: scheme.onSurfaceVariant)),
                                  ])
                                : MarkdownText(msg.text, style: Theme.of(context).textTheme.bodyMedium),
                          ),
                      ],
                      if (ai.error != null)
                        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Icon(Icons.warning_amber, color: scheme.error, size: 18),
                          const SizedBox(width: 8),
                          Expanded(child: Text(ai.error!, style: TextStyle(color: scheme.error))),
                        ]),
                    ],
                  ],
                ),
              ),
              if (showComposer) ...[
                const Divider(height: 1),
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (ai.followUps.isEmpty && !ai.isStreaming) ...[
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: [
                              for (final p in _quickPrompts) ...[
                                ActionChip(
                                  label: Text(p, style: const TextStyle(fontSize: 12)),
                                  onPressed: () => _send(p),
                                ),
                                const SizedBox(width: 6),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(height: 8),
                      ],
                      Row(children: [
                        Expanded(
                          child: TextField(
                            controller: _input,
                            minLines: 1,
                            maxLines: 3,
                            textInputAction: TextInputAction.send,
                            onSubmitted: (_) => _send(),
                            decoration: InputDecoration(
                              hintText: 'Takip sorusu sor…',
                              isDense: true,
                              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(20)),
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        IconButton(
                          tooltip: 'Gönder',
                          icon: const Icon(Icons.send_rounded),
                          color: scheme.primary,
                          onPressed: ai.isStreaming ? null : () => _send(),
                        ),
                      ]),
                    ],
                  ),
                ),
              ],
            ]),
          );
        },
      );
}
