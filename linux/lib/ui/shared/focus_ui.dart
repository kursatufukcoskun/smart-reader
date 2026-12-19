import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../ai/assistant.dart';
import '../../ai/llm_client.dart';
import '../../ai/prompts.dart';
import '../../app/app_state.dart';
import '../../core/iso_date.dart';
import '../../model/enums.dart';
import '../../model/focus.dart';
import '../../model/reading_tracker.dart';
import '../../model/settings.dart';
import '../ai/ai_panel.dart';

/// Uygulama çapında odak oturumu bildirimleri (bitiş özeti, mola bitti).
class FocusHost extends StatefulWidget {
  final GlobalKey<NavigatorState> navigatorKey;
  final Widget child;
  const FocusHost({super.key, required this.navigatorKey, required this.child});

  @override
  State<FocusHost> createState() => _FocusHostState();
}

class _FocusHostState extends State<FocusHost> {
  late final FocusController focus = context.read<AppState>().focus;
  bool _showing = false;

  @override
  void initState() {
    super.initState();
    focus.addListener(_onFocus);
  }

  @override
  void dispose() {
    focus.removeListener(_onFocus);
    super.dispose();
  }

  void _onFocus() {
    final ctx = widget.navigatorKey.currentContext;
    if (ctx == null || _showing) return;
    final s = focus.finished;
    if (s != null) {
      focus.ackFinished();
      _showing = true;
      showDialog<void>(context: ctx, builder: (_) => FocusSummaryDialog(session: s)).whenComplete(() => _showing = false);
    } else if (focus.breakFinished) {
      focus.ackBreak();
      _showing = true;
      showDialog<bool>(
        context: ctx,
        builder: (c) => AlertDialog(
          title: const Text('Mola bitti'),
          content: const Text('Yeni bir odak oturumuna hazır mısın?'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Şimdilik değil')),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: Text('${focus.focusMinutes} dk başlat')),
          ],
        ),
      ).then((v) {
        _showing = false;
        if (v == true) focus.start(minutes: focus.focusMinutes, breakMin: focus.breakMinutes);
      });
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class FocusSummaryDialog extends StatefulWidget {
  final FocusSession session;
  const FocusSummaryDialog({super.key, required this.session});

  @override
  State<FocusSummaryDialog> createState() => _FocusSummaryDialogState();
}

class _FocusSummaryDialogState extends State<FocusSummaryDialog> {
  late final AIAssistant ai = context.read<AppState>().newAssistant();
  bool _showAi = false;

  @override
  void dispose() {
    ai.dispose();
    super.dispose();
  }

  void _recap() {
    final app = context.read<AppState>();
    final s = widget.session;
    final start = IsoDate.parse(s.start);
    final hl = app.highlights.items.where((h) => !h.isInsight && (s.bookID == null || h.bookID.toUpperCase() == s.bookID!.toUpperCase()) && IsoDate.parse(h.createdAt).isAfter(start.subtract(const Duration(minutes: 1)))).toList();
    final sb = StringBuffer();
    for (final h in hl) {
      sb.write('- "${h.text.replaceAll('\n', ' ')}"');
      if (h.note.isNotEmpty) sb.write(' — not: ${h.note}');
      sb.write('\n');
    }
    final title = s.bookID == null ? 'Kitap' : (app.library.book(s.bookID!)?.title ?? 'Kitap');
    final (prov, model) = app.settings.state.config(LLMTier.fast);
    setState(() => _showAi = true);
    ai.start(AIRequest(
      title: 'Oturum özeti',
      system: Prompts.summarySystem,
      user: Prompts.focusRecap(title, s.minutes, sb.toString()),
      config: LLMConfig(prov, model),
      maxTokens: 1024,
    ));
  }

  Widget _tile(String v, String l) => Expanded(
        child: Card(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 14),
            child: Column(children: [Text(v, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w600)), Text(l, style: Theme.of(context).textTheme.bodySmall)]),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final s = widget.session;
    final focus = context.read<AppState>().focus;
    return Dialog(
      child: SizedBox(
        width: 560,
        height: _showAi ? 560 : 330,
        child: _showAi
            ? AIPanel(ai: ai)
            : Padding(
                padding: const EdgeInsets.all(20),
                child: Column(children: [
                  Text('Odak oturumu tamamlandı 🎉', style: Theme.of(context).textTheme.titleLarge),
                  const SizedBox(height: 12),
                  Row(children: [
                    _tile('${s.minutes} dk', 'odak süresi'),
                    _tile(durationText(s.readSeconds), 'aktif okuma'),
                    _tile('${s.pages.round()}', 'sayfa'),
                    _tile('${s.highlights}', 'vurgu'),
                  ]),
                  const Spacer(),
                  if (focus.phase == FocusPhase.onBreak) Text('Mola: ${focus.breakMinutes} dk', style: Theme.of(context).textTheme.bodyMedium),
                  Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                    if (focus.phase == FocusPhase.onBreak) TextButton(onPressed: () { focus.skipBreak(); Navigator.pop(context); }, child: const Text('Molayı atla')),
                    TextButton(onPressed: s.highlights > 0 ? _recap : null, child: const Text('Oturumu özetle')),
                    FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Tamam')),
                  ]),
                ]),
              ),
      ),
    );
  }
}

/// Okuyucu çubuğundaki odak düğmesi: kitap ritimli hedef (bölüm/sayfa) veya süre seçer; çalışırken durumu gösterir.
class FocusButton extends StatelessWidget {
  final String? bookID;
  final int? chapterIndex;
  final String? chapterEstimate;
  const FocusButton({super.key, this.bookID, this.chapterIndex, this.chapterEstimate});

  @override
  Widget build(BuildContext context) {
    final focus = context.watch<FocusController>();
    final settings = context.watch<ReaderSettings>().state;
    if (focus.isRunning) {
      final onBreak = focus.phase == FocusPhase.onBreak;
      return PopupMenuButton<String>(
        tooltip: onBreak ? 'Mola' : 'Odak oturumu',
        onSelected: (v) {
          switch (v) {
            case 'pause':
              focus.pauseResume();
            case 'stop':
              focus.stop();
            case 'skip':
              focus.skipBreak();
          }
        },
        itemBuilder: (_) => [
          if (!onBreak) PopupMenuItem(value: 'pause', child: Text(focus.paused ? 'Devam et' : 'Duraklat')),
          if (onBreak) const PopupMenuItem(value: 'skip', child: Text('Molayı atla')),
          if (!onBreak) const PopupMenuItem(value: 'stop', child: Text('Oturumu bitir')),
        ],
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Chip(
            avatar: Icon(onBreak ? Icons.coffee_outlined : (focus.paused ? Icons.pause : Icons.timer_outlined), size: 16),
            label: Text(focus.clock, style: const TextStyle(fontFeatures: [FontFeature.tabularFigures()])),
            visualDensity: VisualDensity.compact,
          ),
        ),
      );
    }
    return PopupMenuButton<String>(
      tooltip: 'Odak oturumu başlat',
      icon: const Icon(Icons.timer_outlined),
      onSelected: (v) async {
        if (v == 'ch:1' && chapterIndex != null) {
          focus.startChapterGoal(chapters: 1, currentChapter: chapterIndex!, breakMin: settings.breakMinutes, bookID: bookID);
        } else if (v == 'ch:2' && chapterIndex != null) {
          focus.startChapterGoal(chapters: 2, currentChapter: chapterIndex!, breakMin: settings.breakMinutes, bookID: bookID);
        } else if (v.startsWith('pg:')) {
          final p = int.tryParse(v.substring(3)) ?? 10;
          focus.startPageGoal(pages: p, breakMin: settings.breakMinutes, bookID: bookID);
        } else if (v == 'custom') {
          final c = TextEditingController(text: '${settings.focusMinutes}');
          final mins = await showDialog<int>(
            context: context,
            builder: (ctx) => AlertDialog(
              title: const Text('Odak süresi (dakika)'),
              content: TextField(controller: c, autofocus: true, keyboardType: TextInputType.number, onSubmitted: (x) => Navigator.pop(ctx, int.tryParse(x))),
              actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Vazgeç')), FilledButton(onPressed: () => Navigator.pop(ctx, int.tryParse(c.text)), child: const Text('Başlat'))],
            ),
          );
          if (mins == null || mins < 1) return;
          focus.start(minutes: mins, breakMin: settings.breakMinutes, bookID: bookID);
        } else if (v.startsWith('min:')) {
          final mins = int.tryParse(v.substring(4)) ?? settings.focusMinutes;
          focus.start(minutes: mins, breakMin: settings.breakMinutes, bookID: bookID);
        }
      },
      itemBuilder: (_) => [
        if (chapterIndex != null) ...[
          PopupMenuItem(value: 'ch:1', child: Text(chapterEstimate != null ? 'Bu bölümü bitir (~$chapterEstimate)' : 'Bu bölümü bitir')),
          const PopupMenuItem(value: 'ch:2', child: Text('2 bölüm oku')),
        ],
        const PopupMenuItem(value: 'pg:10', child: Text('10 sayfa oku')),
        const PopupMenuItem(value: 'pg:20', child: Text('20 sayfa oku')),
        const PopupMenuDivider(),
        for (final m in {15, 25, 45, 60, settings.focusMinutes}.toList()..sort()) PopupMenuItem(value: 'min:$m', child: Text('$m dk odak + ${settings.breakMinutes} dk mola')),
        const PopupMenuItem(value: 'custom', child: Text('Özel süre…')),
      ],
    );
  }
}
