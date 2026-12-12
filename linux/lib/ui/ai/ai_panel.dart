import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../ai/assistant.dart';
import '../../model/vocab.dart';
import '../shared/markdown_text.dart';

/// Seçili metin için açıklama/çeviri paneli (yan panel). Kelimeyse defterine ekleme düğmesi gösterir.
class AIPanel extends StatelessWidget {
  final AIAssistant ai;
  const AIPanel({super.key, required this.ai});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: ai,
        builder: (context, _) {
          final vocab = context.watch<VocabStore>();
          final draft = ai.vocabDraft;
          final added = draft != null && vocab.contains(draft);
          final scheme = Theme.of(context).colorScheme;
          return Material(
            color: scheme.surface,
            child: Column(children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
                child: Row(children: [
                  Expanded(child: Text(ai.title, style: Theme.of(context).textTheme.titleMedium, maxLines: 1, overflow: TextOverflow.ellipsis)),
                  if (ai.isStreaming) const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
                  IconButton(
                    tooltip: 'Kopyala',
                    icon: const Icon(Icons.copy, size: 20),
                    onPressed: ai.text.isEmpty ? null : () => Clipboard.setData(ClipboardData(text: ai.text)),
                  ),
                  IconButton(tooltip: 'Kapat', icon: const Icon(Icons.close), onPressed: ai.dismiss),
                ]),
              ),
              const Divider(height: 1),
              Expanded(
                child: ListView(padding: const EdgeInsets.all(16), children: [
                  if (ai.error != null)
                    Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Icon(Icons.warning_amber, color: scheme.error),
                      const SizedBox(width: 8),
                      Expanded(child: Text(ai.error!, style: TextStyle(color: scheme.error))),
                    ]),
                  if (ai.error != null) TextButton.icon(onPressed: ai.retry, icon: const Icon(Icons.refresh), label: const Text('Tekrar dene')),
                  MarkdownText(ai.text, style: Theme.of(context).textTheme.bodyLarge),
                  if (draft != null && ai.text.isNotEmpty && !ai.isStreaming) ...[
                    const SizedBox(height: 16),
                    FilledButton.tonalIcon(
                      onPressed: added ? null : () => vocab.addWord(draft, ai.text),
                      icon: Icon(added ? Icons.check_circle : Icons.add_circle_outline),
                      label: Text(added ? 'Kelime defterinde' : 'Kelime defterine ekle'),
                    ),
                  ],
                ]),
              ),
            ]),
          );
        },
      );
}
