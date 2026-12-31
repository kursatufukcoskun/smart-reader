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
  final bool bionic, readingRuler, paragraphFocus;
  final double rulerFraction;
  final int pacerWpm;
  final GlossLevel glossLevel;
  final TextAlignMode textAlign;
  final HyphenMode hyphenation;
  final ReaderFont font;
  final double fontScale, lineHeight, margin;
  final int maxWidthCh, fontWeight;
  final double paragraphSpacing, paragraphIndent, letterSpacing;
  final bool paperTexture, hideProgress;
  final String activeProfile;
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
  final bool ttsTechFilter;
  final int focusMinutes, breakMinutes;
  final int rsvpWpm;
  /// Okurken sıkılmayı önleyen yardımlar.
  final bool struggleHints, preChapterQuestions, stopHints;

  /// Kelime defterindeki kelimelerin metinde altı çizilsin mi (EPUB).
  final bool vocabRecall;
  /// Ara soru sıklığı (okunan kelime); 0 = kapalı.
  final int checkpointWords;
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
    this.paragraphFocus = false,
    this.rulerFraction = 0.42,
    this.pacerWpm = 0,
    this.glossLevel = GlossLevel.normal,
    this.textAlign = TextAlignMode.book,
    this.hyphenation = HyphenMode.book,
    this.font = ReaderFont.literata,
    this.fontScale = 1.1,
    this.lineHeight = 1.55,
    this.margin = 8,
    this.maxWidthCh = 0,
    this.fontWeight = 400,
    this.paragraphSpacing = 0.9,
    this.paragraphIndent = 0.0,
    this.letterSpacing = 0.0,
    this.paperTexture = false,
    this.hideProgress = false,
    this.activeProfile = '',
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
    this.ttsTechFilter = false,
    this.focusMinutes = 25,
    this.breakMinutes = 5,
    this.rsvpWpm = 300,
    this.vocabRecall = true,
    this.struggleHints = true,
    this.preChapterQuestions = true,
    this.stopHints = true,
    this.checkpointWords = 1500,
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
    bool? paragraphFocus,
    double? rulerFraction,
    int? pacerWpm,
    GlossLevel? glossLevel,
    TextAlignMode? textAlign,
    HyphenMode? hyphenation,
    ReaderFont? font,
    double? fontScale,
    double? lineHeight,
    double? margin,
    int? maxWidthCh,
    int? fontWeight,
    double? paragraphSpacing,
    double? paragraphIndent,
    double? letterSpacing,
    bool? paperTexture,
    bool? hideProgress,
    String? activeProfile,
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
    bool? ttsTechFilter,
    int? focusMinutes,
    int? breakMinutes,
    int? rsvpWpm,
    bool? vocabRecall,
    bool? struggleHints,
    bool? preChapterQuestions,
    bool? stopHints,
    int? checkpointWords,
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
        paragraphFocus: paragraphFocus ?? this.paragraphFocus,
        rulerFraction: rulerFraction ?? this.rulerFraction,
        pacerWpm: pacerWpm ?? this.pacerWpm,
        glossLevel: glossLevel ?? this.glossLevel,
        textAlign: textAlign ?? this.textAlign,
        hyphenation: hyphenation ?? this.hyphenation,
        font: font ?? this.font,
        fontScale: fontScale ?? this.fontScale,
        lineHeight: lineHeight ?? this.lineHeight,
        margin: margin ?? this.margin,
        maxWidthCh: maxWidthCh ?? this.maxWidthCh,
        fontWeight: fontWeight ?? this.fontWeight,
        paragraphSpacing: paragraphSpacing ?? this.paragraphSpacing,
        paragraphIndent: paragraphIndent ?? this.paragraphIndent,
        letterSpacing: letterSpacing ?? this.letterSpacing,
        paperTexture: paperTexture ?? this.paperTexture,
        hideProgress: hideProgress ?? this.hideProgress,
        activeProfile: activeProfile ?? this.activeProfile,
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
        ttsTechFilter: ttsTechFilter ?? this.ttsTechFilter,
        focusMinutes: focusMinutes ?? this.focusMinutes,
        breakMinutes: breakMinutes ?? this.breakMinutes,
        rsvpWpm: rsvpWpm ?? this.rsvpWpm,
        vocabRecall: vocabRecall ?? this.vocabRecall,
        struggleHints: struggleHints ?? this.struggleHints,
        preChapterQuestions: preChapterQuestions ?? this.preChapterQuestions,
        stopHints: stopHints ?? this.stopHints,
        checkpointWords: checkpointWords ?? this.checkpointWords,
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
        'paragraphFocus': paragraphFocus,
        'rulerFraction': rulerFraction,
        'pacerWpm': pacerWpm,
        'glossLevel': glossLevel.name,
        'textAlign': textAlign.name,
        'hyphenation': hyphenation.name,
        'font': font.name,
        'fontScale': fontScale,
        'lineHeight': lineHeight,
        'margin': margin,
        'maxWidthCh': maxWidthCh,
        'fontWeight': fontWeight,
        'paragraphSpacing': paragraphSpacing,
        'paragraphIndent': paragraphIndent,
        'letterSpacing': letterSpacing,
        'paperTexture': paperTexture,
        'hideProgress': hideProgress,
        'activeProfile': activeProfile,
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
        'ttsTechFilter': ttsTechFilter,
        'focusMinutes': focusMinutes,
        'breakMinutes': breakMinutes,
        'rsvpWpm': rsvpWpm,
        'vocabRecall': vocabRecall,
        'struggleHints': struggleHints,
        'preChapterQuestions': preChapterQuestions,
        'stopHints': stopHints,
        'checkpointWords': checkpointWords,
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
      paragraphFocus: j['paragraphFocus'] as bool? ?? false,
      rulerFraction: (ruler > 0.05 && ruler < 0.95) ? ruler : d.rulerFraction,
      pacerWpm: (j['pacerWpm'] as num?)?.toInt() ?? 0,
      glossLevel: _enum(GlossLevel.values, j['glossLevel'], d.glossLevel),
      textAlign: _enum(TextAlignMode.values, j['textAlign'], d.textAlign),
      hyphenation: _enum(HyphenMode.values, j['hyphenation'], d.hyphenation),
      font: ReaderFont.from(j['font'] as String?),
      fontScale: _pos(j['fontScale'], d.fontScale),
      lineHeight: _pos(j['lineHeight'], d.lineHeight),
      margin: _pos(j['margin'], d.margin),
      maxWidthCh: (j['maxWidthCh'] as num?)?.toInt() ?? d.maxWidthCh,
      fontWeight: ((j['fontWeight'] as num?)?.toInt() ?? d.fontWeight).clamp(300, 700),
      paragraphSpacing: ((j['paragraphSpacing'] as num?)?.toDouble() ?? d.paragraphSpacing).clamp(0.0, 2.5),
      paragraphIndent: ((j['paragraphIndent'] as num?)?.toDouble() ?? d.paragraphIndent).clamp(0.0, 3.0),
      letterSpacing: ((j['letterSpacing'] as num?)?.toDouble() ?? d.letterSpacing).clamp(-0.04, 0.15),
      paperTexture: j['paperTexture'] as bool? ?? false,
      hideProgress: j['hideProgress'] as bool? ?? false,
      activeProfile: j['activeProfile'] as String? ?? '',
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
      ttsTechFilter: j['ttsTechFilter'] as bool? ?? false,
      focusMinutes: (j['focusMinutes'] as num?)?.toInt() ?? d.focusMinutes,
      breakMinutes: (j['breakMinutes'] as num?)?.toInt() ?? d.breakMinutes,
      rsvpWpm: (j['rsvpWpm'] as num?)?.toInt() ?? d.rsvpWpm,
      vocabRecall: j['vocabRecall'] as bool? ?? d.vocabRecall,
      struggleHints: j['struggleHints'] as bool? ?? d.struggleHints,
      preChapterQuestions: j['preChapterQuestions'] as bool? ?? d.preChapterQuestions,
      stopHints: j['stopHints'] as bool? ?? d.stopHints,
      checkpointWords: (j['checkpointWords'] as num?)?.toInt() ?? d.checkpointWords,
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
    // Resim formüller: koyu temada ters çevrilip zemine, açık temada kâğıt rengine karışır.
    final inkCss = t.isDark
        ? 'body img.llm-ink { filter: invert(1) hue-rotate(180deg) brightness(0.88) !important; mix-blend-mode: screen; }'
        : 'body img.llm-ink { mix-blend-mode: multiply; }';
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
    final widthCss = maxWidthCh > 0 ? 'max-width: ${maxWidthCh}ch !important; margin: 0 auto !important; box-sizing: border-box !important;' : 'margin: 0 !important; max-width: none !important;';
    final weightCss = fontWeight != 400 ? 'font-weight: $fontWeight !important;' : '';
    final letterCss = letterSpacing.abs() > 0.001 ? 'letter-spacing: ${letterSpacing.toStringAsFixed(3)}em !important;' : '';
    final indentCss = paragraphIndent > 0.01 ? 'p + p { text-indent: ${paragraphIndent.toStringAsFixed(2)}em !important; }' : '';
    final pMargin = paragraphSpacing.toStringAsFixed(2);
    final grainOpacity = t.isDark ? '0.035' : '0.055';
    final codeBg = t.isDark ? 'rgba(255,255,255,0.07)' : 'rgba(0,0,0,0.045)';
    final codeBorder = t.isDark ? 'rgba(255,255,255,0.14)' : 'rgba(0,0,0,0.12)';
    final paperCss = paperTexture
        ? '''
body::before { content: ""; position: fixed; inset: 0; pointer-events: none; z-index: 9990; opacity: $grainOpacity;
  background-image: url("data:image/svg+xml;utf8,<svg xmlns='http://www.w3.org/2000/svg' width='140' height='140'><filter id='n'><feTurbulence type='fractalNoise' baseFrequency='0.85' numOctaves='3' stitchTiles='stitch'/></filter><rect width='100%' height='100%' filter='url(%23n)'/></svg>"); }'''
        : '';
    return '''
$fontFaces
html { -webkit-text-size-adjust: none !important; font-size: ${px}px !important; background: ${t.bgHex} !important; }
body { background: ${t.bgHex} !important; color: ${t.textHex} !important;
       font-family: ${font.css} !important; font-size: 1rem !important;
       line-height: $lineHeight !important; $weightCss $letterCss
       $widthCss padding: 1.5rem $margin% 5rem !important; }
body * { color: inherit !important; background-color: transparent !important;
         font-family: inherit !important; line-height: inherit !important; }
strong, b, h1, h2, h3, h4, h5, h6 { font-weight: 700 !important; }
pre, code, kbd, samp, pre *, code * {
  font-family: 'JetBrains Mono', 'SF Mono', ui-monospace, 'Cascadia Code', Menlo, Consolas, monospace !important;
  letter-spacing: 0 !important;
}
code, kbd, samp {
  font-size: 0.87em !important; padding: 0.08em 0.32em; border-radius: 4px;
  background-color: $codeBg !important;
}
pre {
  position: relative; padding: 1.9em 0.9em 0.85em !important; margin: 0.9em 0 !important;
  border-radius: 8px; background-color: $codeBg !important; border: 1px solid $codeBorder !important;
  overflow-x: auto !important; white-space: pre !important; line-height: 1.45 !important;
  tab-size: 4; text-indent: 0 !important;
}
pre code { background-color: transparent !important; padding: 0 !important; font-size: 0.84em !important; white-space: inherit !important; }
${t.isEink ? '''
.llm-tok-kw { font-weight: 700 !important; }
.llm-tok-cmt { font-style: italic !important; opacity: 0.72; }''' : t.isDark ? '''
.llm-tok-kw { color: #cba6f7 !important; font-weight: 600; }
.llm-tok-str { color: #a6e3a1 !important; }
.llm-tok-num { color: #fab387 !important; }
.llm-tok-cmt { color: #8c92a4 !important; font-style: italic; }
.llm-tok-fn { color: #89b4fa !important; }
.llm-tok-cls { color: #f9e2af !important; }''' : '''
.llm-tok-kw { color: #7c3aed !important; font-weight: 600; }
.llm-tok-str { color: #15803d !important; }
.llm-tok-num { color: #c2410c !important; }
.llm-tok-cmt { color: #64748b !important; font-style: italic; }
.llm-tok-fn { color: #1d4ed8 !important; }
.llm-tok-cls { color: #a16207 !important; }'''}
math, math * {
  font-family: 'STIX Two Math', 'Cambria Math', 'Latin Modern Math', 'DejaVu Serif', serif !important;
  line-height: 1.25 !important;
}
math[display="block"] { display: block !important; text-align: center !important; margin: 0.9em 0 !important; overflow-x: auto !important; }
.llm-code-bar, .llm-tbl-pin {
  position: absolute; top: 5px; right: 6px; display: flex; gap: 4px; z-index: 5;
  font-family: system-ui, -apple-system, sans-serif !important; font-size: 11px !important; line-height: 1 !important;
}
.llm-code-bar button, .llm-tbl-pin {
  border: 1px solid $codeBorder; border-radius: 99px; padding: 3px 8px; cursor: pointer;
  background: ${t.bgHex} !important; color: ${t.textHex} !important; opacity: 0.85;
  font-family: system-ui, -apple-system, sans-serif !important; font-size: 11px !important; line-height: 1.2 !important;
}
.llm-tbl-wrap { position: relative; overflow-x: auto; margin: 0.9em 0; }
body a, body a * { color: ${t.linkHex} !important; }
p { margin: 0 0 ${pMargin}em !important; }
$indentCss
$paperCss
$alignCss
$hyphCss
img, svg, video { max-width: 100% !important; height: auto !important; }
$imgFilter
$inkCss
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
body .llm-voc { text-decoration: underline dotted rgba(128,128,128,0.75); text-decoration-thickness: 1.5px; text-underline-offset: 4px; cursor: pointer; }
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

/// Tek dokunuşla uygulanan okuma görünümü profili (cihaza özel).
class ReadingProfile {
  final String id, name;
  final bool builtIn;
  final ReaderTheme theme;
  final ReaderFont font;
  final double fontScale, lineHeight, margin, paragraphSpacing, paragraphIndent, letterSpacing, warmth;
  final int maxWidthCh, fontWeight;
  final bool paperTexture, hideProgress, bionic, readingRuler, learnMode;
  final TranslationLayout translationLayout;

  const ReadingProfile({
    required this.id,
    required this.name,
    this.builtIn = false,
    required this.theme,
    required this.font,
    this.fontScale = 1.1,
    this.lineHeight = 1.55,
    this.margin = 8,
    this.maxWidthCh = 0,
    this.fontWeight = 400,
    this.paragraphSpacing = 0.9,
    this.paragraphIndent = 0.0,
    this.letterSpacing = 0.0,
    this.warmth = 0.0,
    this.paperTexture = false,
    this.hideProgress = false,
    this.bionic = false,
    this.readingRuler = false,
    this.learnMode = false,
    this.translationLayout = TranslationLayout.below,
  });

  static const List<ReadingProfile> defaults = [
    ReadingProfile(
      id: 'novel',
      name: 'Roman / Keyif',
      builtIn: true,
      theme: ReaderTheme.sepia,
      font: ReaderFont.bookerly,
      fontScale: 1.15,
      lineHeight: 1.6,
      margin: 10,
      maxWidthCh: 64,
      fontWeight: 400,
      paragraphSpacing: 0.35,
      paragraphIndent: 1.4,
      warmth: 0.12,
      paperTexture: true,
      hideProgress: true,
    ),
    ReadingProfile(
      id: 'study',
      name: 'Çalışma / Dil',
      builtIn: true,
      theme: ReaderTheme.cream,
      font: ReaderFont.literata,
      fontScale: 1.05,
      lineHeight: 1.65,
      margin: 6,
      maxWidthCh: 70,
      fontWeight: 400,
      paragraphSpacing: 1.0,
      paragraphIndent: 0.0,
      learnMode: true,
      translationLayout: TranslationLayout.side,
    ),
    ReadingProfile(
      id: 'night',
      name: 'Gece Yatmadan',
      builtIn: true,
      theme: ReaderTheme.forest,
      font: ReaderFont.bookerly,
      fontScale: 1.15,
      lineHeight: 1.65,
      margin: 10,
      maxWidthCh: 60,
      fontWeight: 400,
      paragraphSpacing: 0.8,
      warmth: 0.4,
      hideProgress: true,
    ),
    ReadingProfile(
      id: 'eink',
      name: 'E-ink / Odak',
      builtIn: true,
      theme: ReaderTheme.eink,
      font: ReaderFont.bookerly,
      fontScale: 1.15,
      lineHeight: 1.55,
      margin: 10,
      maxWidthCh: 62,
      fontWeight: 450,
      paragraphSpacing: 0.6,
      paragraphIndent: 1.0,
      paperTexture: true,
      hideProgress: true,
    ),
  ];

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'theme': theme.name,
        'font': font.name,
        'fontScale': fontScale,
        'lineHeight': lineHeight,
        'margin': margin,
        'maxWidthCh': maxWidthCh,
        'fontWeight': fontWeight,
        'paragraphSpacing': paragraphSpacing,
        'paragraphIndent': paragraphIndent,
        'letterSpacing': letterSpacing,
        'warmth': warmth,
        'paperTexture': paperTexture,
        'hideProgress': hideProgress,
        'bionic': bionic,
        'readingRuler': readingRuler,
        'learnMode': learnMode,
        'translationLayout': translationLayout.name,
      };

  factory ReadingProfile.fromJson(Map<String, dynamic> j) => ReadingProfile(
        id: j['id'] as String? ?? DateTime.now().millisecondsSinceEpoch.toString(),
        name: j['name'] as String? ?? 'Profil',
        theme: ReaderTheme.from(j['theme'] as String?),
        font: ReaderFont.from(j['font'] as String?),
        fontScale: (j['fontScale'] as num?)?.toDouble() ?? 1.1,
        lineHeight: (j['lineHeight'] as num?)?.toDouble() ?? 1.55,
        margin: (j['margin'] as num?)?.toDouble() ?? 8,
        maxWidthCh: (j['maxWidthCh'] as num?)?.toInt() ?? 0,
        fontWeight: (j['fontWeight'] as num?)?.toInt() ?? 400,
        paragraphSpacing: (j['paragraphSpacing'] as num?)?.toDouble() ?? 0.9,
        paragraphIndent: (j['paragraphIndent'] as num?)?.toDouble() ?? 0.0,
        letterSpacing: (j['letterSpacing'] as num?)?.toDouble() ?? 0.0,
        warmth: (j['warmth'] as num?)?.toDouble() ?? 0.0,
        paperTexture: j['paperTexture'] as bool? ?? false,
        hideProgress: j['hideProgress'] as bool? ?? false,
        bionic: j['bionic'] as bool? ?? false,
        readingRuler: j['readingRuler'] as bool? ?? false,
        learnMode: j['learnMode'] as bool? ?? false,
        translationLayout: TranslationLayout.values.firstWhere((e) => e.name == j['translationLayout'], orElse: () => TranslationLayout.below),
      );
}

/// Okuma ayarları (cihaza özel). Yalnızca vurgu rengi senkronlanır.
class ReaderSettings extends ChangeNotifier {
  final Directory dir;
  ReaderSettingsState state = const ReaderSettingsState();
  List<ReadingProfile> customProfiles = [];
  String? settingsStamp;
  VoidCallback? onSettingsChanged;
  bool _applyingRemote = false;
  bool systemDark = false;

  ReaderSettings(this.dir);

  Directory get fontDir => Directory(p.join(dir.path, 'Fonts'));
  File get _file => File(p.join(dir.path, 'settings-local.json'));
  File get _profilesFile => File(p.join(dir.path, 'reading-profiles.json'));

  List<ReadingProfile> get allProfiles => [...ReadingProfile.defaults, ...customProfiles];

  Future<void> load() async {
    final j = await JsonFile(_file).read();
    if (j is Map<String, dynamic>) {
      state = ReaderSettingsState.fromJson(j);
      settingsStamp = j['settingsUpdatedAt'] as String?;
    }
    final pj = await JsonFile(_profilesFile).read();
    if (pj is List) {
      customProfiles = pj.whereType<Map<String, dynamic>>().map(ReadingProfile.fromJson).toList();
    }
    LanguageState.target = state.targetLanguage;
    await _installFonts();
    notifyListeners();
  }

  void applyProfile(ReadingProfile p) => update((s) => s.copyWith(
        theme: p.theme,
        font: p.font,
        fontScale: p.fontScale,
        lineHeight: p.lineHeight,
        margin: p.margin,
        maxWidthCh: p.maxWidthCh,
        fontWeight: p.fontWeight,
        paragraphSpacing: p.paragraphSpacing,
        paragraphIndent: p.paragraphIndent,
        letterSpacing: p.letterSpacing,
        warmth: p.warmth,
        paperTexture: p.paperTexture,
        hideProgress: p.hideProgress,
        bionic: p.bionic,
        readingRuler: p.readingRuler,
        learnMode: p.learnMode,
        translationLayout: p.translationLayout,
        activeProfile: p.id,
      ));

  void saveCurrentAsProfile(String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return;
    final id = 'custom_${DateTime.now().millisecondsSinceEpoch}';
    final s = state;
    final p = ReadingProfile(
      id: id,
      name: trimmed,
      theme: s.theme,
      font: s.font,
      fontScale: s.fontScale,
      lineHeight: s.lineHeight,
      margin: s.margin,
      maxWidthCh: s.maxWidthCh,
      fontWeight: s.fontWeight,
      paragraphSpacing: s.paragraphSpacing,
      paragraphIndent: s.paragraphIndent,
      letterSpacing: s.letterSpacing,
      warmth: s.warmth,
      paperTexture: s.paperTexture,
      hideProgress: s.hideProgress,
      bionic: s.bionic,
      readingRuler: s.readingRuler,
      learnMode: s.learnMode,
      translationLayout: s.translationLayout,
    );
    customProfiles = [...customProfiles, p];
    JsonFile(_profilesFile).write(customProfiles.map((e) => e.toJson()).toList());
    update((x) => x.copyWith(activeProfile: id));
  }

  void deleteProfile(String id) {
    customProfiles = customProfiles.where((p) => p.id != id).toList();
    JsonFile(_profilesFile).write(customProfiles.map((e) => e.toJson()).toList());
    if (state.activeProfile == id) {
      update((x) => x.copyWith(activeProfile: ''));
    } else {
      notifyListeners();
    }
  }

  Future<void> _installFonts() async {
    await fontDir.create(recursive: true);
    for (final name in const [
      'BookerlyLCD_Rg.ttf',
      'BookerlyLCD_Bd.ttf',
      'BookerlyLCD_It.ttf',
      'BookerlyLCD_BdIt.ttf',
      'Literata-Regular.ttf',
      'Literata-Italic.ttf',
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
    final reg = File(p.join(fontDir.path, 'Literata-Regular.ttf'));
    final ita = File(p.join(fontDir.path, 'Literata-Italic.ttf'));
    final rCss = reg.existsSync()
        ? "@font-face { font-family: 'LiterataReader'; src: url('file://${reg.path}'); font-weight: 200 900; font-style: normal; }\n"
        : '';
    final iCss = ita.existsSync()
        ? "@font-face { font-family: 'LiterataReader'; src: url('file://${ita.path}'); font-weight: 200 900; font-style: italic; }\n"
        : '';
    return rCss + iCss;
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
