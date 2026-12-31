package com.kursat.reader.model

import android.content.Context
import android.content.SharedPreferences
import androidx.compose.ui.graphics.Color
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable
import kotlinx.serialization.encodeToString
import kotlinx.serialization.json.Json
import kotlin.math.roundToInt

fun colorFromHex(hex: String): Color {
    val clean = hex.trim().removePrefix("#")
    val expanded = if (clean.length == 3) {
        clean.map { "$it$it" }.joinToString("")
    } else clean
    val v = expanded.toLongOrNull(16) ?: 0xFFFFFFL
    return Color(
        red = ((v shr 16) and 0xFF).toInt(),
        green = ((v shr 8) and 0xFF).toInt(),
        blue = (v and 0xFF).toInt(),
        alpha = 0xFF
    )
}

@Serializable
enum class ReaderTheme {
    @SerialName("light") light,
    @SerialName("cream") cream,
    @SerialName("sepia") sepia,
    @SerialName("eink") eink,
    @SerialName("slate") slate,
    @SerialName("forest") forest,
    @SerialName("dark") dark,
    @SerialName("black") black;

    val title: String
        get() = when (this) {
            light -> "Açık"
            cream -> "Krem"
            sepia -> "Sepya"
            eink -> "E-ink"
            slate -> "Kurşun"
            forest -> "Orman"
            dark -> "Koyu"
            black -> "Siyah"
        }

    val bgHex: String
        get() = when (this) {
            light -> "#FFFFFF"
            cream -> "#FBF8F1"
            sepia -> "#F4ECD8"
            eink -> "#E8E7E2"
            slate -> "#25282E"
            forest -> "#1A2420"
            dark -> "#1C1C1E"
            black -> "#000000"
        }

    val textHex: String
        get() = when (this) {
            light -> "#1A1A1A"
            cream -> "#2A2520"
            sepia -> "#3B2F1E"
            eink -> "#161616"
            slate -> "#CFD4DC"
            forest -> "#CFE0D5"
            dark -> "#D8D8DA"
            black -> "#B8B8BC"
        }

    val linkHex: String
        get() = when (this) {
            light -> "#0A66C2"
            cream -> "#7C5329"
            sepia -> "#8A4B08"
            eink -> "#000000"
            slate -> "#8AB4F8"
            forest -> "#7EC8A4"
            dark -> "#7DB7FF"
            black -> "#6AA8F5"
        }

    val translationHex: String
        get() = when (this) {
            light -> "#9A3412"
            cream -> "#8B4513"
            sepia -> "#7C2D12"
            eink -> "#2E2E2E"
            slate -> "#F5B971"
            forest -> "#E9C46A"
            dark -> "#FDBA74"
            black -> "#FDBA74"
        }

    val isDark: Boolean get() = this == dark || this == black || this == slate || this == forest
    val isEink: Boolean get() = this == eink
    val color: Color get() = colorFromHex(bgHex)
    val textColor: Color get() = colorFromHex(textHex)
}

@Serializable
enum class ReadingMode {
    @SerialName("scroll") scroll,
    @SerialName("paged") paged;

    val title: String
        get() = when (this) {
            scroll -> "Sonsuz kaydırma"
            paged -> "Sayfa sayfa"
        }
}

@Serializable
enum class TranslationLayout {
    @SerialName("below") below,
    @SerialName("side") side,
    @SerialName("replace") replace;

    val title: String
        get() = when (this) {
            below -> "Altında"
            side -> "Yan yana"
            replace -> "Yerine"
        }
}

/** Kelime ipuçlarının yoğunluğu (paragraf başına kaç zor kelime işaretlenir). */
@Serializable
enum class GlossLevel(val perParagraph: Int) {
    @SerialName("few") few(2),
    @SerialName("normal") normal(4),
    @SerialName("many") many(8);

    val title: String
        get() = when (this) {
            few -> "Az"
            normal -> "Orta"
            many -> "Çok"
        }
}

/** Metin hizalaması: kitabın kendi stilini koru ya da zorla. */
@Serializable
enum class TextAlignMode {
    @SerialName("book") book,
    @SerialName("left") left,
    @SerialName("justify") justify;

    val title: String
        get() = when (this) {
            book -> "Kitaba göre"
            left -> "Sola"
            justify -> "İki yana"
        }
}

@Serializable
enum class HyphenMode {
    @SerialName("book") book,
    @SerialName("on") on,
    @SerialName("off") off;

    val title: String
        get() = when (this) {
            book -> "Kitaba göre"
            on -> "Açık"
            off -> "Kapalı"
        }
}

@Serializable
enum class ColumnMode {
    @SerialName("single") single,
    @SerialName("double") double;

    val title: String get() = if (this == single) "Tek kolon" else "Çift kolon"
}

/** Bookerly kişisel kullanım için iPad uygulamasındaki font dosyalarıyla birlikte gelir. */
@Serializable
enum class ReaderFont(val rawValue: String) {
    @SerialName("bookerly") bookerly("bookerly"),
    @SerialName("literata") literata("literata"),
    @SerialName("georgia") georgia("georgia"),
    @SerialName("palatino") palatino("palatino"),
    @SerialName("serif") serif("serif"),
    @SerialName("sans") sans("sans");

    val title: String
        get() = when (this) {
            bookerly -> "Bookerly"
            literata -> "Literata"
            georgia -> "Georgia"
            palatino -> "Palatino"
            serif -> "Noto Serif"
            sans -> "Roboto (Sans)"
        }

    val css: String
        get() = when (this) {
            bookerly -> "'BookerlyReader', 'LiterataReader', Georgia, 'Noto Serif', serif"
            literata -> "'LiterataReader', 'Literata', Georgia, 'Noto Serif', serif"
            georgia -> "Georgia, 'Noto Serif', 'Times New Roman', serif"
            palatino -> "Palatino, 'Palatino Linotype', 'Noto Serif', serif"
            serif -> "'Noto Serif', Georgia, serif"
            sans -> "Roboto, 'Noto Sans', sans-serif"
        }

    companion object {
        fun fromRaw(raw: String?): ReaderFont = when (raw) {
            "bookerly" -> bookerly
            "georgia" -> georgia
            "palatino" -> palatino
            "serif", "iowan", "newYork" -> serif
            "sans", "avenir" -> sans
            else -> literata
        }
    }
}

/** Vurgunun görünümü: dolgu, altı çizili veya dalgalı çizgi (kalemle çizilenler için). */
@Serializable
enum class HighlightStyle {
    @SerialName("highlight") highlight,
    @SerialName("underline") underline,
    @SerialName("wavy") wavy;

    val title: String
        get() = when (this) {
            highlight -> "Vurgu"
            underline -> "Altı çizili"
            wavy -> "Dalgalı"
        }
}

@Serializable
enum class HighlightColor {
    @SerialName("yellow") yellow,
    @SerialName("green") green,
    @SerialName("blue") blue,
    @SerialName("pink") pink,
    @SerialName("orange") orange;

    val title: String
        get() = when (this) {
            yellow -> "Sarı"
            green -> "Yeşil"
            blue -> "Mavi"
            pink -> "Pembe"
            orange -> "Turuncu"
        }

    val color: Color
        get() = when (this) {
            yellow -> Color(red = 1.0f, green = 0.84f, blue = 0.04f)
            green -> Color(red = 0.2f, green = 0.78f, blue = 0.35f)
            blue -> Color(red = 0.04f, green = 0.52f, blue = 1.0f)
            pink -> Color(red = 1.0f, green = 0.22f, blue = 0.37f)
            orange -> Color(red = 1.0f, green = 0.58f, blue = 0.0f)
        }
}

enum class LLMProvider(val rawValue: String) {
    claude("claude"),
    gemini("gemini");

    val title: String
        get() = when (this) {
            claude -> "Claude"
            gemini -> "Gemini"
        }
}

enum class LLMTier { fast, smart }

data class LLMConfig(
    val provider: LLMProvider,
    val model: String
) {
    /** Dilden bağımsız kimlik. */
    val baseID: String get() = "${provider.rawValue}:$model"
    /** Yanıtın dili hedef dile bağlı olduğundan önbellek anahtarına dil eklenir (Türkçe'de eski anahtar korunur). */
    val cacheID: String get() = baseID + LanguageState.target.cacheSuffix
}

data class ReaderSettingsState(
    val theme: ReaderTheme = ReaderTheme.sepia,
    /** Tema sistem görünümünü (açık/koyu) izler: gündüz teması ve gece teması ayrı tutulur. */
    val followSystem: Boolean = false,
    val dayTheme: ReaderTheme = ReaderTheme.light,
    val nightTheme: ReaderTheme = ReaderTheme.dark,
    /** Biyonik okuma: kelimelerin ilk harfleri kalın (yalnızca EPUB). */
    /** PDF'te sayfa kenarlarındaki boş beyaz boşluğu kırp (metin daha büyük görünür). */
    /** Yıllık kitap hedefi (0 = kapalı); cihaza özel. */
    val yearlyGoal: Int = 12,
    val cropMargins: Boolean = false,
    val bionic: Boolean = false,
    /** Satır odaklayıcı: ekranda yalnızca okunan şerit parlak kalır (yalnızca EPUB). */
    val readingRuler: Boolean = false,
    val paragraphFocus: Boolean = false,
    val rulerFraction: Double = 0.42,
    val pacerWpm: Int = 0,
    val glossLevel: GlossLevel = GlossLevel.normal,
    val textAlign: TextAlignMode = TextAlignMode.book,
    val hyphenation: HyphenMode = HyphenMode.book,
    val font: ReaderFont = ReaderFont.literata,
    val fontScale: Double = 1.1,
    val lineHeight: Double = 1.55,
    val margin: Double = 8.0,
    val maxWidthCh: Int = 0,
    val fontWeight: Int = 400,
    val paragraphSpacing: Double = 0.9,
    val paragraphIndent: Double = 0.0,
    val letterSpacing: Double = 0.0,
    val paperTexture: Boolean = false,
    val hideProgress: Boolean = false,
    val edgeBrightness: Boolean = true,
    val activeProfile: String = "",
    val provider: LLMProvider = LLMProvider.claude,
    val fastModel: String = "claude-haiku-5-5",
    val smartModel: String = "claude-sonnet-5-5",
    val geminiFastModel: String = "gemini-2.5-flash",
    val geminiSmartModel: String = "gemini-2.5-pro",
    val translationLayout: TranslationLayout = TranslationLayout.below,
    val dailyGoalMinutes: Int = 20,
    val reminderEnabled: Boolean = false,
    val reminderHour: Int = 20,
    val reminderMinute: Int = 0,
    val vocabReminderEnabled: Boolean = false,
    val columns: ColumnMode = ColumnMode.single,
    val highlightColor: HighlightColor = HighlightColor.yellow,
    /** Kalemle çizerken kullanılan stil (cihaza özel, senkronlanmaz) */
    val penStyle: HighlightStyle = HighlightStyle.highlight,
    val readingMode: ReadingMode = ReadingMode.scroll,
    val edgeTap: Boolean = false,
    /** Okuyucu açıkken ekran kendiliğinden kapanmasın (sesli okuma sırasında kapanabilir). Varsayılan: açık. */
    val keepAwake: Boolean = true,
    val warmth: Double = 0.0,
    /** Çeviri, sözlük ve açıklamaların dili */
    val targetLanguage: TargetLanguage = TargetLanguage.tr,
    /** Seslendirme dili; boşsa hedef dili izler */
    val ttsLanguageCode: String = "",
    val ttsEngine: TTSEngine = TTSEngine.system,
    /** Konuşma hızı çarpanı (1.0 = normal) */
    val ttsRate: Double = 1.0,
    val geminiVoice: String = "Kore",
    val geminiTTSModel: String = "gemini-3.8-flash-tts",
    /** Aylık Gemini ses bütçesi (USD), 0 = sınırsız */
    val ttsBudgetUSD: Double = 10.0,
    /** Çevrilerek okunan paragrafın çevirisini sayfaya da ekle (sayfa düzenini kaydırır, varsayılan kapalı) */
    val ttsShowInPage: Boolean = false,
    /** Teknik filtre: sesli okumada kod bloklarını, URL'leri ve akademik atıfları ([12], (Vaswani et al., 2017)) atla */
    val ttsTechFilter: Boolean = false,
    /** Hız okuma (RSVP) hızı, kelime/dk */
    val rsvpWpm: Int = 300,
    /** Sıkılmadan okuma: zorlanma önerisi, bölüm başı sorular, iyi bırakma yeri. */
    val struggleHints: Boolean = true,
    /** Kelime defterindeki kelimelerin metinde altı çizilsin mi (EPUB). */
    val vocabRecall: Boolean = true,
    val preChapterQuestions: Boolean = true,
    val stopHints: Boolean = true,
    /** Ara soru sıklığı (okunan kelime); 0 = kapalı. */
    val checkpointWords: Int = 1500,
    /** Dil öğrenme modu: ipuçları ve zor kelimeler seviyeye (CEFR) göre seçilir; bilinen kelimeler elenir. */
    val learnMode: Boolean = false,
    val learnAuto: Boolean = false,
    val learnLevel: String = "B1"
) {
    /** Seslendirmenin gerçek dili. */
    val ttsLanguage: TargetLanguage get() = TargetLanguage.fromCode(ttsLanguageCode) ?: targetLanguage

    fun config(tier: LLMTier): LLMConfig = when (provider to tier) {
        LLMProvider.claude to LLMTier.fast -> LLMConfig(LLMProvider.claude, fastModel)
        LLMProvider.claude to LLMTier.smart -> LLMConfig(LLMProvider.claude, smartModel)
        LLMProvider.gemini to LLMTier.fast -> LLMConfig(LLMProvider.gemini, geminiFastModel)
        LLMProvider.gemini to LLMTier.smart -> LLMConfig(LLMProvider.gemini, geminiSmartModel)
        else -> LLMConfig(LLMProvider.claude, fastModel)
    }

    val css: String
        get() {
            val t = theme
            val imgFilter = when {
                t.isEink -> "img, svg { filter: grayscale(1) contrast(1.2) !important; }"
                t.isDark -> "img { filter: brightness(0.85) contrast(1.05); }"
                else -> ""
            }
            // Resim formüller: koyu temada ters çevrilip zemine, açık temada kâğıt rengine karışır.
            val inkCss = if (t.isDark) {
                "body img.llm-ink { filter: invert(1) hue-rotate(180deg) brightness(0.88) !important; mix-blend-mode: screen; }"
            } else {
                "body img.llm-ink { mix-blend-mode: multiply; }"
            }
            val noteLine = if (t.isDark) "rgba(255,255,255,0.6)" else "rgba(0,0,0,0.45)"
            val einkCSS = if (t.isEink) """
                * { transition: none !important; animation: none !important; scroll-behavior: auto !important; }
                body a, body a * { text-decoration: underline !important; }
                ::selection { background: rgba(0, 0, 0, 0.25) !important; }
            """.trimIndent() else ""
            val fontFace = when (font) {
                ReaderFont.literata -> FontInstaller.literataCSS
                ReaderFont.bookerly -> FontInstaller.bookerlyCSS + FontInstaller.literataCSS
                else -> ""
            }
            val alignCss = if (textAlign == TextAlignMode.book) "" else
                "body p, body li, body blockquote, body dd, body td { text-align: ${if (textAlign == TextAlignMode.left) "left" else "justify"} !important; }"
            val hyphCss = if (hyphenation == HyphenMode.book) "" else
                "body { -webkit-hyphens: ${if (hyphenation == HyphenMode.on) "auto" else "none"} !important; hyphens: ${if (hyphenation == HyphenMode.on) "auto" else "none"} !important; }"
            val speakBg = if (t.isDark) "rgba(125,183,255,0.20)" else "rgba(255,196,0,0.24)"
            val px = (18.0 * fontScale).roundToInt()
            val widthCss = if (maxWidthCh > 0) "max-width: ${maxWidthCh}ch !important; margin: 0 auto !important; box-sizing: border-box !important;" else "margin: 0 !important; max-width: none !important;"
            val weightCss = if (fontWeight != 400) "font-weight: $fontWeight !important;" else ""
            val letterCss = if (kotlin.math.abs(letterSpacing) > 0.001) "letter-spacing: ${String.format(java.util.Locale.US, "%.3f", letterSpacing)}em !important;" else ""
            val indentCss = if (paragraphIndent > 0.01) "p + p { text-indent: ${String.format(java.util.Locale.US, "%.2f", paragraphIndent)}em !important; }" else ""
            val pMargin = String.format(java.util.Locale.US, "%.2f", paragraphSpacing)
            val grainOpacity = if (t.isDark) "0.035" else "0.055"
            val codeBg = if (t.isDark) "rgba(255,255,255,0.07)" else "rgba(0,0,0,0.045)"
            val codeBorder = if (t.isDark) "rgba(255,255,255,0.14)" else "rgba(0,0,0,0.12)"
            val paperCss = if (paperTexture) """
                body::before { content: ""; position: fixed; inset: 0; pointer-events: none; z-index: 9990; opacity: $grainOpacity;
                  background-image: url("data:image/svg+xml;utf8,<svg xmlns='http://www.w3.org/2000/svg' width='140' height='140'><filter id='n'><feTurbulence type='fractalNoise' baseFrequency='0.85' numOctaves='3' stitchTiles='stitch'/></filter><rect width='100%' height='100%' filter='url(%23n)'/></svg>"); }
            """.trimIndent() else ""
            return """
                $fontFace
                html { -webkit-text-size-adjust: none !important; font-size: ${px}px !important; background: ${t.bgHex} !important; }
                body { background: ${t.bgHex} !important; color: ${t.textHex} !important;
                       font-family: ${font.css} !important; font-size: 1rem !important;
                       line-height: $lineHeight !important; $weightCss $letterCss
                       $widthCss padding: 1.5rem ${margin}% 5rem !important; }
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
                ${if (t.isEink) """
                .llm-tok-kw { font-weight: 700 !important; }
                .llm-tok-cmt { font-style: italic !important; opacity: 0.72; }""" else if (t.isDark) """
                .llm-tok-kw { color: #cba6f7 !important; font-weight: 600; }
                .llm-tok-str { color: #a6e3a1 !important; }
                .llm-tok-num { color: #fab387 !important; }
                .llm-tok-cmt { color: #8c92a4 !important; font-style: italic; }
                .llm-tok-fn { color: #89b4fa !important; }
                .llm-tok-cls { color: #f9e2af !important; }""" else """
                .llm-tok-kw { color: #7c3aed !important; font-weight: 600; }
                .llm-tok-str { color: #15803d !important; }
                .llm-tok-num { color: #c2410c !important; }
                .llm-tok-cmt { color: #64748b !important; font-style: italic; }
                .llm-tok-fn { color: #1d4ed8 !important; }
                .llm-tok-cls { color: #a16207 !important; }"""}
                math, math * {
                  font-family: 'STIX Two Math', 'Cambria Math', 'Latin Modern Math', 'DejaVu Serif', serif !important;
                  line-height: 1.25 !important;
                }
                math[display="block"] { display: block !important; text-align: center !important; margin: 0.9em 0 !important; overflow-x: auto !important; }
                .llm-code-bar, .llm-tbl-pin {
                  position: absolute; top: 5px; right: 6px; display: flex; gap: 4px; z-index: 5;
                  font-family: Roboto, sans-serif !important; font-size: 11px !important; line-height: 1 !important;
                }
                .llm-code-bar button, .llm-tbl-pin {
                  border: 1px solid $codeBorder; border-radius: 99px; padding: 3px 8px;
                  background: ${t.bgHex} !important; color: ${t.textHex} !important; opacity: 0.85;
                  font-family: Roboto, sans-serif !important; font-size: 11px !important; line-height: 1.2 !important;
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
                $einkCSS
            """.trimIndent()
        }
}

/** Tek dokunuşla uygulanan okuma görünümü profili (cihaza özel). */
@Serializable
data class ReadingProfile(
    val id: String,
    val name: String,
    val builtIn: Boolean = false,
    val theme: ReaderTheme = ReaderTheme.sepia,
    val font: ReaderFont = ReaderFont.bookerly,
    val fontScale: Double = 1.1,
    val lineHeight: Double = 1.55,
    val margin: Double = 8.0,
    val maxWidthCh: Int = 0,
    val fontWeight: Int = 400,
    val paragraphSpacing: Double = 0.9,
    val paragraphIndent: Double = 0.0,
    val letterSpacing: Double = 0.0,
    val warmth: Double = 0.0,
    val paperTexture: Boolean = false,
    val hideProgress: Boolean = false,
    val bionic: Boolean = false,
    val readingRuler: Boolean = false,
    val learnMode: Boolean = false,
    val translationLayout: TranslationLayout = TranslationLayout.below
) {
    companion object {
        val defaults: List<ReadingProfile> = listOf(
            ReadingProfile(
                id = "novel",
                name = "Roman / Keyif",
                builtIn = true,
                theme = ReaderTheme.sepia,
                font = ReaderFont.bookerly,
                fontScale = 1.15,
                lineHeight = 1.6,
                margin = 10.0,
                maxWidthCh = 64,
                fontWeight = 400,
                paragraphSpacing = 0.35,
                paragraphIndent = 1.4,
                warmth = 0.12,
                paperTexture = true,
                hideProgress = true
            ),
            ReadingProfile(
                id = "study",
                name = "Çalışma / Dil",
                builtIn = true,
                theme = ReaderTheme.cream,
                font = ReaderFont.literata,
                fontScale = 1.05,
                lineHeight = 1.65,
                margin = 6.0,
                maxWidthCh = 70,
                fontWeight = 400,
                paragraphSpacing = 1.0,
                paragraphIndent = 0.0,
                learnMode = true,
                translationLayout = TranslationLayout.side
            ),
            ReadingProfile(
                id = "night",
                name = "Gece Yatmadan",
                builtIn = true,
                theme = ReaderTheme.forest,
                font = ReaderFont.bookerly,
                fontScale = 1.15,
                lineHeight = 1.65,
                margin = 10.0,
                maxWidthCh = 60,
                fontWeight = 400,
                paragraphSpacing = 0.8,
                warmth = 0.4,
                hideProgress = true
            ),
            ReadingProfile(
                id = "eink",
                name = "E-ink / Odak",
                builtIn = true,
                theme = ReaderTheme.eink,
                font = ReaderFont.bookerly,
                fontScale = 1.15,
                lineHeight = 1.55,
                margin = 10.0,
                maxWidthCh = 62,
                fontWeight = 450,
                paragraphSpacing = 0.6,
                paragraphIndent = 1.0,
                paperTexture = true,
                hideProgress = true
            )
        )
    }
}

class ReaderSettings(context: Context) {
    private val prefs: SharedPreferences =
        context.getSharedPreferences("reader_prefs", Context.MODE_PRIVATE)
    private val profileJson = Json { ignoreUnknownKeys = true; encodeDefaults = true }

    private val _state = MutableStateFlow(load()).also { LanguageState.target = it.value.targetLanguage }
    val state: StateFlow<ReaderSettingsState> = _state.asStateFlow()

    private val _customProfiles = MutableStateFlow(loadCustomProfiles())
    val customProfiles: StateFlow<List<ReadingProfile>> = _customProfiles.asStateFlow()

    val allProfiles: List<ReadingProfile> get() = ReadingProfile.defaults + _customProfiles.value

    val current: ReaderSettingsState get() = _state.value

    var onSettingsChanged: (() -> Unit)? = null
    private var applyingRemote = false

    private fun loadCustomProfiles(): List<ReadingProfile> {
        val raw = prefs.getString("readingProfilesJson", null) ?: return emptyList()
        return runCatching { profileJson.decodeFromString<List<ReadingProfile>>(raw) }.getOrDefault(emptyList())
    }

    private fun saveCustomProfiles(list: List<ReadingProfile>) {
        _customProfiles.value = list
        prefs.edit().putString("readingProfilesJson", profileJson.encodeToString(list)).apply()
    }

    fun applyProfile(p: ReadingProfile) = update { s ->
        s.copy(
            theme = p.theme,
            font = p.font,
            fontScale = p.fontScale,
            lineHeight = p.lineHeight,
            margin = p.margin,
            maxWidthCh = p.maxWidthCh,
            fontWeight = p.fontWeight,
            paragraphSpacing = p.paragraphSpacing,
            paragraphIndent = p.paragraphIndent,
            letterSpacing = p.letterSpacing,
            warmth = p.warmth,
            paperTexture = p.paperTexture,
            hideProgress = p.hideProgress,
            bionic = p.bionic,
            readingRuler = p.readingRuler,
            learnMode = p.learnMode,
            translationLayout = p.translationLayout,
            activeProfile = p.id
        )
    }

    fun saveCurrentAsProfile(name: String) {
        val trimmed = name.trim()
        if (trimmed.isEmpty()) return
        val id = "custom_${System.currentTimeMillis()}"
        val s = _state.value
        val p = ReadingProfile(
            id = id,
            name = trimmed,
            builtIn = false,
            theme = s.theme,
            font = s.font,
            fontScale = s.fontScale,
            lineHeight = s.lineHeight,
            margin = s.margin,
            maxWidthCh = s.maxWidthCh,
            fontWeight = s.fontWeight,
            paragraphSpacing = s.paragraphSpacing,
            paragraphIndent = s.paragraphIndent,
            letterSpacing = s.letterSpacing,
            warmth = s.warmth,
            paperTexture = s.paperTexture,
            hideProgress = s.hideProgress,
            bionic = s.bionic,
            readingRuler = s.readingRuler,
            learnMode = s.learnMode,
            translationLayout = s.translationLayout
        )
        saveCustomProfiles(_customProfiles.value + p)
        update { it.copy(activeProfile = id) }
    }

    fun deleteProfile(id: String) {
        saveCustomProfiles(_customProfiles.value.filterNot { it.id == id })
        if (_state.value.activeProfile == id) {
            update { it.copy(activeProfile = "") }
        }
    }

    private fun load(): ReaderSettingsState {
        val theme = ReaderTheme.entries.firstOrNull { it.name == prefs.getString("theme", null) } ?: ReaderTheme.sepia
        val yearlyGoal = prefs.getInt("yearlyGoal", 12)
        val cropMargins = prefs.getBoolean("cropMargins", false)
        val bionic = prefs.getBoolean("bionic", false)
        val readingRuler = prefs.getBoolean("readingRuler", false)
        val rulerFraction = prefs.getFloat("rulerFraction", 0.42f).toDouble().let { if (it > 0.05 && it < 0.95) it else 0.42 }
        val glossLevel = GlossLevel.entries.firstOrNull { it.name == prefs.getString("glossLevel", null) } ?: GlossLevel.normal
        val followSystem = prefs.getBoolean("followSystem", false)
        val dayTheme = ReaderTheme.entries.firstOrNull { it.name == prefs.getString("dayTheme", null) } ?: ReaderTheme.light
        val nightTheme = ReaderTheme.entries.firstOrNull { it.name == prefs.getString("nightTheme", null) } ?: ReaderTheme.dark
        val textAlign = TextAlignMode.entries.firstOrNull { it.name == prefs.getString("textAlign", null) } ?: TextAlignMode.book
        val hyphenation = HyphenMode.entries.firstOrNull { it.name == prefs.getString("hyphenation", null) } ?: HyphenMode.book
        val font = ReaderFont.fromRaw(prefs.getString("font", null))
        val fs = prefs.getFloat("fontScale", 1.1f).toDouble().let { if (it <= 0.0) 1.1 else it }
        val lh = prefs.getFloat("lineHeight", 1.55f).toDouble().let { if (it <= 0.0) 1.55 else it }
        val m = prefs.getFloat("margin", 8.0f).toDouble().let { if (it <= 0.0) 8.0 else it }
        val fastModel = prefs.getString("fastModel", "claude-haiku-5-5") ?: "claude-haiku-5-5"
        val smartModel = prefs.getString("smartModel", "claude-sonnet-5-5") ?: "claude-sonnet-5-5"
        val provider = LLMProvider.entries.firstOrNull { it.rawValue == prefs.getString("provider", null) } ?: LLMProvider.claude
        val geminiFast = prefs.getString("geminiFastModel", "gemini-2.5-flash") ?: "gemini-2.5-flash"
        val geminiSmart = prefs.getString("geminiSmartModel", "gemini-2.5-pro") ?: "gemini-2.5-pro"
        val warmth = prefs.getFloat("warmth", 0f).toDouble()
        val readingMode = ReadingMode.entries.firstOrNull { it.name == prefs.getString("readingMode", null) } ?: ReadingMode.scroll
        val edgeTap = prefs.getBoolean("edgeTap", false)
        val keepAwake = prefs.getBoolean("keepAwake", true)
        val columns = ColumnMode.entries.firstOrNull { it.name == prefs.getString("columns", null) } ?: ColumnMode.single
        val translationLayout = TranslationLayout.entries.firstOrNull { it.name == prefs.getString("translationLayout", null) } ?: TranslationLayout.below
        val dailyGoalMinutes = if (prefs.contains("dailyGoalMinutes")) prefs.getInt("dailyGoalMinutes", 20) else 20
        val reminderEnabled = prefs.getBoolean("reminderEnabled", false)
        val reminderHour = prefs.getInt("reminderHour", 20)
        val reminderMinute = prefs.getInt("reminderMinute", 0)
        val vocabReminderEnabled = prefs.getBoolean("vocabReminderEnabled", false)
        val highlightColor = HighlightColor.entries.firstOrNull { it.name == prefs.getString("highlightColor", null) } ?: HighlightColor.yellow
        val penStyle = HighlightStyle.entries.firstOrNull { it.name == prefs.getString("penStyle", null) } ?: HighlightStyle.highlight

        return ReaderSettingsState(
            theme = theme,
            yearlyGoal = yearlyGoal,
            cropMargins = cropMargins,
            bionic = bionic,
            readingRuler = readingRuler,
            paragraphFocus = prefs.getBoolean("paragraphFocus", false),
            rulerFraction = rulerFraction,
            pacerWpm = prefs.getInt("pacerWpm", 0),
            glossLevel = glossLevel,
            followSystem = followSystem,
            dayTheme = dayTheme,
            nightTheme = nightTheme,
            textAlign = textAlign,
            hyphenation = hyphenation,
            font = font,
            fontScale = fs,
            lineHeight = lh,
            margin = m,
            maxWidthCh = prefs.getInt("maxWidthCh", 0),
            fontWeight = prefs.getInt("fontWeight", 400).coerceIn(300, 700),
            paragraphSpacing = prefs.getFloat("paragraphSpacing", 0.9f).toDouble().coerceIn(0.0, 2.5),
            paragraphIndent = prefs.getFloat("paragraphIndent", 0.0f).toDouble().coerceIn(0.0, 3.0),
            letterSpacing = prefs.getFloat("letterSpacing", 0.0f).toDouble().coerceIn(-0.04, 0.15),
            paperTexture = prefs.getBoolean("paperTexture", false),
            hideProgress = prefs.getBoolean("hideProgress", false),
            edgeBrightness = prefs.getBoolean("edgeBrightness", true),
            activeProfile = prefs.getString("activeProfile", "") ?: "",
            provider = provider,
            fastModel = fastModel,
            smartModel = smartModel,
            geminiFastModel = geminiFast,
            geminiSmartModel = geminiSmart,
            translationLayout = translationLayout,
            dailyGoalMinutes = dailyGoalMinutes,
            reminderEnabled = reminderEnabled,
            reminderHour = reminderHour,
            reminderMinute = reminderMinute,
            vocabReminderEnabled = vocabReminderEnabled,
            columns = columns,
            highlightColor = highlightColor,
            penStyle = penStyle,
            readingMode = readingMode,
            edgeTap = edgeTap,
            keepAwake = keepAwake,
            warmth = warmth,
            targetLanguage = TargetLanguage.fromCode(prefs.getString("targetLanguage", null)) ?: TargetLanguage.tr,
            ttsLanguageCode = prefs.getString("ttsLanguageCode", "") ?: "",
            ttsEngine = TTSEngine.entries.firstOrNull { it.name == prefs.getString("ttsEngine", null) } ?: TTSEngine.system,
            ttsRate = prefs.getFloat("ttsRate", 1.0f).toDouble().let { if (it <= 0.0) 1.0 else it },
            geminiVoice = prefs.getString("geminiVoice", "Kore") ?: "Kore",
            geminiTTSModel = prefs.getString("geminiTTSModel", "gemini-3.8-flash-tts") ?: "gemini-3.8-flash-tts",
            ttsBudgetUSD = prefs.getFloat("ttsBudgetUSD", 10f).toDouble(),
            ttsShowInPage = prefs.getBoolean("ttsShowInPage", false),
            ttsTechFilter = prefs.getBoolean("ttsTechFilter", false),
            rsvpWpm = prefs.getInt("rsvpWpm", 300),
            struggleHints = prefs.getBoolean("struggleHints", true),
            vocabRecall = prefs.getBoolean("vocabRecall", true),
            preChapterQuestions = prefs.getBoolean("preChapterQuestions", true),
            stopHints = prefs.getBoolean("stopHints", true),
            checkpointWords = prefs.getInt("checkpointWords", 1500),
            learnMode = prefs.getBoolean("learnMode", false),
            learnAuto = prefs.getBoolean("learnAuto", false),
            learnLevel = prefs.getString("learnLevel", "B1") ?: "B1"
        )
    }

    // MARK: - Sistemle eşleşen tema

    var systemDark = false
        private set

    /** Sistem görünümü değişince (ya da ayar açılınca) uygun temayı uygular. */
    fun applySystem(dark: Boolean) {
        systemDark = dark
        val s = _state.value
        if (!s.followSystem) return
        val t = if (dark) s.nightTheme else s.dayTheme
        if (s.theme != t) update { it.copy(theme = t) }
    }

    /** Tema seçici: sistemle eşleşme açıkken seçim o anki görünümün (gündüz/gece) temasını belirler. */
    fun chooseTheme(t: ReaderTheme) = update { s ->
        val n = s.copy(theme = t)
        if (!s.followSystem) n else if (systemDark) n.copy(nightTheme = t) else n.copy(dayTheme = t)
    }

    fun setFollowSystem(on: Boolean) {
        update { s ->
            val n = s.copy(followSystem = on)
            if (!on) n else if (s.theme.isDark) n.copy(nightTheme = s.theme) else n.copy(dayTheme = s.theme)
        }
        if (on) applySystem(systemDark)
    }

    fun update(transform: (ReaderSettingsState) -> ReaderSettingsState) {
        val old = _state.value
        val next = transform(old)
        if (next == old) return
        LanguageState.target = next.targetLanguage
        _state.value = next
        saveToPrefs(next)
        // Yalnızca vurgu rengi cihazlar arası senkronlanır; yazı boyutu, tema vb. cihaza özeldir.
        if (!applyingRemote && next.highlightColor != old.highlightColor) {
            prefs.edit().putString("settingsUpdatedAt", IsoDate.now()).apply()
            onSettingsChanged?.invoke()
        }
    }

    fun applyFromRemote(stamp: String, transform: (ReaderSettingsState) -> ReaderSettingsState) {
        applyingRemote = true
        try {
            val next = transform(_state.value)
            _state.value = next
            saveToPrefs(next)
            prefs.edit().putString("settingsUpdatedAt", stamp).apply()
        } finally {
            applyingRemote = false
        }
    }

    var settingsStamp: String?
        get() = prefs.getString("settingsUpdatedAt", null)
        set(value) { prefs.edit().putString("settingsUpdatedAt", value).apply() }

    private fun saveToPrefs(s: ReaderSettingsState) {
        prefs.edit()
            .putString("theme", s.theme.name)
            .putInt("yearlyGoal", s.yearlyGoal)
            .putBoolean("cropMargins", s.cropMargins)
            .putBoolean("bionic", s.bionic)
            .putBoolean("readingRuler", s.readingRuler)
            .putBoolean("paragraphFocus", s.paragraphFocus)
            .putFloat("rulerFraction", s.rulerFraction.toFloat())
            .putInt("pacerWpm", s.pacerWpm)
            .putString("glossLevel", s.glossLevel.name)
            .putBoolean("followSystem", s.followSystem)
            .putString("dayTheme", s.dayTheme.name)
            .putString("nightTheme", s.nightTheme.name)
            .putString("textAlign", s.textAlign.name)
            .putString("hyphenation", s.hyphenation.name)
            .putString("font", s.font.rawValue)
            .putFloat("fontScale", s.fontScale.toFloat())
            .putFloat("lineHeight", s.lineHeight.toFloat())
            .putFloat("margin", s.margin.toFloat())
            .putInt("maxWidthCh", s.maxWidthCh)
            .putInt("fontWeight", s.fontWeight)
            .putFloat("paragraphSpacing", s.paragraphSpacing.toFloat())
            .putFloat("paragraphIndent", s.paragraphIndent.toFloat())
            .putFloat("letterSpacing", s.letterSpacing.toFloat())
            .putBoolean("paperTexture", s.paperTexture)
            .putBoolean("hideProgress", s.hideProgress)
            .putBoolean("edgeBrightness", s.edgeBrightness)
            .putString("activeProfile", s.activeProfile)
            .putString("provider", s.provider.rawValue)
            .putString("fastModel", s.fastModel)
            .putString("smartModel", s.smartModel)
            .putString("geminiFastModel", s.geminiFastModel)
            .putString("geminiSmartModel", s.geminiSmartModel)
            .putString("translationLayout", s.translationLayout.name)
            .putInt("dailyGoalMinutes", s.dailyGoalMinutes)
            .putBoolean("reminderEnabled", s.reminderEnabled)
            .putInt("reminderHour", s.reminderHour)
            .putInt("reminderMinute", s.reminderMinute)
            .putBoolean("vocabReminderEnabled", s.vocabReminderEnabled)
            .putString("columns", s.columns.name)
            .putString("highlightColor", s.highlightColor.name)
            .putString("penStyle", s.penStyle.name)
            .putString("readingMode", s.readingMode.name)
            .putBoolean("edgeTap", s.edgeTap)
            .putBoolean("keepAwake", s.keepAwake)
            .putFloat("warmth", s.warmth.toFloat())
            .putString("targetLanguage", s.targetLanguage.code)
            .putString("ttsLanguageCode", s.ttsLanguageCode)
            .putString("ttsEngine", s.ttsEngine.name)
            .putFloat("ttsRate", s.ttsRate.toFloat())
            .putString("geminiVoice", s.geminiVoice)
            .putString("geminiTTSModel", s.geminiTTSModel)
            .putFloat("ttsBudgetUSD", s.ttsBudgetUSD.toFloat())
            .putBoolean("ttsShowInPage", s.ttsShowInPage)
            .putBoolean("ttsTechFilter", s.ttsTechFilter)
            .putInt("rsvpWpm", s.rsvpWpm)
            .putBoolean("struggleHints", s.struggleHints)
            .putBoolean("vocabRecall", s.vocabRecall)
            .putBoolean("preChapterQuestions", s.preChapterQuestions)
            .putBoolean("stopHints", s.stopHints)
            .putInt("checkpointWords", s.checkpointWords)
            .putBoolean("learnMode", s.learnMode)
            .putBoolean("learnAuto", s.learnAuto)
            .putString("learnLevel", s.learnLevel)
            .apply()
    }
}

object FontInstaller {
    private val dir: java.io.File
        get() = java.io.File(Paths.base, "Fonts").apply { mkdirs() }

    fun install(context: Context) {
        try {
            val files = context.assets.list("fonts") ?: return
            for (name in files) {
                val dest = java.io.File(dir, name)
                if (dest.exists()) continue
                context.assets.open("fonts/$name").use { input ->
                    dest.outputStream().use { out -> input.copyTo(out) }
                }
            }
        } catch (_: Exception) {
        }
    }

    val bookerlyCSS: String
        get() {
            fun face(file: String, w: Int, style: String): String {
                val f = java.io.File(dir, file)
                return if (f.exists()) "@font-face { font-family: 'BookerlyReader'; src: url('file://${f.absolutePath}'); font-weight: $w; font-style: $style; }\n" else ""
            }
            return face("BookerlyLCD_Rg.ttf", 400, "normal") + face("BookerlyLCD_Bd.ttf", 700, "normal") +
                face("BookerlyLCD_It.ttf", 400, "italic") + face("BookerlyLCD_BdIt.ttf", 700, "italic")
        }

    val literataCSS: String
        get() {
            val reg = java.io.File(dir, "Literata-Regular.ttf")
            val ita = java.io.File(dir, "Literata-Italic.ttf")
            val rCss = if (reg.exists()) "@font-face { font-family: 'LiterataReader'; src: url('file://${reg.absolutePath}'); font-weight: 200 900; font-style: normal; }\n" else ""
            val iCss = if (ita.exists()) "@font-face { font-family: 'LiterataReader'; src: url('file://${ita.absolutePath}'); font-weight: 200 900; font-style: italic; }\n" else ""
            return rCss + iCss
        }
}

