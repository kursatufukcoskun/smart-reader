import '../model/enums.dart';

/// Hafif dil tespiti: yazı sistemi + yaygın sözcük sayımı. Emin değilse null.
class LanguageDetect {
  static const _stop = <TargetLanguage, Set<String>>{
    TargetLanguage.en: {'the', 'and', 'of', 'to', 'in', 'that', 'was', 'he', 'she', 'it', 'with', 'for', 'his', 'her', 'had', 'you', 'not', 'but', 'is', 'on', 'as', 'they'},
    TargetLanguage.tr: {'ve', 'bir', 'bu', 'için', 'ile', 'de', 'da', 'o', 'ama', 'çok', 'gibi', 'daha', 'ne', 'var', 'ben', 'sen', 'değil', 'olarak', 'kadar', 'her', 'mi', 'ki'},
    TargetLanguage.de: {'der', 'die', 'das', 'und', 'nicht', 'ist', 'ich', 'er', 'sie', 'es', 'zu', 'mit', 'von', 'den', 'ein', 'eine', 'auf', 'dem', 'sich', 'für', 'war'},
    TargetLanguage.fr: {'le', 'la', 'les', 'et', 'de', 'des', 'un', 'une', 'que', 'il', 'elle', 'est', 'pas', 'pour', 'dans', 'qui', 'je', 'vous', 'avec', 'sur', 'du'},
    TargetLanguage.es: {'el', 'la', 'los', 'las', 'y', 'de', 'que', 'en', 'un', 'una', 'es', 'no', 'se', 'por', 'con', 'su', 'para', 'como', 'pero', 'lo', 'al'},
    TargetLanguage.it: {'il', 'lo', 'la', 'gli', 'le', 'e', 'di', 'che', 'un', 'una', 'è', 'non', 'per', 'con', 'si', 'del', 'della', 'in', 'ma', 'sono', 'come'},
    TargetLanguage.pt: {'o', 'a', 'os', 'as', 'e', 'de', 'que', 'um', 'uma', 'não', 'em', 'para', 'com', 'se', 'por', 'mais', 'mas', 'como', 'do', 'da', 'foi'},
    TargetLanguage.nl: {'de', 'het', 'een', 'en', 'van', 'ik', 'te', 'dat', 'die', 'in', 'is', 'niet', 'zijn', 'op', 'aan', 'met', 'als', 'voor', 'had', 'maar'},
  };

  static TargetLanguage? detect(String text) {
    var letters = 0, cyr = 0, arab = 0, kana = 0, hangul = 0, han = 0;
    for (final r in text.runes) {
      final ch = String.fromCharCode(r);
      if (!RegExp(r'\p{L}', unicode: true).hasMatch(ch)) continue;
      letters++;
      if (r >= 0x0400 && r <= 0x04FF) {
        cyr++;
      } else if ((r >= 0x0600 && r <= 0x06FF) || (r >= 0x0750 && r <= 0x077F)) {
        arab++;
      } else if ((r >= 0x3040 && r <= 0x30FF)) {
        kana++;
      } else if ((r >= 0xAC00 && r <= 0xD7AF) || (r >= 0x1100 && r <= 0x11FF)) {
        hangul++;
      } else if (r >= 0x4E00 && r <= 0x9FFF) {
        han++;
      }
    }
    if (letters < 12) return null;
    double share(int n) => n / letters;
    if (share(cyr) > 0.5) return TargetLanguage.ru;
    if (share(arab) > 0.5) return TargetLanguage.ar;
    if (share(kana) > 0.2) return TargetLanguage.ja;
    if (share(hangul) > 0.5) return TargetLanguage.ko;
    if (share(han) > 0.5) return TargetLanguage.zh;

    final words = text.toLowerCase().split(RegExp(r'[^\p{L}]+', unicode: true)).where((w) => w.isNotEmpty).toList();
    if (words.length < 4) return null;
    final scores = {for (final e in _stop.entries) e.key: words.where(e.value.contains).length};
    // Türkçe'ye özgü harfler güçlü işaret
    final trChars = text.split('').where('ğĞışŞİı'.contains).length;
    if (trChars > 0) scores[TargetLanguage.tr] = scores[TargetLanguage.tr]! + (trChars > 4 ? 4 : trChars);
    final best = scores.entries.reduce((a, b) => b.value > a.value ? b : a);
    return best.value >= 2 ? best.key : null;
  }
}
