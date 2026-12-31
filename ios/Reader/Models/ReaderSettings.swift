import SwiftUI

extension Color {
    init(hex: String) {
        var s = hex.trimmingCharacters(in: CharacterSet(charactersIn: "#"))
        if s.count == 3 { s = s.map { "\($0)\($0)" }.joined() }
        var v: UInt64 = 0
        Scanner(string: s).scanHexInt64(&v)
        self.init(
            red: Double((v >> 16) & 0xFF) / 255,
            green: Double((v >> 8) & 0xFF) / 255,
            blue: Double(v & 0xFF) / 255
        )
    }
}

enum ReaderTheme: String, CaseIterable, Identifiable, Codable {
    case light, cream, sepia, eink, slate, forest, dark, black
    var id: String { rawValue }

    var title: String {
        switch self {
        case .light: return "Açık"
        case .cream: return "Krem"
        case .sepia: return "Sepya"
        case .eink: return "E-ink"
        case .slate: return "Kurşun"
        case .forest: return "Orman"
        case .dark: return "Koyu"
        case .black: return "Siyah"
        }
    }
    var bgHex: String {
        switch self {
        case .light: return "#FFFFFF"
        case .cream: return "#FBF8F1"
        case .sepia: return "#F4ECD8"
        case .eink: return "#E8E7E2"
        case .slate: return "#25282E"
        case .forest: return "#1A2420"
        case .dark: return "#1C1C1E"
        case .black: return "#000000"
        }
    }
    var textHex: String {
        switch self {
        case .light: return "#1A1A1A"
        case .cream: return "#2A2520"
        case .sepia: return "#3B2F1E"
        case .eink: return "#161616"
        case .slate: return "#CFD4DC"
        case .forest: return "#CFE0D5"
        case .dark: return "#D8D8DA"
        case .black: return "#B8B8BC"
        }
    }
    var linkHex: String {
        switch self {
        case .light: return "#0A66C2"
        case .cream: return "#7C5329"
        case .sepia: return "#8A4B08"
        case .eink: return "#000000"
        case .slate: return "#8AB4F8"
        case .forest: return "#7EC8A4"
        case .dark: return "#7DB7FF"
        case .black: return "#6AA8F5"
        }
    }
    var translationHex: String {
        switch self {
        case .light: return "#9A3412"
        case .cream: return "#8B4513"
        case .sepia: return "#7C2D12"
        case .eink: return "#2E2E2E"
        case .slate: return "#F5B971"
        case .forest: return "#E9C46A"
        case .dark: return "#FDBA74"
        case .black: return "#FDBA74"
        }
    }
    var isDark: Bool { self == .dark || self == .black || self == .slate || self == .forest }
    var isEink: Bool { self == .eink }
    var color: Color { Color(hex: bgHex) }
    var textColor: Color { Color(hex: textHex) }
}

enum ReadingMode: String, CaseIterable, Identifiable {
    case scroll, paged
    var id: String { rawValue }
    var title: String {
        switch self {
        case .scroll: return "Sonsuz kaydırma"
        case .paged: return "Sayfa sayfa"
        }
    }
}

enum TranslationLayout: String, CaseIterable, Identifiable, Codable {
    case below, side, replace
    var id: String { rawValue }
    var title: String {
        switch self {
        case .below: return "Altında"
        case .side: return "Yan yana"
        case .replace: return "Yerine"
        }
    }
}

/// Metin hizalaması: kitabın kendi stilini koru ya da zorla.
enum TextAlignMode: String, CaseIterable, Identifiable {
    case book, left, justify
    var id: String { rawValue }
    var title: String {
        switch self {
        case .book: return "Kitaba göre"
        case .left: return "Sola"
        case .justify: return "İki yana"
        }
    }
}

enum HyphenMode: String, CaseIterable, Identifiable {
    case book, on, off
    var id: String { rawValue }
    var title: String {
        switch self {
        case .book: return "Kitaba göre"
        case .on: return "Açık"
        case .off: return "Kapalı"
        }
    }
}

/// Kelime ipuçlarının yoğunluğu (paragraf başına kaç zor kelime işaretlenir).
enum GlossLevel: String, CaseIterable, Identifiable {
    case few, normal, many
    var id: String { rawValue }
    var title: String {
        switch self {
        case .few: return "Az"
        case .normal: return "Orta"
        case .many: return "Çok"
        }
    }
    var perParagraph: Int {
        switch self {
        case .few: return 2
        case .normal: return 4
        case .many: return 8
        }
    }
}

enum ColumnMode: String, CaseIterable, Identifiable {
    case single, double
    var id: String { rawValue }
    var title: String { self == .single ? "Tek kolon" : "Çift kolon" }
}

enum ReaderFont: String, CaseIterable, Identifiable, Codable {
    case bookerly, georgia, palatino, iowan, newYork, sans, avenir
    var id: String { rawValue }

    var title: String {
        switch self {
        case .bookerly: return "Bookerly"
        case .georgia: return "Georgia"
        case .palatino: return "Palatino"
        case .iowan: return "Iowan Old Style"
        case .newYork: return "New York"
        case .sans: return "SF Pro"
        case .avenir: return "Avenir Next"
        }
    }
    var css: String {
        switch self {
        case .bookerly: return "'BookerlyReader', Georgia, serif"
        case .georgia: return "Georgia, 'Times New Roman', serif"
        case .palatino: return "Palatino, 'Palatino Linotype', serif"
        case .iowan: return "'Iowan Old Style', Georgia, serif"
        case .newYork: return "ui-serif, 'New York', Georgia, serif"
        case .sans: return "-apple-system, 'SF Pro Text', Helvetica, sans-serif"
        case .avenir: return "'Avenir Next', Helvetica, sans-serif"
        }
    }
}

/// Tek dokunuşla uygulanan okuma görünümü profili (cihaza özel).
struct ReadingProfile: Codable, Identifiable, Equatable {
    var id: String
    var name: String
    var builtIn: Bool = false
    var theme: ReaderTheme = .sepia
    var font: ReaderFont = .bookerly
    var fontScale: Double = 1.1
    var lineHeight: Double = 1.55
    var margin: Double = 8
    var maxWidthCh: Int = 0
    var fontWeight: Int = 400
    var paragraphSpacing: Double = 0.9
    var paragraphIndent: Double = 0.0
    var letterSpacing: Double = 0.0
    var warmth: Double = 0.0
    var paperTexture: Bool = false
    var hideProgress: Bool = false
    var bionic: Bool = false
    var readingRuler: Bool = false
    var learnMode: Bool = false
    var translationLayout: TranslationLayout = .below

    static let defaults: [ReadingProfile] = [
        ReadingProfile(
            id: "novel", name: "Roman / Keyif", builtIn: true,
            theme: .sepia, font: .bookerly, fontScale: 1.15, lineHeight: 1.6, margin: 10,
            maxWidthCh: 64, fontWeight: 400, paragraphSpacing: 0.35, paragraphIndent: 1.4,
            warmth: 0.12, paperTexture: true, hideProgress: true
        ),
        ReadingProfile(
            id: "study", name: "Çalışma / Dil", builtIn: true,
            theme: .cream, font: .newYork, fontScale: 1.05, lineHeight: 1.65, margin: 6,
            maxWidthCh: 70, fontWeight: 400, paragraphSpacing: 1.0, paragraphIndent: 0.0,
            learnMode: true, translationLayout: .side
        ),
        ReadingProfile(
            id: "night", name: "Gece Yatmadan", builtIn: true,
            theme: .forest, font: .bookerly, fontScale: 1.15, lineHeight: 1.65, margin: 10,
            maxWidthCh: 60, fontWeight: 400, paragraphSpacing: 0.8,
            warmth: 0.4, hideProgress: true
        ),
        ReadingProfile(
            id: "eink", name: "E-ink / Odak", builtIn: true,
            theme: .eink, font: .bookerly, fontScale: 1.15, lineHeight: 1.55, margin: 10,
            maxWidthCh: 62, fontWeight: 450, paragraphSpacing: 0.6, paragraphIndent: 1.0,
            paperTexture: true, hideProgress: true
        )
    ]
}

final class ReaderSettings: ObservableObject {
    private let d = UserDefaults.standard

    @Published var theme: ReaderTheme { didSet { d.set(theme.rawValue, forKey: "theme") } }
    /// Tema sistem görünümünü (açık/koyu) izler: gündüz teması ve gece teması ayrı tutulur.
    @Published var followSystem: Bool { didSet { d.set(followSystem, forKey: "followSystem") } }
    @Published var dayTheme: ReaderTheme { didSet { d.set(dayTheme.rawValue, forKey: "dayTheme") } }
    @Published var nightTheme: ReaderTheme { didSet { d.set(nightTheme.rawValue, forKey: "nightTheme") } }
    private(set) var systemDark = false
    /// Biyonik okuma: kelimelerin ilk harfleri kalın (yalnızca EPUB).
    @Published var bionic: Bool { didSet { d.set(bionic, forKey: "bionic") } }
    /// Satır odaklayıcı: ekranda yalnızca okunan şerit parlak kalır (yalnızca EPUB).
    @Published var readingRuler: Bool { didSet { d.set(readingRuler, forKey: "readingRuler") } }
    /// Paragraf odaklama: okunan paragraf dışını soldurur (yalnızca EPUB).
    @Published var paragraphFocus: Bool { didSet { d.set(paragraphFocus, forKey: "paragraphFocus") } }
    @Published var rulerFraction: Double { didSet { d.set(rulerFraction, forKey: "rulerFraction") } }
    /// Akıllı pacer hızı (0 = kendi okuma hızından başlat)
    @Published var pacerWpm: Int { didSet { d.set(pacerWpm, forKey: "pacerWpm") } }
    /// PDF'te sayfa kenarlarındaki boş beyaz boşluğu kırp (metin daha büyük görünür).
    /// Yıllık kitap hedefi (0 = kapalı); cihaza özel.
    @Published var yearlyGoal: Int { didSet { d.set(yearlyGoal, forKey: "yearlyGoal") } }
    @Published var cropMargins: Bool { didSet { d.set(cropMargins, forKey: "cropMargins") } }
    @Published var glossLevel: GlossLevel { didSet { d.set(glossLevel.rawValue, forKey: "glossLevel") } }
    @Published var textAlign: TextAlignMode { didSet { d.set(textAlign.rawValue, forKey: "textAlign") } }
    @Published var hyphenation: HyphenMode { didSet { d.set(hyphenation.rawValue, forKey: "hyphenation") } }

    /// Sistem görünümü değişince (ya da ayar açılınca) uygun temayı uygular.
    func applySystem(dark: Bool) {
        systemDark = dark
        guard followSystem else { return }
        let t = dark ? nightTheme : dayTheme
        if theme != t { theme = t }
    }

    /// Tema seçici: sistemle eşleşme açıkken seçim o anki görünümün (gündüz/gece) temasını belirler.
    func chooseTheme(_ t: ReaderTheme) {
        theme = t
        if followSystem {
            if systemDark { nightTheme = t } else { dayTheme = t }
        }
    }

    func setFollowSystem(_ on: Bool, systemDark dark: Bool) {
        systemDark = dark
        if on {
            if theme.isDark { nightTheme = theme } else { dayTheme = theme }
        }
        followSystem = on
        if on { applySystem(dark: dark) }
    }
    @Published var font: ReaderFont { didSet { d.set(font.rawValue, forKey: "font") } }
    /// 1.0 = 18px taban
    @Published var fontScale: Double { didSet { d.set(fontScale, forKey: "fontScale") } }
    @Published var lineHeight: Double { didSet { d.set(lineHeight, forKey: "lineHeight") } }
    /// Yan boşluk, genişliğin yüzdesi
    @Published var margin: Double { didSet { d.set(margin, forKey: "margin") } }
    /// Kaydırma modunda maksimum satır genişliği (0 = tam ekran, 45..85 karakter)
    @Published var maxWidthCh: Int { didSet { d.set(maxWidthCh, forKey: "maxWidthCh") } }
    /// Yazı kalınlığı (300..700)
    @Published var fontWeight: Int { didSet { d.set(fontWeight, forKey: "fontWeight") } }
    /// Paragraf alt boşluğu (em)
    @Published var paragraphSpacing: Double { didSet { d.set(paragraphSpacing, forKey: "paragraphSpacing") } }
    /// İlk satır girintisi (em)
    @Published var paragraphIndent: Double { didSet { d.set(paragraphIndent, forKey: "paragraphIndent") } }
    /// Harf aralığı (em)
    @Published var letterSpacing: Double { didSet { d.set(letterSpacing, forKey: "letterSpacing") } }
    /// Hafif kağıt dokusu (gren)
    @Published var paperTexture: Bool { didSet { d.set(paperTexture, forKey: "paperTexture") } }
    /// İlerlemeyi gizle (sakin okuma çubuğu)
    @Published var hideProgress: Bool { didSet { d.set(hideProgress, forKey: "hideProgress") } }
    /// Sol kenardan dikey sürükleyerek parlaklık ayarı
    @Published var edgeBrightness: Bool { didSet { d.set(edgeBrightness, forKey: "edgeBrightness") } }
    /// Son uygulanan profil kimliği
    @Published var activeProfile: String { didSet { d.set(activeProfile, forKey: "activeProfile") } }
    @Published var customProfiles: [ReadingProfile] = []

    var allProfiles: [ReadingProfile] { ReadingProfile.defaults + customProfiles }

    func applyProfile(_ p: ReadingProfile) {
        theme = p.theme
        font = p.font
        fontScale = p.fontScale
        lineHeight = p.lineHeight
        margin = p.margin
        maxWidthCh = p.maxWidthCh
        fontWeight = p.fontWeight
        paragraphSpacing = p.paragraphSpacing
        paragraphIndent = p.paragraphIndent
        letterSpacing = p.letterSpacing
        warmth = p.warmth
        paperTexture = p.paperTexture
        hideProgress = p.hideProgress
        bionic = p.bionic
        readingRuler = p.readingRuler
        learnMode = p.learnMode
        translationLayout = p.translationLayout
        activeProfile = p.id
    }

    func saveCurrentAsProfile(name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let id = "custom_\(Int(Date().timeIntervalSince1970 * 1000))"
        let p = ReadingProfile(
            id: id, name: trimmed, builtIn: false,
            theme: theme, font: font, fontScale: fontScale, lineHeight: lineHeight, margin: margin,
            maxWidthCh: maxWidthCh, fontWeight: fontWeight, paragraphSpacing: paragraphSpacing,
            paragraphIndent: paragraphIndent, letterSpacing: letterSpacing, warmth: warmth,
            paperTexture: paperTexture, hideProgress: hideProgress, bionic: bionic,
            readingRuler: readingRuler, learnMode: learnMode, translationLayout: translationLayout
        )
        customProfiles.append(p)
        if let data = try? JSONEncoder().encode(customProfiles) { d.set(data, forKey: "readingProfilesData") }
        activeProfile = id
    }

    func deleteProfile(_ id: String) {
        customProfiles.removeAll { $0.id == id }
        if let data = try? JSONEncoder().encode(customProfiles) { d.set(data, forKey: "readingProfilesData") }
        if activeProfile == id { activeProfile = "" }
    }
    @Published var provider: LLMProvider { didSet { d.set(provider.rawValue, forKey: "provider") } }
    // Claude modelleri (eski anahtarlar korunuyor)
    @Published var fastModel: String { didSet { d.set(fastModel, forKey: "fastModel") } }
    @Published var smartModel: String { didSet { d.set(smartModel, forKey: "smartModel") } }
    // Gemini modelleri
    @Published var geminiFastModel: String { didSet { d.set(geminiFastModel, forKey: "geminiFastModel") } }
    @Published var geminiSmartModel: String { didSet { d.set(geminiSmartModel, forKey: "geminiSmartModel") } }
    @Published var translationLayout: TranslationLayout { didSet { d.set(translationLayout.rawValue, forKey: "translationLayout") } }
    /// Günlük okuma hedefi (dakika), 0 = kapalı
    @Published var dailyGoalMinutes: Int { didSet { d.set(dailyGoalMinutes, forKey: "dailyGoalMinutes") } }
    @Published var reminderEnabled: Bool { didSet { d.set(reminderEnabled, forKey: "reminderEnabled") } }
    @Published var reminderHour: Int { didSet { d.set(reminderHour, forKey: "reminderHour") } }
    @Published var reminderMinute: Int { didSet { d.set(reminderMinute, forKey: "reminderMinute") } }
    @Published var vocabReminderEnabled: Bool { didSet { d.set(vocabReminderEnabled, forKey: "vocabReminderEnabled") } }
    @Published var columns: ColumnMode { didSet { d.set(columns.rawValue, forKey: "columns") } }
    @Published var highlightColor: HighlightColor { didSet { d.set(highlightColor.rawValue, forKey: "highlightColor") } }
    /// Apple Pencil ile çizerken kullanılan stil (cihaza özel, senkronlanmaz)
    @Published var penStyle: HighlightStyle { didSet { d.set(penStyle.rawValue, forKey: "penStyle") } }
    @Published var readingMode: ReadingMode { didSet { d.set(readingMode.rawValue, forKey: "readingMode") } }
    /// Kaydırma modunda kenara dokununca ekran boyu atlama
    @Published var edgeTap: Bool { didSet { d.set(edgeTap, forKey: "edgeTap") } }
    /// Okuyucu açıkken ekran kendiliğinden kapanmasın (sesli okuma sırasında kapanabilir). Varsayılan: açık.
    @Published var keepAwake: Bool { didSet { d.set(keepAwake, forKey: "keepAwake") } }
    /// Sıcak ışık filtresi (0 = kapalı ... 1 = en sıcak)
    @Published var warmth: Double { didSet { d.set(warmth, forKey: "warmth") } }
    /// Çeviri, sözlük ve açıklamaların dili
    @Published var targetLanguage: TargetLanguage { didSet { d.set(targetLanguage.rawValue, forKey: "targetLanguage") } }
    /// Seslendirme dili; boşsa hedef dili izler
    @Published var ttsLanguageCode: String { didSet { d.set(ttsLanguageCode, forKey: "ttsLanguageCode") } }
    @Published var ttsEngine: TTSEngine { didSet { d.set(ttsEngine.rawValue, forKey: "ttsEngine") } }
    /// Konuşma hızı çarpanı (1.0 = normal)
    @Published var ttsRate: Double { didSet { d.set(ttsRate, forKey: "ttsRate") } }
    @Published var geminiVoice: String { didSet { d.set(geminiVoice, forKey: "geminiVoice") } }
    @Published var geminiTTSModel: String { didSet { d.set(geminiTTSModel, forKey: "geminiTTSModel") } }
    /// Aylık Gemini ses bütçesi (USD), 0 = sınırsız
    @Published var ttsBudgetUSD: Double { didSet { d.set(ttsBudgetUSD, forKey: "ttsBudgetUSD") } }
    /// Çevrilerek okunan paragrafın çevirisini sayfaya da ekle (sayfa düzenini kaydırır, varsayılan kapalı)
    @Published var ttsShowInPage: Bool { didSet { d.set(ttsShowInPage, forKey: "ttsShowInPage") } }
    /// Teknik filtre: sesli okumada kod bloklarını, URL'leri ve akademik atıfları atla
    @Published var ttsTechFilter: Bool { didSet { d.set(ttsTechFilter, forKey: "ttsTechFilter") } }

    /// Hız okuma (RSVP) hızı, kelime/dk
    @Published var rsvpWpm: Int { didSet { d.set(rsvpWpm, forKey: "rsvpWpm") } }
    /// Sıkılmadan okuma: zorlanma önerisi, bölüm başı sorular, iyi bırakma yeri.
    /// Kelime defterindeki kelimelerin metinde altı çizilsin mi (EPUB).
    @Published var vocabRecall: Bool { didSet { d.set(vocabRecall, forKey: "vocabRecall") } }
    @Published var struggleHints: Bool { didSet { d.set(struggleHints, forKey: "struggleHints") } }
    @Published var preChapterQuestions: Bool { didSet { d.set(preChapterQuestions, forKey: "preChapterQuestions") } }
    @Published var stopHints: Bool { didSet { d.set(stopHints, forKey: "stopHints") } }
    /// Ara soru sıklığı (okunan kelime); 0 = kapalı.
    @Published var checkpointWords: Int { didSet { d.set(checkpointWords, forKey: "checkpointWords") } }
    /// Dil öğrenme modu: ipuçları ve zor kelimeler seviyeye (CEFR) göre seçilir; bilinen kelimeler elenir.
    @Published var learnMode: Bool { didSet { d.set(learnMode, forKey: "learnMode") } }
    @Published var learnAuto: Bool { didSet { d.set(learnAuto, forKey: "learnAuto") } }
    @Published var learnLevel: String { didSet { d.set(learnLevel, forKey: "learnLevel") } }

    /// Seslendirmenin gerçek dili.
    var ttsLanguage: TargetLanguage { TargetLanguage(rawValue: ttsLanguageCode) ?? targetLanguage }

    init() {
        theme = ReaderTheme(rawValue: d.string(forKey: "theme") ?? "") ?? .sepia
        font = ReaderFont(rawValue: d.string(forKey: "font") ?? "") ?? .bookerly
        let fs = d.double(forKey: "fontScale")
        fontScale = fs == 0 ? 1.1 : fs
        let lh = d.double(forKey: "lineHeight")
        lineHeight = lh == 0 ? 1.55 : lh
        let m = d.double(forKey: "margin")
        margin = m == 0 ? 8 : m
        maxWidthCh = d.integer(forKey: "maxWidthCh")
        let fw = d.integer(forKey: "fontWeight")
        fontWeight = fw == 0 ? 400 : min(700, max(300, fw))
        paragraphSpacing = d.object(forKey: "paragraphSpacing") as? Double ?? 0.9
        paragraphIndent = d.double(forKey: "paragraphIndent")
        letterSpacing = d.double(forKey: "letterSpacing")
        paperTexture = d.bool(forKey: "paperTexture")
        hideProgress = d.bool(forKey: "hideProgress")
        edgeBrightness = d.object(forKey: "edgeBrightness") as? Bool ?? true
        activeProfile = d.string(forKey: "activeProfile") ?? ""
        if let pdata = d.data(forKey: "readingProfilesData"),
           let list = try? JSONDecoder().decode([ReadingProfile].self, from: pdata) {
            customProfiles = list
        }
        fastModel = d.string(forKey: "fastModel") ?? "claude-haiku-5-5"
        smartModel = d.string(forKey: "smartModel") ?? "claude-sonnet-5-5"
        provider = LLMProvider(rawValue: d.string(forKey: "provider") ?? "") ?? .claude
        geminiFastModel = d.string(forKey: "geminiFastModel") ?? "gemini-2.5-flash"
        geminiSmartModel = d.string(forKey: "geminiSmartModel") ?? "gemini-2.5-pro"
        warmth = d.double(forKey: "warmth")
        targetLanguage = TargetLanguage(rawValue: d.string(forKey: "targetLanguage") ?? "") ?? .tr
        ttsLanguageCode = d.string(forKey: "ttsLanguageCode") ?? ""
        ttsEngine = TTSEngine(rawValue: d.string(forKey: "ttsEngine") ?? "") ?? .system
        let tr = d.double(forKey: "ttsRate")
        ttsRate = tr == 0 ? 1.0 : tr
        geminiVoice = d.string(forKey: "geminiVoice") ?? "Kore"
        geminiTTSModel = d.string(forKey: "geminiTTSModel") ?? "gemini-3.8-flash-tts"
        ttsBudgetUSD = d.object(forKey: "ttsBudgetUSD") as? Double ?? 10
        ttsShowInPage = d.bool(forKey: "ttsShowInPage")
        ttsTechFilter = d.bool(forKey: "ttsTechFilter")
        rsvpWpm = d.object(forKey: "rsvpWpm") as? Int ?? 300
        vocabRecall = d.object(forKey: "vocabRecall") as? Bool ?? true
        struggleHints = d.object(forKey: "struggleHints") as? Bool ?? true
        preChapterQuestions = d.object(forKey: "preChapterQuestions") as? Bool ?? true
        stopHints = d.object(forKey: "stopHints") as? Bool ?? true
        checkpointWords = d.object(forKey: "checkpointWords") as? Int ?? 1500
        learnMode = d.bool(forKey: "learnMode")
        learnAuto = d.bool(forKey: "learnAuto")
        learnLevel = d.string(forKey: "learnLevel") ?? "B1"
        readingMode = ReadingMode(rawValue: d.string(forKey: "readingMode") ?? "") ?? .scroll
        edgeTap = d.bool(forKey: "edgeTap")
        keepAwake = d.object(forKey: "keepAwake") as? Bool ?? true
        columns = ColumnMode(rawValue: d.string(forKey: "columns") ?? "") ?? .single
        translationLayout = TranslationLayout(rawValue: d.string(forKey: "translationLayout") ?? "") ?? .below
        dailyGoalMinutes = d.object(forKey: "dailyGoalMinutes") as? Int ?? 20
        reminderEnabled = d.bool(forKey: "reminderEnabled")
        reminderHour = d.object(forKey: "reminderHour") as? Int ?? 20
        reminderMinute = d.object(forKey: "reminderMinute") as? Int ?? 0
        vocabReminderEnabled = d.bool(forKey: "vocabReminderEnabled")
        highlightColor = HighlightColor(rawValue: d.string(forKey: "highlightColor") ?? "") ?? .yellow
        yearlyGoal = d.object(forKey: "yearlyGoal") as? Int ?? 12
        cropMargins = d.bool(forKey: "cropMargins")
        bionic = d.bool(forKey: "bionic")
        readingRuler = d.bool(forKey: "readingRuler")
        paragraphFocus = d.bool(forKey: "paragraphFocus")
        let rf = d.double(forKey: "rulerFraction")
        rulerFraction = rf > 0.05 && rf < 0.95 ? rf : 0.42
        pacerWpm = d.integer(forKey: "pacerWpm")
        glossLevel = GlossLevel(rawValue: d.string(forKey: "glossLevel") ?? "") ?? .normal
        followSystem = d.bool(forKey: "followSystem")
        dayTheme = ReaderTheme(rawValue: d.string(forKey: "dayTheme") ?? "") ?? .light
        nightTheme = ReaderTheme(rawValue: d.string(forKey: "nightTheme") ?? "") ?? .dark
        textAlign = TextAlignMode(rawValue: d.string(forKey: "textAlign") ?? "") ?? .book
        hyphenation = HyphenMode(rawValue: d.string(forKey: "hyphenation") ?? "") ?? .book
        penStyle = HighlightStyle(rawValue: d.string(forKey: "penStyle") ?? "") ?? .highlight
    }

    /// Seçili sağlayıcı için hızlı/güçlü model yapılandırması.
    func config(_ tier: LLMTier) -> LLMConfig {
        switch (provider, tier) {
        case (.claude, .fast): return LLMConfig(provider: .claude, model: fastModel)
        case (.claude, .smart): return LLMConfig(provider: .claude, model: smartModel)
        case (.gemini, .fast): return LLMConfig(provider: .gemini, model: geminiFastModel)
        case (.gemini, .smart): return LLMConfig(provider: .gemini, model: geminiSmartModel)
        }
    }

    /// EPUB sayfasına enjekte edilen CSS.
    var css: String {
        let t = theme
        let imgFilter: String
        if t.isEink { imgFilter = "img, svg { filter: grayscale(1) contrast(1.2) !important; }" }
        else if t.isDark { imgFilter = "img { filter: brightness(0.85) contrast(1.05); }" }
        else { imgFilter = "" }
        // Resim formüller: koyu temada ters çevrilip zemine, açık temada kâğıt rengine karışır.
        let inkCSS = t.isDark
            ? "body img.llm-ink { filter: invert(1) hue-rotate(180deg) brightness(0.88) !important; mix-blend-mode: screen; }"
            : "body img.llm-ink { mix-blend-mode: multiply; }"
        // E-ink: animasyon yok, bağlantılar altı çizili siyah, tam sayfa atlama
        let noteLine = t.isDark ? "rgba(255,255,255,0.6)" : "rgba(0,0,0,0.45)"
        let einkCSS = t.isEink ? """
        * { transition: none !important; animation: none !important; scroll-behavior: auto !important; }
        body a, body a * { text-decoration: underline !important; }
        ::selection { background: rgba(0, 0, 0, 0.25) !important; }
        """ : ""
        let alignCSS = textAlign == .book ? "" : "body p, body li, body blockquote, body dd, body td { text-align: \(textAlign == .left ? "left" : "justify") !important; }"
        let hyphCSS = hyphenation == .book ? "" : "body { -webkit-hyphens: \(hyphenation == .on ? "auto" : "none") !important; hyphens: \(hyphenation == .on ? "auto" : "none") !important; }"
        let fontFace = font == .bookerly ? FontInstaller.bookerlyCSS : ""
        let widthCSS = maxWidthCh > 0 ? "max-width: \(maxWidthCh)ch !important; margin: 0 auto !important; box-sizing: border-box !important;" : "margin: 0 !important; max-width: none !important;"
        let weightCSS = fontWeight != 400 ? "font-weight: \(fontWeight) !important;" : ""
        let letterCSS = abs(letterSpacing) > 0.001 ? String(format: "letter-spacing: %.3fem !important;", letterSpacing) : ""
        let indentCSS = paragraphIndent > 0.01 ? String(format: "p + p { text-indent: %.2fem !important; }", paragraphIndent) : ""
        let pMargin = String(format: "%.2f", paragraphSpacing)
        let grainOpacity = t.isDark ? "0.035" : "0.055"
        let codeBg = t.isDark ? "rgba(255,255,255,0.07)" : "rgba(0,0,0,0.045)"
        let codeBorder = t.isDark ? "rgba(255,255,255,0.14)" : "rgba(0,0,0,0.12)"
        let paperCSS = paperTexture ? """
        body::before { content: ""; position: fixed; inset: 0; pointer-events: none; z-index: 9990; opacity: \(grainOpacity);
          background-image: url("data:image/svg+xml;utf8,<svg xmlns='http://www.w3.org/2000/svg' width='140' height='140'><filter id='n'><feTurbulence type='fractalNoise' baseFrequency='0.85' numOctaves='3' stitchTiles='stitch'/></filter><rect width='100%' height='100%' filter='url(%23n)'/></svg>"); }
        """ : ""
        return """
        \(fontFace)
        html { -webkit-text-size-adjust: none !important; font-size: \(Int((18 * fontScale).rounded()))px !important; background: \(t.bgHex) !important; }
        body { background: \(t.bgHex) !important; color: \(t.textHex) !important;
               font-family: \(font.css) !important; font-size: 1rem !important;
               line-height: \(lineHeight) !important; \(weightCSS) \(letterCSS)
               \(widthCSS) padding: 1.5rem \(margin)% 5rem !important; }
        body * { color: inherit !important; background-color: transparent !important;
                 font-family: inherit !important; line-height: inherit !important; }
        strong, b, h1, h2, h3, h4, h5, h6 { font-weight: 700 !important; }
        pre, code, kbd, samp, pre *, code * {
          font-family: 'SF Mono', ui-monospace, 'JetBrains Mono', Menlo, Consolas, monospace !important;
          letter-spacing: 0 !important;
        }
        code, kbd, samp {
          font-size: 0.87em !important; padding: 0.08em 0.32em; border-radius: 4px;
          background-color: \(codeBg) !important;
        }
        pre {
          position: relative; padding: 1.9em 0.9em 0.85em !important; margin: 0.9em 0 !important;
          border-radius: 8px; background-color: \(codeBg) !important; border: 1px solid \(codeBorder) !important;
          overflow-x: auto !important; white-space: pre !important; line-height: 1.45 !important;
          tab-size: 4; text-indent: 0 !important;
        }
        pre code { background-color: transparent !important; padding: 0 !important; font-size: 0.84em !important; white-space: inherit !important; }
        \(t.isEink ? """
        .llm-tok-kw { font-weight: 700 !important; }
        .llm-tok-cmt { font-style: italic !important; opacity: 0.72; }
        """ : t.isDark ? """
        .llm-tok-kw { color: #cba6f7 !important; font-weight: 600; }
        .llm-tok-str { color: #a6e3a1 !important; }
        .llm-tok-num { color: #fab387 !important; }
        .llm-tok-cmt { color: #8c92a4 !important; font-style: italic; }
        .llm-tok-fn { color: #89b4fa !important; }
        .llm-tok-cls { color: #f9e2af !important; }
        """ : """
        .llm-tok-kw { color: #7c3aed !important; font-weight: 600; }
        .llm-tok-str { color: #15803d !important; }
        .llm-tok-num { color: #c2410c !important; }
        .llm-tok-cmt { color: #64748b !important; font-style: italic; }
        .llm-tok-fn { color: #1d4ed8 !important; }
        .llm-tok-cls { color: #a16207 !important; }
        """)
        math, math * {
          font-family: 'STIX Two Math', 'Cambria Math', 'Latin Modern Math', 'DejaVu Serif', serif !important;
          line-height: 1.25 !important;
        }
        math[display="block"] { display: block !important; text-align: center !important; margin: 0.9em 0 !important; overflow-x: auto !important; }
        .llm-code-bar, .llm-tbl-pin {
          position: absolute; top: 5px; right: 6px; display: flex; gap: 4px; z-index: 5;
          font-family: -apple-system, 'SF Pro Text', sans-serif !important; font-size: 11px !important; line-height: 1 !important;
        }
        .llm-code-bar button, .llm-tbl-pin {
          border: 1px solid \(codeBorder); border-radius: 99px; padding: 3px 8px;
          background: \(t.bgHex) !important; color: \(t.textHex) !important; opacity: 0.85;
          font-family: -apple-system, 'SF Pro Text', sans-serif !important; font-size: 11px !important; line-height: 1.2 !important;
        }
        .llm-tbl-wrap { position: relative; overflow-x: auto; margin: 0.9em 0; }
        body a, body a * { color: \(t.linkHex) !important; }
        p { margin: 0 0 \(pMargin)em !important; }
        \(indentCSS)
        \(paperCSS)
        \(alignCSS)
        \(hyphCSS)
        img, svg, video { max-width: 100% !important; height: auto !important; }
        \(imgFilter)
        \(inkCSS)
        ::selection { background: rgba(255, 190, 60, 0.45); }
        body .llm-tr { color: \(t.translationHex) !important; font-size: 0.93em; margin: -0.2em 0 1.1em; padding-left: 0.8em;
                       border-left: 3px solid \(t.translationHex); font-family: -apple-system, 'SF Pro Text', sans-serif !important; }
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
        .llm-hl { border-radius: 2px; }
        body .llm-speak { background-color: \(t.isDark ? "rgba(125,183,255,0.20)" : "rgba(255,196,0,0.24)") !important; border-radius: 4px; box-shadow: 0 0 0 4px \(t.isDark ? "rgba(125,183,255,0.20)" : "rgba(255,196,0,0.24)"); }
        body .llm-hl[data-color="yellow"] { background-color: rgba(255,214,10,0.42) !important; }
        body .llm-hl[data-color="green"] { background-color: rgba(52,199,89,0.38) !important; }
        body .llm-hl[data-color="blue"] { background-color: rgba(10,132,255,0.32) !important; }
        body .llm-hl[data-color="pink"] { background-color: rgba(255,55,95,0.32) !important; }
        body .llm-hl[data-color="orange"] { background-color: rgba(255,149,0,0.40) !important; }
        b.llm-bio { font-weight: 700 !important; }
        ruby.llm-ruby { ruby-position: over; }
        ruby.llm-ruby rt { font-size: 0.5em !important; color: \(t.translationHex) !important; font-weight: 400 !important;
                           font-family: -apple-system, 'SF Pro Text', sans-serif !important; line-height: 1 !important; letter-spacing: 0 !important; }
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
        body .llm-hl[data-note="1"]:not([data-style]) { border-bottom: 2px solid \(noteLine); }
        \(einkCSS)
        """
    }
}
