import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../ai/llm_client.dart';
import '../ai/prompts.dart';
import '../core/language_detect.dart';
import '../model/enums.dart';
import '../model/settings.dart';
import 'gemini_tts.dart';

/// Okunacak bir paragraf.
class SpeechUnit {
  final int id;
  final String text;
  const SpeechUnit(this.id, this.text);
}

/// Okuyucunun (EPUB/PDF) seslendirmeye verdiği bağlantılar.
class SpeechSource {
  /// Mevcut bölümün/sayfanın paragrafları ve ekranda görünen ilk paragrafın sırası.
  final Future<(List<SpeechUnit>, int)> Function() paragraphs;

  /// Okunan paragrafı işaretler (null = işareti kaldır).
  final void Function(int?) highlight;

  /// Sonraki bölüme/sayfaya geçer; kitap bittiyse false.
  final Future<bool> Function() advance;
  final String Function() title, subtitle;

  /// Çevrilerek okunan paragrafın çevirisini sayfada gösterir.
  final void Function(int, String) showTranslation;

  SpeechSource({
    required this.paragraphs,
    required this.highlight,
    required this.advance,
    required this.title,
    required this.subtitle,
    this.showTranslation = _noop,
  });

  static void _noop(int a, String b) {}
}

enum SpeechState { idle, playing, paused }

/// Sistem sesi (`espeak-ng`/`spd-say`) ya da Gemini ile paragraf paragraf, önden birkaç paragraf hazırlayarak okuma.
class SpeechController extends ChangeNotifier {
  static const _lookahead = 3;

  final ReaderSettings settings;
  final LLMClient llm;
  final ResponseCache cache;
  final GeminiTts gemini;
  SpeechController(this.settings, this.llm, this.cache, this.gemini);

  SpeechState state = SpeechState.idle;
  String? busy, notice, caption;
  int index = 0, count = 0;
  DateTime? sleepEnd;
  bool sleepAtChapterEnd = false;
  SpeechSource? source;

  List<SpeechUnit> _units = [];
  int _run = 0;
  final Map<int, Future<String>> _textJobs = {};
  final Map<int, Future<File>> _audioJobs = {};
  bool _geminiFailed = false, _retryCurrent = false;
  TargetLanguage? _sourceLang;
  Process? _proc;
  Timer? _sleepTick;

  bool get isActive => state != SpeechState.idle;
  String get title => source?.title() ?? '';
  String get subtitle => source?.subtitle() ?? '';
  ReaderSettingsState get _s => settings.state;

  static Future<bool> available() async {
    for (final c in const ['espeak-ng', 'espeak', 'spd-say']) {
      if ((await Process.run('which', [c])).exitCode == 0) return true;
    }
    return false;
  }

  void dismissNotice() {
    notice = null;
    notifyListeners();
  }

  // ---- Uyku zamanlayıcısı ----

  void setSleep(int minutes) {
    sleepAtChapterEnd = false;
    sleepEnd = DateTime.now().add(Duration(minutes: minutes));
    notifyListeners();
  }

  void setSleepAtChapterEnd() {
    sleepEnd = null;
    sleepAtChapterEnd = true;
    notifyListeners();
  }

  void clearSleep() {
    sleepEnd = null;
    sleepAtChapterEnd = false;
    notifyListeners();
  }

  // ---- Kontrol ----

  Future<void> start() async {
    final src = source;
    if (src == null || state != SpeechState.idle) return;
    _geminiFailed = false;
    notice = null;
    state = SpeechState.playing;
    final id = ++_run;
    notifyListeners();
    final (list, startAt) = await src.paragraphs();
    if (id != _run) return;
    if (list.isEmpty) {
      notice = 'Bu sayfada okunacak metin yok.';
      stop();
      return;
    }
    _units = list;
    _updateSourceLang();
    index = startAt;
    count = list.length;
    notifyListeners();
    await _loop(id);
  }

  void toggle() {
    switch (state) {
      case SpeechState.idle:
        start();
      case SpeechState.playing:
        pause();
      case SpeechState.paused:
        resume();
    }
  }

  void pause() {
    if (state != SpeechState.playing) return;
    state = SpeechState.paused;
    _signal(ProcessSignal.sigstop);
    notifyListeners();
  }

  void resume() {
    if (state != SpeechState.paused) return;
    state = SpeechState.playing;
    _signal(ProcessSignal.sigcont);
    notifyListeners();
  }

  void _signal(ProcessSignal s) {
    try {
      _proc?.kill(s);
    } catch (_) {}
  }

  void stop() {
    _run++;
    _stopOutput();
    source?.highlight(null);
    _textJobs.clear();
    _audioJobs.clear();
    _units = [];
    busy = null;
    caption = null;
    state = SpeechState.idle;
    index = 0;
    count = 0;
    sleepEnd = null;
    sleepAtChapterEnd = false;
    notifyListeners();
  }

  /// Okuyucu başka yere gidildiğinde çağrılır.
  void stopIfActive() {
    if (state != SpeechState.idle) stop();
  }

  void skip(int delta) {
    if (state == SpeechState.idle || _units.isEmpty) return;
    index = (index + delta).clamp(0, _units.length);
    _restart();
  }

  void setRate(double r) => settings.update((s) => s.copyWith(ttsRate: r));

  /// Ayar değişince (ses, dil, motor) sıradaki paragraflar yeniden hazırlansın.
  void settingsChanged() {
    if (state == SpeechState.idle) return;
    _textJobs.clear();
    _audioJobs.clear();
  }

  void _restart() {
    _run++;
    final id = _run;
    _stopOutput();
    if (state == SpeechState.paused) state = SpeechState.playing;
    notifyListeners();
    _loop(id);
  }

  void _stopOutput() {
    final p = _proc;
    _proc = null;
    if (p != null) {
      try {
        p.kill(ProcessSignal.sigcont);
        p.kill();
      } catch (_) {}
    }
  }

  // ---- Ana döngü ----

  Future<void> _loop(int id) async {
    final src = source;
    if (src == null) return;
    while (id == _run) {
      final end = sleepEnd;
      if (end != null && DateTime.now().isAfter(end)) {
        _stopWith('Uyku zamanlayıcısı doldu, okuma durdu.');
        return;
      }
      if (index >= _units.length) {
        if (sleepAtChapterEnd) {
          _stopWith('Bölüm bitti, okuma durdu.');
          return;
        }
        if (!await src.advance() || id != _run) break;
        final (list, _) = await src.paragraphs();
        if (id != _run) return;
        _textJobs.clear();
        _audioJobs.clear();
        _units = list;
        _updateSourceLang();
        count = list.length;
        index = 0;
        notifyListeners();
        if (list.isEmpty) continue;
        continue;
      }
      src.highlight(_units[index].id);
      notifyListeners();
      await _speakUnit(id, index);
      if (id != _run) return;
      if (_retryCurrent) {
        _retryCurrent = false;
        await _waitWhilePaused(id);
        continue;
      }
      index++;
      notifyListeners();
    }
    if (id == _run) stop();
  }

  void _stopWith(String why) {
    stop();
    notice = why;
    notifyListeners();
  }

  Future<void> _waitWhilePaused(int id) async {
    while (state == SpeechState.paused && id == _run) {
      await Future<void>.delayed(const Duration(milliseconds: 200));
    }
  }

  Future<void> _speakUnit(int id, int i) async {
    final engine = await _effectiveEngine();
    _prefetch(i, engine);
    final unit = _units[i];
    final cleaned = cleanTechText(unit.text, enabled: _s.ttsTechFilter);
    if (cleaned.isEmpty) return;
    try {
      if (_needsTranslation(cleaned)) {
        busy = 'Çevriliyor…';
        notifyListeners();
      }
      String text;
      try {
        text = await _textJob(i);
      } catch (e) {
        busy = null;
        if (id != _run) return;
        _textJobs.remove(i);
        _retryCurrent = true;
        notice = 'Çeviri yapılamadı, okuma duraklatıldı: ${e is LLMException ? e.message : e}';
        pause();
        return;
      }
      if (id != _run) return;
      if (text.trim().isEmpty) return;
      final translated = text != cleaned;
      caption = translated ? text : null;
      if (translated && _s.ttsShowInPage) source?.showTranslation(unit.id, text);
      notifyListeners();
      if (engine == TTSEngine.gemini) {
        final file = _audioJob(i, text);
        if (!await gemini.cacheFile(text, _s.geminiVoice, _s.geminiTTSModel).exists()) {
          busy = 'Ses hazırlanıyor…';
          notifyListeners();
        }
        final f = await file;
        busy = null;
        notifyListeners();
        await _waitWhilePaused(id);
        if (id != _run) return;
        await _playFile(id, f);
      } else {
        busy = null;
        notifyListeners();
        await _speakSystem(id, text);
      }
    } catch (e) {
      busy = null;
      if (id != _run) return;
      if (engine == TTSEngine.gemini) {
        _geminiFailed = true;
        notice = 'Gemini sesi alınamadı, sistem sesine geçildi: ${e is LLMException ? e.message : e}';
        notifyListeners();
        String text = cleaned;
        try {
          text = await _textJob(i);
        } catch (_) {}
        if (text.trim().isNotEmpty) await _speakSystem(id, text);
      } else {
        notice = '${e is LLMException ? e.message : e}';
        notifyListeners();
        await _speakSystem(id, cleaned);
      }
    }
  }

  Future<TTSEngine> _effectiveEngine() async {
    final s = _s;
    if (s.ttsEngine != TTSEngine.gemini || _geminiFailed) return TTSEngine.system;
    if (s.ttsBudgetUSD > 0 && await gemini.dollarsThisMonth(s.geminiTTSModel) >= s.ttsBudgetUSD) {
      notice = 'Aylık Gemini ses bütçesi doldu, sistem sesine geçildi.';
      _geminiFailed = true;
      notifyListeners();
      return TTSEngine.system;
    }
    return TTSEngine.gemini;
  }

  // ---- Çeviri ve hazırlık ----

  void _updateSourceLang() {
    final all = _units.map((u) => u.text).join(' ');
    _sourceLang = LanguageDetect.detect(all.length > 4000 ? all.substring(0, 4000) : all);
  }

  bool _needsTranslation(String text) {
    final d = _sourceLang ?? LanguageDetect.detect(text);
    return d != null && d != _s.ttsLanguage;
  }

  static final _reUrl = RegExp(r'(?:https?://|www\.)\S+', caseSensitive: false);
  static final _reNumCite = RegExp(r'\[\s*\d+(?:\s*[-–,]\s*\d+)*\s*\]');
  static final _reAuthorCite = RegExp(
    r'\((?:[A-Z][A-Za-z\-]+(?:\s+(?:et\s+al\.|and\s+[A-Z][A-Za-z\-]+|&\s+[A-Z][A-Za-z\-]+))?,\s*\d{4}[a-z]?(?:;\s*)?)+\)',
  );
  static final _reCodeLead = RegExp(r'^(?:#include|def |fn |func |struct |class |template\s*<|import |public |private |return |for\s*\(|while\s*\()', multiLine: true);

  /// Teknik filtre: sesli okumada kod bloklarını atlar; URL ve akademik atıfları temizler.
  static String cleanTechText(String raw, {required bool enabled}) {
    if (!enabled) return raw;
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return '';
    // Kod bloğu tespiti: yüksek sembol yoğunluğu veya çok satırlı kod kalıbı
    var sym = 0;
    for (var i = 0; i < trimmed.length; i++) {
      final c = trimmed.codeUnitAt(i);
      if (c == 123 || c == 125 || c == 59 || c == 61 || c == 60 || c == 62 || c == 91 || c == 93 || c == 95) sym++;
    }
    final lines = trimmed.split('\n').length;
    if ((sym / trimmed.length >= 0.13 && sym >= 5) ||
        (lines >= 2 && _reCodeLead.hasMatch(trimmed) && (trimmed.contains('{') || trimmed.contains(';') || trimmed.contains('(')))) {
      return '';
    }
    var out = trimmed
        .replaceAll(_reUrl, ' ')
        .replaceAll(_reNumCite, '')
        .replaceAll(_reAuthorCite, '')
        .replaceAll(RegExp(r'\s+([,.;:!?])'), r'$1')
        .replaceAll(RegExp(r'\s{2,}'), ' ')
        .trim();
    return out;
  }

  Future<String> _textJob(int i) => _textJobs.putIfAbsent(i, () => _resolveText(cleanTechText(_units[i].text, enabled: _s.ttsTechFilter)));

  Future<String> _resolveText(String text) async {
    if (text.isEmpty) return '';
    final target = _s.ttsLanguage;
    final d = _sourceLang ?? LanguageDetect.detect(text);
    if (d == null || d == target) return text;
    if (text.split('').where((c) => RegExp(r'\p{L}', unicode: true).hasMatch(c)).length < 2) return text;
    final (prov, model) = _s.config(LLMTier.fast);
    final cfg = LLMConfig(prov, model);
    final key = ResponseCache.key(['ttstr', cfg.baseID, target.code, text]);
    final hit = cache.get(key);
    if (hit != null) return hit;
    final out = (await llm.complete(cfg, system: Prompts.translatorSystemFor(target), user: Prompts.translateParagraph(text, target), maxTokens: 2048)).trim();
    if (out.isEmpty) return text;
    cache.set(key, out);
    return out;
  }

  Future<File> _audioJob(int i, String text) => _audioJobs.putIfAbsent(i, () => gemini.audioFile(text, _s.geminiVoice, _s.geminiTTSModel));

  /// Sıradaki birkaç paragrafı arka planda hazırlar.
  void _prefetch(int i, TTSEngine engine) {
    _textJobs.removeWhere((k, _) => k < i);
    _audioJobs.removeWhere((k, _) => k < i);
    final end = (_units.length - 1).clamp(0, i + _lookahead);
    for (var j = i + 1; j <= end; j++) {
      final t = _textJob(j);
      t.then((_) {}, onError: (_) {});
      if (engine == TTSEngine.gemini && !_audioJobs.containsKey(j)) {
        final voice = _s.geminiVoice, model = _s.geminiTTSModel;
        final f = t.then((text) => gemini.audioFile(text, voice, model));
        f.then((_) {}, onError: (_) {});
        _audioJobs[j] = f;
      }
    }
  }

  // ---- Çıkış: sistem sesi ----

  static const _espeakLang = {'zh': 'cmn'};

  List<String> _chunks(String text, [int max = 3000]) {
    if (text.length <= max) return [text];
    final out = <String>[];
    var rest = text;
    while (rest.length > max) {
      var cut = [rest.lastIndexOf('.', max), rest.lastIndexOf('!', max), rest.lastIndexOf('?', max)].reduce((a, b) => a > b ? a : b);
      if (cut < max ~/ 2) cut = rest.lastIndexOf(' ', max);
      if (cut <= 0) cut = max;
      out.add(rest.substring(0, cut + 1).trim());
      rest = rest.substring(cut + 1);
    }
    if (rest.trim().isNotEmpty) out.add(rest.trim());
    return out;
  }

  Future<Process?> _spawnSpeech(String text) async {
    final lang = _s.ttsLanguage.code;
    final rate = _s.ttsRate;
    for (final cmd in <List<String>>[
      ['espeak-ng', '-v', _espeakLang[lang] ?? lang, '-s', '${(170 * rate).round()}', '--', text],
      ['espeak', '-v', lang, '-s', '${(170 * rate).round()}', '--', text],
      ['spd-say', '-w', '-l', lang, '-r', '${((rate - 1) * 100).round().clamp(-100, 100)}', '--', text],
    ]) {
      try {
        return await Process.start(cmd.first, cmd.sublist(1));
      } catch (_) {}
    }
    return null;
  }

  Future<void> _speakSystem(int id, String text) async {
    for (final part in _chunks(text)) {
      if (id != _run) return;
      await _waitWhilePaused(id);
      final p = await _spawnSpeech(part);
      if (p == null) {
        notice = 'Sesli okuma için `espeak-ng` ya da `speech-dispatcher` kurulu olmalı.';
        _stopWith(notice!);
        return;
      }
      _proc = p;
      unawaited(p.stdout.drain<void>());
      unawaited(p.stderr.drain<void>());
      await p.exitCode;
      if (identical(_proc, p)) _proc = null;
    }
  }

  // ---- Çıkış: dosya ----

  Future<void> _playFile(int id, File f) async {
    final rate = _s.ttsRate;
    Process? p;
    for (final cmd in <List<String>>[
      ['mpv', '--no-video', '--really-quiet', '--no-terminal', '--speed=$rate', f.path],
      ['ffplay', '-nodisp', '-autoexit', '-loglevel', 'quiet', '-af', 'atempo=$rate', f.path],
      ['pw-play', f.path],
      ['paplay', f.path],
    ]) {
      try {
        p = await Process.start(cmd.first, cmd.sublist(1));
        break;
      } catch (_) {}
    }
    if (p == null) {
      notice = 'Ses dosyasını çalmak için `mpv`, `ffplay` ya da `paplay` kurulu olmalı.';
      _stopWith(notice!);
      return;
    }
    _proc = p;
    unawaited(p.stdout.drain<void>());
    unawaited(p.stderr.drain<void>());
    if (state == SpeechState.paused) _signal(ProcessSignal.sigstop);
    await p.exitCode;
    if (identical(_proc, p)) _proc = null;
  }

  @override
  void dispose() {
    _sleepTick?.cancel();
    _run++;
    _stopOutput();
    super.dispose();
  }
}
