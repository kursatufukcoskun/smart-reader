import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../app/app_state.dart';
import '../../model/enums.dart';
import '../../model/settings.dart';
import '../../speech/gemini_tts.dart';
import '../../speech/speech_controller.dart';

/// Sesli okuma çubuğu: oynat/duraklat, paragraf atla, hız, uyku zamanlayıcısı, altyazı (çevrilerek okunuyorsa).
class SpeechBar extends StatelessWidget {
  final SpeechController speech;
  const SpeechBar({super.key, required this.speech});

  @override
  Widget build(BuildContext context) {
    final rs = context.watch<ReaderSettings>();
    return ListenableBuilder(
      listenable: speech,
      builder: (context, _) {
        if (!speech.isActive && speech.notice == null) return const SizedBox();
        final scheme = Theme.of(context).colorScheme;
        final playing = speech.state == SpeechState.playing;
        final sleep = speech.sleepEnd;
        final sleepText = speech.sleepAtChapterEnd
            ? 'bölüm sonunda durur'
            : sleep != null
                ? '${sleep.difference(DateTime.now()).inMinutes + 1} dk sonra durur'
                : null;
        return Material(
          elevation: 6,
          borderRadius: BorderRadius.circular(14),
          color: scheme.surfaceContainerHigh,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              if (speech.notice != null)
                Row(children: [
                  Expanded(child: Text(speech.notice!, style: TextStyle(color: scheme.error, fontSize: 12))),
                  IconButton(visualDensity: VisualDensity.compact, icon: const Icon(Icons.close, size: 16), onPressed: speech.dismissNotice),
                ]),
              if (speech.isActive) ...[
                if (speech.caption != null)
                  Padding(padding: const EdgeInsets.only(bottom: 4), child: Text(speech.caption!, maxLines: 3, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, fontStyle: FontStyle.italic))),
                Row(children: [
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(speech.subtitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                      Text(
                        [speech.busy ?? 'Paragraf ${(speech.index + 1).clamp(1, speech.count == 0 ? 1 : speech.count)} / ${speech.count}', if (sleepText != null) sleepText].join(' · '),
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ]),
                  ),
                  IconButton(tooltip: 'Önceki paragraf', icon: const Icon(Icons.skip_previous), onPressed: () => speech.skip(-1)),
                  IconButton.filled(tooltip: playing ? 'Duraklat' : 'Devam', icon: Icon(playing ? Icons.pause : Icons.play_arrow), onPressed: speech.toggle),
                  IconButton(tooltip: 'Sonraki paragraf', icon: const Icon(Icons.skip_next), onPressed: () => speech.skip(1)),
                  PopupMenuButton<double>(
                    tooltip: 'Hız',
                    initialValue: rs.state.ttsRate,
                    onSelected: speech.setRate,
                    itemBuilder: (_) => [for (final r in const [0.75, 1.0, 1.25, 1.5, 1.75, 2.0]) CheckedPopupMenuItem(value: r, checked: r == rs.state.ttsRate, child: Text('${r}x'))],
                    child: Padding(padding: const EdgeInsets.symmetric(horizontal: 8), child: Text('${rs.state.ttsRate}x', style: const TextStyle(fontWeight: FontWeight.w600))),
                  ),
                  PopupMenuButton<int>(
                    tooltip: 'Uyku zamanlayıcısı',
                    icon: Icon(sleepText != null ? Icons.bedtime : Icons.bedtime_outlined),
                    onSelected: (m) {
                      if (m == 0) {
                        speech.clearSleep();
                      } else if (m == -1) {
                        speech.setSleepAtChapterEnd();
                      } else {
                        speech.setSleep(m);
                      }
                    },
                    itemBuilder: (_) => const [
                      PopupMenuItem(value: 15, child: Text('15 dk')),
                      PopupMenuItem(value: 30, child: Text('30 dk')),
                      PopupMenuItem(value: 45, child: Text('45 dk')),
                      PopupMenuItem(value: 60, child: Text('60 dk')),
                      PopupMenuItem(value: -1, child: Text('Bölüm sonunda durdur')),
                      PopupMenuItem(value: 0, child: Text('Kapat')),
                    ],
                  ),
                  IconButton(
                    tooltip: 'Teknik filtre (kod ve atıfları atla)',
                    icon: Icon(Icons.filter_alt, color: rs.state.ttsTechFilter ? scheme.primary : null),
                    onPressed: () {
                      rs.update((x) => x.copyWith(ttsTechFilter: !x.ttsTechFilter));
                      speech.settingsChanged();
                    },
                  ),
                  IconButton(tooltip: 'Durdur', icon: const Icon(Icons.stop), onPressed: speech.stop),
                ]),
              ],
            ]),
          ),
        );
      },
    );
  }
}

/// Diller ve seslendirme ayarları (Ayarlar ekranında ve okuyucuda ortak).
class SpeechSettingsCard extends StatefulWidget {
  const SpeechSettingsCard({super.key});

  @override
  State<SpeechSettingsCard> createState() => _SpeechSettingsCardState();
}

class _SpeechSettingsCardState extends State<SpeechSettingsCard> {
  int _cache = 0;
  double _spent = 0, _minutes = 0;
  bool? _hasSystem;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final app = context.read<AppState>();
    final c = await app.geminiTts.cacheSize();
    final secs = await app.geminiTts.secondsThisMonth();
    final spent = await app.geminiTts.dollarsThisMonth(app.settings.state.geminiTTSModel);
    final sys = await SpeechController.available();
    if (mounted) {
      setState(() {
        _cache = c;
        _minutes = secs / 60;
        _spent = spent;
        _hasSystem = sys;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final rs = context.watch<ReaderSettings>();
    final s = rs.state;
    final app = context.read<AppState>();
    Widget chips<T>(List<T> values, T cur, String Function(T) title, ValueChanged<T> f) =>
        Wrap(spacing: 8, runSpacing: 4, children: [for (final v in values) ChoiceChip(label: Text(title(v)), selected: v == cur, onSelected: (_) => f(v))]);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Text('Seslendirme dili'),
      const SizedBox(height: 4),
      chips<String>(['', ...TargetLanguage.values.map((e) => e.code)], s.ttsLanguageCode,
          (c) => c.isEmpty ? 'Hedefi izle (${s.targetLanguage.title})' : TargetLanguage.fromCode(c)?.title ?? c, (c) => rs.update((x) => x.copyWith(ttsLanguageCode: c))),
      const SizedBox(height: 12),
      const Text('Ses motoru'),
      const SizedBox(height: 4),
      chips<TTSEngine>(TTSEngine.values, s.ttsEngine, (e) => e.title, (e) => rs.update((x) => x.copyWith(ttsEngine: e))),
      if (_hasSystem == false)
        const Padding(padding: EdgeInsets.only(top: 4), child: Text('Sistem sesi için `espeak-ng` ya da `speech-dispatcher` kurulu değil.', style: TextStyle(color: Colors.orange, fontSize: 12))),
      SwitchListTile(contentPadding: EdgeInsets.zero, dense: true, title: const Text('Çeviriyi sayfada da göster'), value: s.ttsShowInPage, onChanged: (v) => rs.update((x) => x.copyWith(ttsShowInPage: v))),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        dense: true,
        title: const Text('Teknik filtre (kod ve atıfları atla)'),
        subtitle: const Text('Kod bloklarını, URL’leri ve [12] / (Yazar, 2024) atıflarını sesli okumada atlar.'),
        value: s.ttsTechFilter,
        onChanged: (v) => rs.update((x) => x.copyWith(ttsTechFilter: v)),
      ),
      if (s.ttsEngine == TTSEngine.gemini) ...[
        const Text('Gemini sesi'),
        const SizedBox(height: 4),
        chips<String>(GeminiTts.voices, s.geminiVoice, (v) => v, (v) => rs.update((x) => x.copyWith(geminiVoice: v))),
        const SizedBox(height: 8),
        TextFormField(
          initialValue: s.geminiTTSModel,
          decoration: const InputDecoration(labelText: 'Ses modeli', isDense: true, border: OutlineInputBorder()),
          onChanged: (v) => rs.update((x) => x.copyWith(geminiTTSModel: v.trim())),
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(s.ttsBudgetUSD <= 0 ? 'Aylık bütçe: sınırsız' : 'Aylık bütçe: \$${s.ttsBudgetUSD.round()}'),
          subtitle: Slider(value: s.ttsBudgetUSD.clamp(0, 100), min: 0, max: 100, divisions: 20, onChanged: (v) => rs.update((x) => x.copyWith(ttsBudgetUSD: v))),
        ),
        Text('Bu ay üretilen ses: ${_minutes.round()} dk · tahmini \$${_spent.toStringAsFixed(2)}', style: Theme.of(context).textTheme.bodySmall),
        Row(children: [
          Text('Ses önbelleği: ${(_cache / 1048576).toStringAsFixed(1)} MB', style: Theme.of(context).textTheme.bodySmall),
          TextButton(
            onPressed: () async {
              await app.geminiTts.clearCache();
              _load();
            },
            child: const Text('Temizle', style: TextStyle(color: Colors.red)),
          ),
        ]),
      ],
      Text(
        'Seslendirme dili farklıysa metin okunmadan önce o dile çevrilir. Sistem sesi ücretsizdir; Gemini sesi daha doğaldır, yalnızca okunan paragraflar üretilir ve bilgisayarında saklanır.',
        style: Theme.of(context).textTheme.bodySmall,
      ),
    ]);
  }
}
