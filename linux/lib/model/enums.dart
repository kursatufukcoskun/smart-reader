import 'dart:ui';

enum HighlightColor {
  yellow('Sarı', Color(0xFFFFD60A)),
  green('Yeşil', Color(0xFF34C759)),
  blue('Mavi', Color(0xFF0A84FF)),
  pink('Pembe', Color(0xFFFF375F)),
  orange('Turuncu', Color(0xFFFF9500));

  final String title;
  final Color color;
  const HighlightColor(this.title, this.color);

  static HighlightColor from(String? s) =>
      HighlightColor.values.firstWhere((e) => e.name == s, orElse: () => HighlightColor.yellow);
}

enum HighlightStyle {
  highlight('Vurgu'),
  underline('Altı çizili'),
  wavy('Dalgalı');

  final String title;
  const HighlightStyle(this.title);

  static HighlightStyle? from(String? s) {
    for (final e in HighlightStyle.values) {
      if (e.name == s) return e;
    }
    return null;
  }
}

enum ReaderTheme {
  light('Açık', '#FFFFFF', '#1A1A1A', '#0A66C2', '#9A3412'),
  cream('Krem', '#FBF8F1', '#2A2520', '#7C5329', '#8B4513'),
  sepia('Sepya', '#F4ECD8', '#3B2F1E', '#8A4B08', '#7C2D12'),
  eink('E-ink', '#E8E7E2', '#161616', '#000000', '#2E2E2E'),
  slate('Kurşun', '#25282E', '#CFD4DC', '#8AB4F8', '#F5B971'),
  forest('Orman', '#1A2420', '#CFE0D5', '#7EC8A4', '#E9C46A'),
  dark('Koyu', '#1C1C1E', '#D8D8DA', '#7DB7FF', '#FDBA74'),
  black('Siyah', '#000000', '#B8B8BC', '#6AA8F5', '#FDBA74');

  final String title, bgHex, textHex, linkHex, translationHex;
  const ReaderTheme(this.title, this.bgHex, this.textHex, this.linkHex, this.translationHex);

  bool get isDark => this == dark || this == black || this == slate || this == forest;
  bool get isEink => this == eink;

  Color get bg => _hex(bgHex);
  Color get text => _hex(textHex);

  static Color _hex(String h) => Color(0xFF000000 | int.parse(h.substring(1), radix: 16));

  static ReaderTheme from(String? s) => ReaderTheme.values.firstWhere((e) => e.name == s, orElse: () => ReaderTheme.sepia);
}

enum ReadingMode {
  scroll('Sonsuz kaydırma'),
  paged('Sayfa sayfa');

  final String title;
  const ReadingMode(this.title);
}

enum TranslationLayout {
  below('Altında'),
  side('Yan yana'),
  replace('Yerine');

  final String title;
  const TranslationLayout(this.title);
}

enum GlossLevel {
  few('Az', 2),
  normal('Orta', 4),
  many('Çok', 8);

  final String title;
  final int perParagraph;
  const GlossLevel(this.title, this.perParagraph);
}

enum TextAlignMode {
  book('Kitaba göre'),
  left('Sola'),
  justify('İki yana');

  final String title;
  const TextAlignMode(this.title);
}

enum HyphenMode {
  book('Kitaba göre'),
  on('Açık'),
  off('Kapalı');

  final String title;
  const HyphenMode(this.title);
}

enum ColumnMode {
  single('Tek kolon'),
  double('Çift kolon');

  final String title;
  const ColumnMode(this.title);
}

enum ReaderFont {
  bookerly('Bookerly', "'BookerlyReader', 'LiterataReader', Georgia, 'Noto Serif', serif"),
  literata('Literata', "'LiterataReader', 'Literata', Georgia, 'Noto Serif', serif"),
  georgia('Georgia', "Georgia, 'Noto Serif', 'Times New Roman', serif"),
  palatino('Palatino', "Palatino, 'Palatino Linotype', 'Noto Serif', serif"),
  serif('Noto Serif', "'Noto Serif', Georgia, serif"),
  sans('Sans', "Roboto, 'Noto Sans', 'DejaVu Sans', sans-serif");

  final String title, css;
  const ReaderFont(this.title, this.css);

  static ReaderFont from(String? s) => ReaderFont.values.firstWhere((e) => e.name == s, orElse: () => ReaderFont.literata);
}

enum LLMProvider {
  claude('Claude'),
  gemini('Gemini');

  final String title;
  const LLMProvider(this.title);

  static LLMProvider from(String? s) => LLMProvider.values.firstWhere((e) => e.name == s, orElse: () => LLMProvider.claude);
}

enum LLMTier { fast, smart }

/// Çeviri, sözlük ve seslendirme için seçilebilen diller.
enum TargetLanguage {
  tr('Türkçe', 'Turkish'),
  en('İngilizce', 'English'),
  de('Almanca', 'German'),
  fr('Fransızca', 'French'),
  es('İspanyolca', 'Spanish'),
  it('İtalyanca', 'Italian'),
  pt('Portekizce', 'Portuguese'),
  nl('Felemenkçe', 'Dutch'),
  ru('Rusça', 'Russian'),
  ar('Arapça', 'Arabic'),
  ja('Japonca', 'Japanese'),
  ko('Korece', 'Korean'),
  zh('Çince', 'Chinese');

  final String title, englishName;
  const TargetLanguage(this.title, this.englishName);

  String get code => name;

  /// Önbellek anahtarına eklenen ek. Türkçe'de boş (eski önbellek korunur).
  String get cacheSuffix => this == tr ? '' : ':$code';

  static TargetLanguage? fromCode(String? c) {
    for (final e in TargetLanguage.values) {
      if (e.name == c) return e;
    }
    return null;
  }
}

/// Seçili hedef dil; istemler ve önbellek anahtarları her yerden okur.
class LanguageState {
  static TargetLanguage target = TargetLanguage.tr;
}

enum TTSEngine {
  system('Sistem sesi'),
  gemini('Gemini (doğal ses)');

  final String title;
  const TTSEngine(this.title);
}
