import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:path/path.dart' as p;

import '../core/iso_date.dart';
import '../core/json_file.dart';
import 'enums.dart';

class ReaderSettingsState {
  final ReaderTheme theme;
  final bool followSystem;
  final ReaderTheme dayTheme, nightTheme;
  final int yearlyGoal;
  final bool bionic, readingRuler;
  final double rulerFraction;
  final GlossLevel glossLevel;
  final TextAlignMode textAlign;
  final HyphenMode hyphenation;
  final ReaderFont font;
  final double fontScale, lineHeight, margin;
  final LLMProvider provider;
  final String fastModel, smartModel, geminiFastModel, geminiSmartModel;
  final TranslationLayout translationLayout;
  final int dailyGoalMinutes;
  final ColumnMode columns;
  final HighlightColor highlightColor;
  final ReadingMode readingMode;
  final bool edgeTap;
  final double warmth;
  final TargetLanguage targetLanguage;
  final TTSEngine ttsEngine;
  final String ttsLanguageCode;
  final double ttsRate;
  final String geminiVoice, geminiTTSModel;
  final double ttsBudgetUSD;
  final bool ttsShowInPage;
  final int focusMinutes, breakMinutes;
  final int rsvpWpm;
  final bool learnMode, learnAuto;
  final String learnLevel;

  const ReaderSettingsState({
    this.theme = ReaderTheme.sepia,
    this.followSystem = false,
    this.dayTheme = ReaderTheme.light,
    this.nightTheme = ReaderTheme.dark,
    this.yearlyGoal = 12,
    this.bionic = false,
    this.readingRuler = false,
    this.rulerFraction = 0.42,
    this.glossLevel = GlossLevel.normal,
    this.textAlign = TextAlignMode.book,
    this.hyphenation = HyphenMode.book,
    this.font = ReaderFont.literata,
    this.fontScale = 1.1,
    this.lineHeight = 1.55,
    this.margin = 8,
    this.provider = LLMProvider.claude,
    this.fastModel = 'claude-haiku-5-5',
    this.smartModel = 'claude-sonnet-5-5',
    this.geminiFastModel = 'gemini-2.5-flash',
    this.geminiSmartModel = 'gemini-2.5-pro',
    this.translationLayout = TranslationLayout.below,
    this.dailyGoalMinutes = 20,
    this.columns = ColumnMode.single,
    this.highlightColor = HighlightColor.yellow,
    this.readingMode = ReadingMode.scroll,
    this.edgeTap = false,
    this.warmth = 0,
    this.targetLanguage = TargetLanguage.tr,
    this.ttsEngine = TTSEngine.system,
    this.ttsLanguageCode = '',
    this.ttsRate = 1.0,
    this.geminiVoice = 'Kore',
    this.geminiTTSModel = 'gemini-3.8-flash-tts',
    this.ttsBudgetUSD = 10,
    this.ttsShowInPage = false,
    this.focusMinutes = 25,
    this.breakMinutes = 5,
    this.rsvpWpm = 300,
    this.learnMode = false,
    this.learnAuto = false,
    this.learnLevel = 'B1',
  });

  /// Seslendirmenin gerçek dili: seçilmemişse hedef dili izler.
  TargetLanguage get ttsLanguage => TargetLanguage.fromCode(ttsLanguageCode) ?? targetLanguage;

  ReaderSettingsState copyWith({
    ReaderTheme? theme,
    bool? followSystem,
    ReaderTheme? dayTheme,
    ReaderTheme? nightTheme,
    int? yearlyGoal,
    bool? bionic,
    bool? readingRuler,
    double? rulerFraction,
    GlossLevel? glossLevel,
    TextAlignMode? textAlign,
    HyphenMode? hyphenation,
    ReaderFont? font,
    double? fontScale,
    double? lineHeight,
    double? margin,
    LLMProvider? provider,
    String? fastModel,
    String? smartModel,
    String? geminiFastModel,
    String? geminiSmartModel,
    TranslationLayout? translationLayout,
    int? dailyGoalMinutes,
    ColumnMode? columns,
    HighlightColor? highlightColor,
    ReadingMode? readingMode,
    bool? edgeTap,
    double? warmth,
    TargetLanguage? targetLanguage,
    TTSEngine? ttsEngine,
    String? ttsLanguageCode,
    double? ttsRate,
    String? geminiVoice,
    String? geminiTTSModel,
    double? ttsBudgetUSD,
    bool? ttsShowInPage,
    int? focusMinutes,
    int? breakMinutes,
    int? rsvpWpm,
    bool? learnMode,
    bool? learnAuto,
    String? learnLevel,
  }) =>
      ReaderSettingsState(
        theme: theme ?? this.theme,
        followSystem: followSystem ?? this.followSystem,
        dayTheme: dayTheme ?? this.dayTheme,
        nightTheme: nightTheme ?? this.nightTheme,
        yearlyGoal: yearlyGoal ?? this.yearlyGoal,
        bionic: bionic ?? this.bionic,
        readingRuler: readingRuler ?? this.readingRuler,
        rulerFraction: rulerFraction ?? this.rulerFraction,
        glossLevel: glossLevel ?? this.glossLevel,
        textAlign: textAlign ?? this.textAlign,
        hyphenation: hyphenation ?? this.hyphenation,
        font: font ?? this.font,
        fontScale: fontScale ?? this.fontScale,
        lineHeight: lineHeight ?? this.lineHeight,
        margin: margin ?? this.margin,
        provider: provider ?? this.provider,
        fastModel: fastModel ?? this.fastModel,
        smartModel: smartModel ?? this.smartModel,
        geminiFastModel: geminiFastModel ?? this.geminiFastModel,
        geminiSmartModel: geminiSmartModel ?? this.geminiSmartModel,
        translationLayout: translationLayout ?? this.translationLayout,
        dailyGoalMinutes: dailyGoalMinutes ?? this.dailyGoalMinutes,
        columns: columns ?? this.columns,
        highlightColor: highlightColor ?? this.highlightColor,
        readingMode: readingMode ?? this.readingMode,
        edgeTap: edgeTap ?? this.edgeTap,
        warmth: warmth ?? this.warmth,
        targetLanguage: targetLanguage ?? this.targetLanguage,
        ttsEngine: ttsEngine ?? this.ttsEngine,
        ttsLanguageCode: ttsLanguageCode ?? this.ttsLanguageCode,
        ttsRate: ttsRate ?? this.ttsRate,
        geminiVoice: geminiVoice ?? this.geminiVoice,
        geminiTTSModel: geminiTTSModel ?? this.geminiTTSModel,
        ttsBudgetUSD: ttsBudgetUSD ?? this.ttsBudgetUSD,
        ttsShowInPage: ttsShowInPage ?? this.ttsShowInPage,
        focusMinutes: focusMinutes ?? this.focusMinutes,
        breakMinutes: breakMinutes ?? this.breakMinutes,
        rsvpWpm: rsvpWpm ?? this.rsvpWpm,
        learnMode: learnMode ?? this.learnMode,
        learnAuto: learnAuto ?? this.learnAuto,
        learnLevel: learnLevel ?? this.learnLevel,
      );

  /// Seçili sağlayıcı ve kademe için model.
  (LLMProvider, String) config(LLMTier tier) => switch ((provider, tier)) {
        (LLMProvider.claude, LLMTier.fast) => (LLMProvider.claude, fastModel),
        (LLMProvider.claude, LLMTier.smart) => (LLMProvider.claude, smartModel),
        (LLMProvider.gemini, LLMTier.fast) => (LLMProvider.gemini, geminiFastModel),
        (LLMProvider.gemini, LLMTier.smart) => (LLMProvider.gemini, geminiSmartModel),
      };

  Map<String, dynamic> toJson() => {
        'theme': theme.name,
        'followSystem': followSystem,
        'dayTheme': dayTheme.name,
        'nightTheme': nightTheme.name,
        'yearlyGoal': yearlyGoal,
        'bionic': bionic,
        'readingRuler': readingRuler,
        'rulerFraction': rulerFraction,
        'glossLevel': glossLevel.name,
        'textAlign': textAlign.name,
        'hyphenation': hyphenation.name,
        'font': font.name,
        'fontScale': fontScale,
        'lineHeight': lineHeight,
        'margin': margin,
        'provider': provider.name,
        'fastModel': fastModel,
        'smartModel': smartModel,
        'geminiFastModel': geminiFastModel,
        'geminiSmartModel': geminiSmartModel,
        'translationLayout': translationLayout.name,
        'dailyGoalMinutes': dailyGoalMinutes,
        'columns': columns.name,
        'highlightColor': highlightColor.name,
        'readingMode': readingMode.name,
        'edgeTap': edgeTap,
        'warmth': warmth,
        'targetLanguage': targetLanguage.name,
        'ttsEngine': ttsEngine.name,
        'ttsLanguageCode': ttsLanguageCode,
        'ttsRate': ttsRate,
        'geminiVoice': geminiVoice,
        'geminiTTSModel': geminiTTSModel,
        'ttsBudgetUSD': ttsBudgetUSD,
        'ttsShowInPage': ttsShowInPage,
        'focusMinutes': focusMinutes,
        'breakMinutes': breakMinutes,
        'rsvpWpm': rsvpWpm,
        'learnMode': learnMode,
        'learnAuto': learnAuto,
        'learnLevel': learnLevel,
      };

  static T _enum<T extends Enum>(List<T> values, Object? v, T def) => values.firstWhere((e) => e.name == v, orElse: () => def);
  static double _pos(Object? v, double def) => (v is num && v > 0) ? v.toDouble() : def;

  factory ReaderSettingsState.fromJson(Map<String, dynamic> j) {
    const d = ReaderSettingsState();
    final ruler = (j['rulerFraction'] as num?)?.toDouble() ?? d.rulerFraction;
    return ReaderSettingsState(
      theme: _enum(ReaderTheme.values, j['theme'], d.theme),
      followSystem: j['followSystem'] as bool? ?? false,
      dayTheme: _enum(ReaderTheme.values, j['dayTheme'], d.dayTheme),
      nightTheme: _enum(ReaderTheme.values, j['nightTheme'], d.nightTheme),
      yearlyGoal: (j['yearlyGoal'] as num?)?.toInt() ?? d.yearlyGoal,
      bionic: j['bionic'] as bool? ?? false,
      readingRuler: j['readingRuler'] as bool? ?? false,
      rulerFraction: (ruler > 0.05 && ruler < 0.95) ? ruler : d.rulerFraction,
      glossLevel: _enum(GlossLevel.values, j['glossLevel'], d.glossLevel),
      textAlign: _enum(TextAlignMode.values, j['textAlign'], d.textAlign),
      hyphenation: _enum(HyphenMode.values, j['hyphenation'], d.hyphenation),
      font: ReaderFont.from(j['font'] as String?),
      fontScale: _pos(j['fontScale'], d.fontScale),
      lineHeight: _pos(j['lineHeight'], d.lineHeight),
      margin: _pos(j['margin'], d.margin),
      provider: LLMProvider.from(j['provider'] as String?),
      fastModel: j['fastModel'] as String? ?? d.fastModel,
      smartModel: j['smartModel'] as String? ?? d.smartModel,
      geminiFastModel: j['geminiFastModel'] as String? ?? d.geminiFastModel,
      geminiSmartModel: j['geminiSmartModel'] as String? ?? d.geminiSmartModel,
      translationLayout: _enum(TranslationLayout.values, j['translationLayout'], d.translationLayout),
      dailyGoalMinutes: (j['dailyGoalMinutes'] as num?)?.toInt() ?? d.dailyGoalMinutes,
      columns: _enum(ColumnMode.values, j['columns'], d.columns),
      highlightColor: HighlightColor.from(j['highlightColor'] as String?),
      readingMode: _enum(ReadingMode.values, j['readingMode'], d.readingMode),
      edgeTap: j['edgeTap'] as bool? ?? false,
      warmth: (j['warmth'] as num?)?.toDouble() ?? 0,
      targetLanguage: TargetLanguage.fromCode(j['targetLanguage'] as String?) ?? TargetLanguage.tr,
      ttsEngine: _enum(TTSEngine.values, j['ttsEngine'], d.ttsEngine),
      ttsLanguageCode: j['ttsLanguageCode'] as String? ?? '',
      ttsRate: _pos(j['ttsRate'], d.ttsRate),
      geminiVoice: j['geminiVoice'] as String? ?? d.geminiVoice,
      geminiTTSModel: j['geminiTTSModel'] as String? ?? d.geminiTTSModel,
      ttsBudgetUSD: (j['ttsBudgetUSD'] as num?)?.toDouble() ?? d.ttsBudgetUSD,
      ttsShowInPage: j['ttsShowInPage'] as bool? ?? false,
      focusMinutes: (j['focusMinutes'] as num?)?.toInt() ?? d.focusMinutes,
      breakMinutes: (j['breakMinutes'] as num?)?.toInt() ?? d.breakMinutes,
      rsvpWpm: (j['rsvpWpm'] as num?)?.toInt() ?? d.rsvpWpm,
      learnMode: j['learnMode'] as bool? ?? false,
      learnAuto: j['learnAuto'] as bool? ?? false,
      learnLevel: j['learnLevel'] as String? ?? d.learnLevel,
    );
  }

  /// Okuyucu sayfasına enjekte edilen CSS (Android ReaderSettingsState.css'in birebir karşılığı).
  String css(String fontFaces) {
    final t = theme;
    final imgFilter = t.isEink
        ? 'img, svg { filter: grayscale(1) contrast(1.2) !important; }'
        : t.isDark
            ? 'img { filter: brightness(0.85) contrast(1.05); }'
            : '';
    final noteLine = t.isDark ? 'rgba(255,255,255,0.6)' : 'rgba(0,0,0,0.45)';
    final einkCss = t.isEink
        ? '''
* { transition: none !important; animation: none !important; scroll-behavior: auto !important; }
body a, body a * { text-decoration: underline !important; }
::selection { background: rgba(0, 0, 0, 0.25) !important; }'''
        : '';
    final alignCss = textAlign == TextAlignMode.book
        ? ''
        : 'body p, body li, body blockquote, body dd, body td { text-align: ${textAlign == TextAlignMode.left ? 'left' : 'justify'} !important; }';
    final hyph = hyphenation == HyphenMode.on ? 'auto' : 'none';
    final hyphCss = hyphenation == HyphenMode.book ? '' : 'body { -webkit-hyphens: $hyph !important; hyphens: $hyph !important; }';
    final speakBg = t.isDark ? 'rgba(125,183,255,0.20)' : 'rgba(255,196,0,0.24)';
    final px = (18.0 * fontScale).round();
    return '''
$fontFaces
html { -webkit-text-size-adjust: none !important; font-size: ${px}px !important; background: ${t.bgHex} !important; }
body { background: ${t.bgHex} !important; color: ${t.textHex} !important;
       font-family: ${font.css} !important; font-size: 1rem !important;
       line-height: $lineHeight !important;
       margin: 0 !important; padding: 1.5rem $margin% 5rem !important; max-width: none !important; }
body * { color: inherit !important; background-color: transparent !important;
         font-family: inherit !important; line-height: inherit !important; }
body a, body a * { color: ${t.linkHex} !important; }
p { margin: 0 0 0.9em; }
$alignCss
$hyphCss
img, svg, video { max-width: 100% !important; height: auto !important; }
$imgFilter
::selection { background: rgba(255, 190, 60, 0.45); }
body .llm-tr { color: ${t.translationHex} !important; font-size: 0.93em; margin: -0.2em 0 1.1em; padding-left: 0.8em;
               border-left: 3px solid ${t.translationHex}; font-family: Roboto, sans-serif !important; }
.llm-hide .llm-tr { display: none !important; }
.llm-row { display: grid; grid-template-columns: 1fr 1fr; gap: 1.4em; align-items: start; margin: 0 0 1.1em; }
.llm-row > :first-child { margin: 0 !important; }
body .llm-row > .llm-tr { margin: 0; }
.llm-hide .llm-row { display: block; }
.llm-rep:not(.llm-showorig) { display: none !important; }
.llm-hide .llm-rep { display: revert !important; }
body .llm-tr.llm-r { margin: 0 0 0.9em; }
.llm-ic { display: inline-block; width: 18px; height: 18px; padding: 5px; margin: -5px 4px -5px -5px; vertical-align: middle; opacity: 0.75; }
.llm-ic svg { display: block; width: 100%; height: 100%; fill: currentColor; }
body .llm-tr.llm-collapsed { border-left: 0; padding-left: 0; margin: -0.3em 0 0.6em; text-align: right; }
.llm-collapsed .llm-tx { display: none; }
body .llm-speak { background-color: $speakBg !important; border-radius: 4px; box-shadow: 0 0 0 4px $speakBg; }
.llm-hl { border-radius: 2px; }
body .llm-hl[data-color="yellow"] { background-color: rgba(255,214,10,0.42) !important; }
body .llm-hl[data-color="green"] { background-color: rgba(52,199,89,0.38) !important; }
body .llm-hl[data-color="blue"] { background-color: rgba(10,132,255,0.32) !important; }
body .llm-hl[data-color="pink"] { background-color: rgba(255,55,95,0.32) !important; }
body .llm-hl[data-color="orange"] { background-color: rgba(255,149,0,0.40) !important; }
b.llm-bio { font-weight: 700 !important; }
ruby.llm-ruby { ruby-position: over; }
ruby.llm-ruby rt { font-size: 0.5em !important; color: ${t.translationHex} !important; font-weight: 400 !important;
                   font-family: sans-serif !important; line-height: 1 !important; letter-spacing: 0 !important; }
.llm-gl-hide rt.llm-rt { display: none !important; }
body .llm-anchor { background-color: rgba(255,120,0,0.45) !important; border-radius: 3px; }
body .llm-find { background-color: rgba(255,120,0,0.55) !important; border-radius: 3px; }
body .llm-hl[data-style="underline"], body .llm-hl[data-style="wavy"] { background-color: transparent !important; text-decoration-thickness: 2px; text-underline-offset: 3px; border-radius: 0; }
body .llm-hl[data-style="underline"] { text-decoration-line: underline; text-decoration-style: solid; }
body .llm-hl[data-style="wavy"] { text-decoration-line: underline; text-decoration-style: wavy; }
body .llm-hl[data-style][data-color="yellow"] { text-decoration-color: rgb(255,204,0); }
body .llm-hl[data-style][data-color="green"] { text-decoration-color: rgb(52,199,89); }
body .llm-hl[data-style][data-color="blue"] { text-decoration-color: rgb(10,132,255); }
body .llm-hl[data-style][data-color="pink"] { text-decoration-color: rgb(255,55,95); }
body .llm-hl[data-style][data-color="orange"] { text-decoration-color: rgb(255,149,0); }
body .llm-hl[data-note="1"]:not([data-style]) { border-bottom: 2px solid $noteLine; }
$einkCss
''';
  }
}

/// Okuma ayarları (cihaza özel). Yalnızca vurgu rengi senkronlanır.
class ReaderSettings extends ChangeNotifier {
  final Directory dir;
  ReaderSettingsState state = const ReaderSettingsState();
  String? settingsStamp;
  VoidCallback? onSettingsChanged;
  bool _applyingRemote = false;
  bool systemDark = false;

  ReaderSettings(this.dir);

  Directory get fontDir => Directory(p.join(dir.path, 'Fonts'));
  File get _file => File(p.join(dir.path, 'settings-local.json'));

  Future<void> load() async {
    final j = await JsonFile(_file).read();
    if (j is Map<String, dynamic>) {
      state = ReaderSettingsState.fromJson(j);
      settingsStamp = j['settingsUpdatedAt'] as String?;
    }
    LanguageState.target = state.targetLanguage;
    await _installFonts();
    notifyListeners();
  }

  Future<void> _installFonts() async {
    await fontDir.create(recursive: true);
    for (final name in const [
      'BookerlyLCD_Rg.ttf',
      'BookerlyLCD_Bd.ttf',
      'BookerlyLCD_It.ttf',
      'BookerlyLCD_BdIt.ttf',
      'Literata-Regular.ttf'
    ]) {
      final f = File(p.join(fontDir.path, name));
      if (await f.exists()) continue;
      try {
        final data = await rootBundle.load('assets/fonts/$name');
        await f.writeAsBytes(data.buffer.asUint8List());
      } catch (_) {}
    }
  }

  String get _bookerlyCss {
    String face(String file, int w, String style) {
      final f = File(p.join(fontDir.path, file));
      return f.existsSync() ? "@font-face { font-family: 'BookerlyReader'; src: url('file://${f.path}'); font-weight: $w; font-style: $style; }\n" : '';
    }

    return face('BookerlyLCD_Rg.ttf', 400, 'normal') +
        face('BookerlyLCD_Bd.ttf', 700, 'normal') +
        face('BookerlyLCD_It.ttf', 400, 'italic') +
        face('BookerlyLCD_BdIt.ttf', 700, 'italic');
  }

  String get _literataCss {
    final f = File(p.join(fontDir.path, 'Literata-Regular.ttf'));
    return f.existsSync()
        ? "@font-face { font-family: 'LiterataReader'; src: url('file://${f.path}'); font-weight: 200 900; font-style: normal; }"
        : '';
  }

  String get css => state.css(switch (state.font) {
        ReaderFont.literata => _literataCss,
        ReaderFont.bookerly => _bookerlyCss + _literataCss,
        _ => '',
      });

  void update(ReaderSettingsState Function(ReaderSettingsState) f) {
    final old = state;
    final next = f(old);
    LanguageState.target = next.targetLanguage;
    state = next;
    _save();
    // Yalnızca vurgu rengi cihazlar arası senkronlanır.
    if (!_applyingRemote && next.highlightColor != old.highlightColor) {
      settingsStamp = IsoDate.now();
      _save();
      onSettingsChanged?.call();
    }
    notifyListeners();
  }

  void applyFromRemote(String stamp, ReaderSettingsState Function(ReaderSettingsState) f) {
    _applyingRemote = true;
    try {
      state = f(state);
      settingsStamp = stamp;
      _save();
      notifyListeners();
    } finally {
      _applyingRemote = false;
    }
  }

  void chooseTheme(ReaderTheme t) => update((s) {
        final n = s.copyWith(theme: t);
        if (!s.followSystem) return n;
        return systemDark ? n.copyWith(nightTheme: t) : n.copyWith(dayTheme: t);
      });

  /// Sistem görünümü değişince uygun temayı uygular.
  void applySystem(bool dark) {
    systemDark = dark;
    if (!state.followSystem) return;
    final t = dark ? state.nightTheme : state.dayTheme;
    if (state.theme != t) update((s) => s.copyWith(theme: t));
  }

  Future<void> _save() => JsonFile(_file).write({...state.toJson(), if (settingsStamp != null) 'settingsUpdatedAt': settingsStamp});
}
