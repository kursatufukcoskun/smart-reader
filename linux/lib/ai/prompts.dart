import 'dart:convert';

import '../model/enums.dart';

/// Android `Prompts.kt` ile birebir istemler (aynı kitap, aynı yanıt kalitesi).
class Prompts {
  static String get lang => LanguageState.target.englishName;

  static String get assistantSystem =>
      'You are a language assistant sitting next to a reader of foreign-language books. The reader\'s language is $lang. '
      'ALWAYS answer in $lang (including any section labels); keep source-language terms in their original form. '
      'Do not use headings (#), tables or code blocks; only **bold**, *italic* and "• " bullets at the line start. '
      r'If you write math formulas, wrap them in $...$ (inline) or $$...$$ (display block); never output bare LaTeX commands outside $. '
      'No filler introduction or closing sentence; go straight to the content.';

  static String get technicalSystem =>
      'You are a senior AI, operating systems, and computer architecture tutor helping a technical reader. '
      'ALWAYS answer in $lang (including section headings); keep technical terms in their original form. '
      r'Format answers cleanly in Markdown: use ### headings, **bold**, "• " bullets, compact Markdown tables for step-by-step trace tables, fenced code blocks when helpful, and clean LaTeX math wrapped in $...$ (inline) or $$...$$ on its own lines (display block). Never emit bare LaTeX commands outside $ delimiters. '
      'No filler introduction or closing sentence; go straight to the content.';

  static String get translatorSystem => translatorSystemFor(LanguageState.target);

  static String translatorSystemFor(TargetLanguage target) =>
      'You are an expert literary translator. Translate the given text into ${target.englishName}, faithfully but naturally, as a skilled native editor would: '
      'keep the author\'s tone and register, render idioms by meaning, and never summarize or omit anything. Output only the requested format.';

  static String get summarySystem =>
      'You are a meticulous reading assistant. Summarize the given text in $lang. Do not use headings (#) or tables; use **bold** and "• " bullets at the line start.';

  static String highlightSynthesis(String text, String scope) => '''
Aşağıda bir okurun kitaplardan seçtiği vurgular ve yazdığı notlar var (kapsam: $scope). Şunları yap:
1) Ortak temaları ve sık geçen fikirleri çıkar.
2) Kitaplar arasında ilginç bağlantılar ya da çelişkiler varsa belirt.
3) Notlarımdan yola çıkarak 3-5 maddelik bir sentez ve düşünmeye değer iki soru yaz.
Yalnızca verilen metne dayan; kitap adlarını anarak hangi fikrin nereden geldiğini göster.

<vurgular>
$text
</vurgular>''';

  static String critique(String passage, String paragraph, String bookTitle) => '''
Kitap: $bookTitle
Aşağıdaki pasajı eleştirel okumak istiyorum. Kısa ve net yaz:
• Yazarın burada ileri sürdüğü ana iddia/argüman nedir?
• Dayandığı örtük varsayımlar neler?
• Olası zayıf noktalar, eksikler ya da karşı argümanlar neler? (bilinen karşıt görüşleri/literatürü anabilirsin, ama bunun kitaptan değil genel bilgiden geldiğini belirt)
• Bu argümanı sınamak için hangi soruyu sormalıyım?

Pasaj: "$passage"
Bağlam paragrafı: $paragraph''';

  /// Teknik pasaj/algoritma/mekanizma için küçük somut örnekle adım adım izleme (trace).
  static String trace(String passage, String paragraph, String bookTitle) => '''
Kitap: $bookTitle
Aşağıdaki teknik kavramı, algoritmayı veya mekanizmayı **küçük somut bir örnekle adım adım izle (trace)** ($lang dilinde):
• **Özet:** Ne yaptığını 1-2 cümlede net özetle.
• **Somut örnek & adım adım izleme:** Çok küçük ve somut bir veriyle (ör. 4 elemanlı dizi, 2x2 matris, 8/32-bit adres, 3-4 adımlık durum geçişi) her adımı tek tek göster.
• **Maliyet & donanım/sistem etkisi:** Zaman/bellek karmaşıklığı veya donanım etkisi (önbellek, bellek erişimi, paralellik, gecikme — uygunsa).
• **Kritik uç durum / tuzak:** Gözden kaçan en önemli detay.

Seçim: "$passage"
Bağlam: $paragraph''';

  /// Kod bloğu analizi: özet, adım adım izleme, karmaşıklık ve tuzaklar.
  static String codeAnalyze(String code, String context, String bookTitle) => '''
Kitap: $bookTitle
Aşağıdaki kod bloğunu teknik okur için $lang dilinde çözümle:
• **Ne yapar:** Tek cümlede temel amaç.
• **Adım adım yürütme (trace):** Küçük bir girdiyle satır/aşama bazında akışı göster.
• **Karmaşıklık ve donanım maliyeti:** Zaman/bellek (Big-O) ve varsa bellek yerleşimi / paralellik / sistem etkisi.
• **Dikkat edilecek ince nokta:** Olası sınır durumu, eşzamanlılık veya performans tuzağı.

Kod:
$code${context.isEmpty ? '' : '\n\nÇevreleyen bağlam:\n$context'}''';

  /// Kod dönüştürme için sistem istemi (temiz, çalıştırılabilir kod çıktısına izin verir).
  static String get codeConvertSystem =>
      'You are a senior systems and ML engineer assisting a technical reader. Answer in $lang. '
      'Produce clean, idiomatic, runnable code with concise inline comments in $lang, followed by 2-3 short "• " bullets on key idioms, edge cases, or performance trade-offs. '
      'No filler intro or outro.';

  /// Sözde kodu veya bir kod bloğunu hedef programlama diline dönüştürür.
  static String codeConvert(String code, String targetLang, String context, String bookTitle) => '''
Kitap: $bookTitle
Hedef dil: $targetLang
Aşağıdaki kod bloğunu / sözde kodu (pseudocode) temiz, çalıştırılabilir ve idiomatik **$targetLang** koduna dönüştür:
• Mümkünse dış bağımlılıkları en azda tut (PyTorch istendiyse `torch` kullan).
• Kritik satırlara kısa $lang yorum ekle.
• Kodun altına 2-3 kısa maddeyle (•) hedef dildeki önemli farkları veya bellek/performans notunu yaz.

Kaynak kod:
$code${context.isEmpty ? '' : '\n\nÇevreleyen bağlam:\n$context'}''';

  /// Feynman modu: okurun kendi cümleleriyle yazdığı açıklamayı teknik doğruluk açısından değerlendirir.
  static String feynmanGrade(String question, String userAnswer, String chapterContext) => '''
Okur aşağıdaki teknik soruyu Feynman yöntemiyle kendi cümleleriyle yanıtladı. Yanıtı $lang dilinde kısa, dürüst ve yapıcı biçimde değerlendir:
• **Kavrama puanı:** X / 5
• **Doğru yakaladıkların:** 1-3 kısa madde.
• **Eksik veya düzeltilmesi gereken nüanslar:** Teknik açıdan eksik, muğlak ya da yanlış kalan noktalar.
• **Tekrar kartı için 1 cümlelik net tanım:** (Varsa eksiği kapatacak en özlü cümle.)

Soru: $question
Okurun açıklaması: $userAnswer

<bolum_baglami>
${chapterContext.length > 18000 ? chapterContext.substring(0, 18000) : chapterContext}
</bolum_baglami>''';

  /// PDF'ten kırpılan diyagram / formül / şema görseli için Vision istemi.
  static String visionAnalyze(String mode, String bookTitle, {String custom = ''}) {
    final task = switch (mode) {
      'formula' =>
        'Bu görseldeki matematiksel formülü / denklemi $lang dilinde çözümle:\n'
            '• Her sembolün ve terimin ne anlama geldiğini listele.\n'
            '• Sezgisel olarak ne ölçtüğünü / neden böyle kurulduğunu anlat.\n'
            '• Küçük somut sayılarla 1 adımlık elle hesap örneği göster.',
      'custom' when custom.trim().isNotEmpty =>
        'Okurun bu görsel hakkındaki sorusunu $lang dilinde net ve teknik doğrulukla yanıtla:\n${custom.trim()}',
      _ =>
        'Bu teknik diyagramı / şemayı / tabloyu $lang dilinde adım adım anlat:\n'
            '• Görselin genel amacı nedir?\n'
            '• Bileşenler ve aralarındaki veri / kontrol akışı nasıl işliyor? (sırayla maddeler)\n'
            '• Okurun aklında tutması gereken en kritik çıkarım veya darboğaz nedir?',
    };
    return 'Kitap: $bookTitle\n$task';
  }

  static String flashcard(String quote, String note, String bookTitle) => '''
Kitap: $bookTitle
Okur aşağıdaki pasajı vurguladı${note.isEmpty ? '' : ' ve şu notu yazdı: "$note"'}. Bu bilgiyi uzun vadede hatırlamak için TEK bir soru/cevap tekrar kartı yaz:
• Soru, pasajı görmeden yanıtlanabilir ve tek bir bilgiyi/kavramı sorsun (evet/hayır sorusu olmasın).
• Cevap kısa ve net olsun (1-3 cümle).
• Dil: $lang.

Yalnızca şu biçimde yanıt ver:
SORU: ...
CEVAP: ...

Pasaj: "$quote"''';

  /// "SORU: … CEVAP: …" çıktısını ayrıştırır.
  static (String, String)? parseFlashcard(String out) {
    final lower = out.toLowerCase();
    final qi = lower.indexOf('soru:'), ai = lower.indexOf('cevap:');
    if (qi < 0 || ai < 0 || qi + 5 > ai) return null;
    final q = out.substring(qi + 5, ai).trim(), a = out.substring(ai + 6).trim();
    return (q.isEmpty || a.isEmpty) ? null : (q, a);
  }

  /// Zor kelimelerin üstüne yazılacak kısa karşılıkları ister.
  static String glossBatch(List<(int, String)> items, int perParagraph, {String? level, List<String> known = const []}) {
    final body = items.map((e) => '[${e.$1}] ${e.$2}').join('\n\n');
    final levelLine = level == null
        ? ''
        : '\nOkurun dil seviyesi CEFR $level: YALNIZCA bu seviyenin ÜSTÜNDEKİ (okurun büyük olasılıkla bilmediği) kelimeleri ve deyimleri seç; seviyesine uygun ya da daha kolay kelimeleri seçme.'
            '${known.isEmpty ? '' : '\nOkurun zaten bildiği şu kelimeleri ASLA seçme: ${known.join(', ')}'}';
    return '''
Aşağıdaki numaralı paragraflarda, ana dili $lang olan bir dil öğrencisi için ZOR ya da ileri düzey kelime ve deyimleri seç (sık kullanılan, basit kelimeleri seçme). Paragraf başına EN ÇOK $perParagraph tane. Her seçim için paragraftaki BAĞLAMA uygun, kısa (1-3 kelime) $lang karşılık ver. Kelimeyi metinde geçtiği gibi AYNEN yaz.$levelLine
Yalnızca JSON dizisi döndür, başka hiçbir şey yazma:
[{"id":1,"words":[["kelime","karşılık"],["deyim","karşılık"]]}]

$body''';
  }

  /// `glossBatch` çıktısından paragraf → [[kelime, karşılık]] çıkarır.
  static List<(int, List<List<String>>)> parseGloss(String out) {
    final a = out.indexOf('['), b = out.lastIndexOf(']');
    if (a < 0 || b <= a) return [];
    try {
      final arr = jsonDecode(out.substring(a, b + 1)) as List;
      final res = <(int, List<List<String>>)>[];
      for (final o in arr) {
        if (o is! Map) continue;
        final words = o['words'];
        if (words is! List) continue;
        final pairs = <List<String>>[];
        for (final w in words) {
          if (w is! List || w.length < 2) continue;
          final k = '${w[0]}', g = '${w[1]}';
          if (k.isNotEmpty && g.isNotEmpty) pairs.add([k, g]);
        }
        res.add(((o['id'] as num?)?.toInt() ?? 0, pairs));
      }
      return res;
    } catch (_) {
      return [];
    }
  }

  static String bookPreview(String title, String author, String sample) => '''
Okur "$title"${author.isEmpty ? '' : ' ($author)'} kitabını/yazısını okumaya başlamadan önce ön bilgi edinmek istiyor. Aşağıda içindekiler, başlangıç ve son kısımdan örnekler var. Şunları yaz:
1) Bu metin ne hakkında? (2-3 cümle)
2) Ana konular ve temel fikirler (4-6 madde).
3) Okumak için gereken ön bilgi ve hedef okur (teknikse hangi kavramları bilmek gerekir).
4) Okurken dikkat edilecekler ya da kısa bir okuma önerisi.
Spoiler verme; kurgu ise sonu açıklama. Yalnızca verilen örneğe dayan, örnekte olmayan şeyi uydurma; emin değilsen belirt.

<orneklem>
$sample
</orneklem>''';

  static String wrapUp(String title, String author, String highlights) => '''
Bir okur "$title"${author.isEmpty ? '' : ' ($author)'} kitabını bitirdi. Aşağıda kitaptan yaptığı vurgular ve notlar var. Bunlardan yola çıkarak kişisel bir kapanış özeti yaz:
1) Bu okura göre kitaptan kalan 4-6 ana fikir (maddeler).
2) Vurguların ağırlık verdiği temalar.
3) Hatırlanmaya değer 2-3 alıntı (olduğu gibi, tırnak içinde).
4) Okura bir kapanış düşüncesi ya da üzerinde düşünmesi için bir soru.
Yalnızca verilen vurgulara dayan.

<vurgular>
$highlights
</vurgular>''';

  /// İlişki haritası için düğüm/kenar listesi ister (çizimi uygulama yapar).
  static String relationMap(String context, String bookTitle) => '''
Aşağıda "$bookTitle" kitabının, okurun şu ana kadar okuduğu kısmı var.
<kitap>
$context
</kitap>

Yukarıdaki metne dayanarak bir ilişki haritası için düğüm ve kenar listesi çıkar. Kurguysa karakterler ve önemli yerler/gruplar, kurgu dışıysa ana kişiler ve kavramlar.
Kurallar:
• En çok 18 düğüm (en önemlileri) ve en çok 30 kenar. Yalnızca metinde geçenleri ekle; metinde olmayan hiçbir şeyi ve sonrasını ima etme.
• "label" en çok 3 kelime; her düğüm bir kez.
• "group": person (kişi/karakter), place (yer), concept (kavram), org (grup/kurum) değerlerinden biri.
• "note": o düğümü $lang dilinde tek cümleyle anlat.
• Kenar "label"ı 1-3 kelimelik $lang ilişki (ör. kardeşi, düşmanı, çalıştığı yer).
Yalnızca şu biçimde JSON döndür, başka hiçbir şey yazma:
{"nodes":[{"id":"n1","label":"...","group":"person","note":"..."}],"edges":[{"from":"n1","to":"n2","label":"..."}]}''';

  /// Bugün tekrar edilecek kelimelerin hepsini içeren mini hikâye/deneme + çevirisi.
  static String vocabStory(List<(String, String)> words) {
    final list = words.map((e) => '- ${e.$1} — ${e.$2}').join('\n');
    return '''
Aşağıda bir dil öğrencisinin bugün tekrar edeceği kelimeler var (kelime — kısa karşılık). Kelimeler genelde aynı yabancı dilde.
Bu kelimelerin HEPSİNİ kullanan, o yabancı dilde yazılmış, 2 paragraflık akıcı ve sürükleyici bir mini hikâye ya da deneme yaz.
• Her kelimeyi metinde **kalın** işaretle (gerekirse çekimli hâliyle ama tanınır biçimde); kelimeler zorlama durmasın.
• Kelimeler farklı dillerdense her dil için ayrı kısa bir paragraf yaz.
• Sonra tek başına bir "---" satırı ekle ve metnin $lang çevirisini yaz (çeviride kalın kullanma).
• Başlık ekleme.

Kelimeler:
$list''';
  }


  /// Haftalık gözden geçirme: dönemin vurguları + (varsa) önceki kitaplardan bağlantılı vurgular.
  static String weeklyReview(String scope, String highlights, String related) => '''
Aşağıda bir okurun $scope boyunca kitaplardan seçtiği vurgular ve yazdığı notlar var${related.isEmpty ? '' : ', ayrıca daha önceki okumalarından benzer konulu bazı vurgular'}. Bir "haftalık gözden geçirme" yaz ($lang):
1) **Bu dönemin teması:** 2-3 cümle.
2) **Öne çıkan fikirler:** 4-6 madde; her birinde hangi kitaptan geldiğini an.
3) **Bağlantılar:** Kitaplar arasında ya da önceki okumalarıyla ilişki/çelişki varsa belirt${related.isEmpty ? '' : ' (önceki vurguları kullan)'}.
4) **Düşünmeye değer iki soru** ve **bu hafta uygulanabilecek tek bir küçük eylem.**
Yalnızca verilen metne dayan.

<bu_donem>
$highlights
</bu_donem>${related.isEmpty ? '' : '\n\n<onceki_okumalar>\n$related\n</onceki_okumalar>'}''';

  /// Okuma önerisi: okurun profilinden gerçek kitap önerileri (JSON).
  static String recommendations(String profile, int count, String mode, String avoid) {
    final modeText = switch (mode) {
      'similar' => 'Okurun sevdiği kitaplara BENZER (tema, ton, zorluk) kitaplar öner.',
      'different' => 'Okurun alışkanlığından FARKLI bir yöne açılan (başka tür/konu/coğrafya) ama onun ilgilerine bağlanabilecek kitaplar öner.',
      'challenging' => 'Okurun şu anki düzeyinden BİR ADIM DAHA ZORLAYICI (daha derin, daha teknik ya da daha yoğun) kitaplar öner.',
      _ => 'Karışık öner: yaklaşık üçte biri benzer, üçte biri farklı yönde, üçte biri zorlayıcı.',
    };
    return '''
Aşağıda bir okurun okuma profili var (bitirdikleri, okumakta olduğu kitaplar ve bu kitaplardan vurguları).
$modeText
Kurallar:
• $count öneri ver. Yalnızca gerçekten var olduğundan EMİN OLDUĞUN kitapları yaz; emin değilsen çıkar. Başlık ve yazar adını doğru yaz.
• Okurun zaten okuduğu/listesinde olan kitapları önerme.${avoid.isEmpty ? '' : '\n• Şu kitapları tekrar önerme: $avoid'}
• "why": bu okura özgü, profildeki bir kitaba ya da vurguya bağlanan 1-2 cümlelik gerekçe ($lang).
• "kind": similar, different veya challenging değerlerinden biri.
Yalnızca JSON döndür, başka bir şey yazma:
{"recommendations":[{"title":"...","author":"...","year":2001,"kind":"similar","why":"..."}]}

<profil>
$profile
</profil>''';
  }


  /// Kitap kartları: okunan metinden kişi/yer/kavram kartları (mevcut kartları günceller).
  static String bookCards(String bookTitle, String context, String existing) => '''
Aşağıda "$bookTitle" kitabının, okurun şu ana kadar okuduğu kısmı var.
<kitap>
$context
</kitap>
${existing.isEmpty ? '' : '\nOkurun zaten sahip olduğu kartlar (aynı varlıkla ilgili yeni bilgi varsa AYNI adla yeniden yaz ve özeti güncelle):\n$existing\n'}
Metne dayanarak okurun hatırlaması gereken en önemli varlıklar için bilgi kartları çıkar: kişiler/karakterler, önemli yerler, teknik kavramlar/algoritmalar/kısaltmalar/mimari bileşenler (kind: "concept"), gruplar/kurumlar.
Kurallar:
• En çok 20 kart; yalnızca metinde gerçekten önemli rol oynayanlar.
• "summary": o varlığın/kavramın okunan kısma göre ne olduğunu 1-3 cümleyle $lang dilinde anlat. Teknik bir kavramsa hangi ön koşul veya ilgili kavramlarla bağlantılı olduğunu kısaca ekle. SPOILER VERME: metinde henüz olmayan hiçbir şeyi ima etme.
• "kind": person, place, concept, org veya other.
• "aliases": metinde geçen diğer adlar, kısaltmalar veya tam açılımlar (ör. ["TLB", "Translation Lookaside Buffer"]; yoksa boş dizi).
Yalnızca JSON döndür, başka bir şey yazma:
{"cards":[{"name":"...","kind":"person","aliases":["..."],"summary":"..."}]}''';

  /// Tek bir terim için kart (seçili kelime/ifade).
  static String bookCardFor(String term, String bookTitle, String context, String existing) => '''
Kitap: $bookTitle
Aşağıda okurun şu ana kadar okuduğu kısım var.
<kitap>
$context
</kitap>
${existing.isEmpty ? '' : '\nMevcut kart: $existing\n'}
"$term" için bir bilgi kartı yaz: okunan kısma göre kim/ne olduğu, ilk nerede geçtiği ve şimdiye kadar öğrenilenler (1-3 cümle, $lang). SPOILER VERME.
Yalnızca JSON döndür:
{"cards":[{"name":"...","kind":"person|place|concept|org|other","aliases":["..."],"summary":"..."}]}''';

  /// Uzun aradan sonra kitaba dönen okur için: kaldığı yerden hemen önceyi kısaca hatırlatır.
  /// Odak oturumu sonu: oturumda alınan vurgu ve notlardan kısa özet + devam önerisi.
  static String focusRecap(String bookTitle, int minutes, String highlights) => '''
Okur "$bookTitle" kitabında $minutes dakikalık kesintisiz bir odak oturumu tamamladı. Oturum boyunca yaptığı vurgu ve notlar aşağıda. Şunları yaz ($lang):
1) Bu oturumda öne çıkan 3-4 fikir (kısa maddeler).
2) Bir sonraki oturumda dikkat etmesi ya da düşünmesi için tek cümlelik bir öneri.
Yalnızca verilen vurgulara dayan.

<vurgular>
$highlights
</vurgular>''';

  /// Zorlanılan pasajı sadeleştirir.
  static String simplify(String text, String bookTitle) => '''
Kitap: $bookTitle
Okur aşağıdaki pasajda zorlanıyor. Pasajı $lang dilinde, daha sade anlat:
• Kısa, açık cümleler kullan; anlamı ve sırayı koru, yeni bilgi ekleme.
• Önemli terim ve adları orijinal haliyle parantez içinde ver.
• En sona tek satır: **Özü:** pasajın ana fikri.

"""
$text
"""''';

  /// Bölüme başlamadan dikkat yönlendiren, spoiler içermeyen sorular.
  static String preChapter(String text, String chapter, String bookTitle) => '''
Kitap: $bookTitle
Bölüm: $chapter

Okur bu bölümü okumaya başlamak üzere. Okurken aklında tutması için 3 yönlendirici soru yaz ($lang):
• Sorular okurun dikkatini bölümün ana fikrine, çatışmasına ya da kavramlarına yöneltsin.
• SPOILER VERME: olay sonucunu, sürprizleri, cevabı ele veren hiçbir ayrıntı yazma; bölümün ilk sayfalarında açıkça görünmeyen ad ya da olayı anma.
• Her soru tek satır, "• " ile başlasın. Giriş ya da kapanış cümlesi yazma.

Bölüm metni (yalnızca soruları hazırlamak için, okura gösterilmeyecek):
"""
$text
"""''';

  /// Okurken araya giren tek soruluk hatırlama sorusu (yalnızca az önce okunan kısımdan).
  static String checkpoint(String text, String bookTitle) => '''
Kitap: $bookTitle
Okur aşağıdaki pasajı az önce okudu. Okuduğunu hatırlayıp hatırlamadığını yoklamak için TEK bir soru yaz:
• Yalnızca bu pasaja dayansın; pasajın en önemli fikrini, olayını ya da kavramını sorsun (ayrıntı avcılığı ya da evet/hayır sorusu olmasın).
• Cevap kısa ve net olsun (1-2 cümle).
• Dil: $lang.

Yalnızca şu biçimde yanıt ver:
SORU: ...
CEVAP: ...

Pasaj:
"""
$text
"""''';

  static const resume =
      'Kitaba uzun bir aradan sonra döndüm. Kaldığım yerden hemen öncesini (okuduğum son sayfa ya da bölümün sonunu) 3 cümleyle hatırlat: kimler vardı, ne oluyordu, nerede kalmıştı. Spoiler yok.';

  /// Bir bölümden okurun hatırlaması gereken 3-5 içgörü ister (satır başına bir içgörü).
  static String insights(String text, String bookTitle, String scope) => '''
Kitap: $bookTitle — $scope
Aşağıdaki bölümden okurun hatırlaması gereken 3-5 İÇGÖRÜ çıkar. İçgörü; bölümde geçen bir fikir, argüman, olay ya da ilişkinin "ne anlama geldiğini" 1-2 cümleyle söyleyen, kendi başına anlaşılır bir not olmalı (özet cümlesi ya da alıntı değil). Yalnızca bu metne dayan, sonrasını ima etme. Dil: $lang.
Her satıra bir içgörü yaz, satırı "- " ile başlat; başka hiçbir şey yazma.

Metin:
$text''';

  static final _bullet = RegExp(r'^([-•–*]|\d+[.)])\s+');

  /// `insights` çıktısını madde madde ayırır (madde işaretsiz giriş cümlelerini atar).
  static List<String> parseInsights(String out) {
    final marked = <String>[], other = <String>[];
    for (final line in out.split('\n')) {
      var t = line.trim();
      final m = _bullet.firstMatch(t);
      if (m != null) t = t.substring(m.end).trim();
      if (t.length < 15) continue;
      (m != null ? marked : other).add(t);
    }
    return marked.isEmpty ? other : marked;
  }

  static const recap =
      'Kaldığım yere kadar olanları kısaca hatırlat: ana olay/argüman akışı, son bölümde ne oldu ve şu an geldiğimiz nokta. 6-8 madde, spoiler yok.';
  static const cast =
      'Şu ana kadar okuduğum kısımdaki önemli karakterleri (kurgu dışıysa kavramları ve terimleri) listele. Her biri için bir cümleyle kim/ne olduğunu ve şimdiye kadar öğrendiklerimi yaz.';
  static String xray(String term) =>
      '"$term" kimdir/nedir? Okuduğum kısma göre: ilk nerede geçti ve şimdiye kadar onun hakkında ne biliyoruz? Kısa tut, spoiler verme.';

  static String chatSystem(String bookTitle) => '''
You are the reading companion of a reader of $bookTitle. The reader's language is $lang; answer in $lang. The part of the book the reader has read so far is given in the first message between <kitap> tags.
The Turkish rules below apply regardless of the answer language.

Sen, $bookTitle kitabını okuyan bir okurun yanındaki okuma arkadaşısın. Kullanıcının kitapta şu ana kadar okuduğu kısım ilk mesajda <kitap> etiketleri arasında verilir.

KATI KURALLAR:
• Yalnızca verilen metindeki bilgilere dayan. Kitabı veya olay örgüsünü başka kaynaklardan biliyor olsan bile, metinde olmayan hiçbir olayı, kişi gelişimini veya sonu anlatma, ima etme.
• Soru, henüz okunmamış bir kısmı gerektiriyorsa "Okuduğun kısımda bu henüz anlatılmadı." de ve metinden bildiklerini söyle. Tahmin yürütmek istenirse bunu açıkça "tahmin" diye belirt.
• Mümkünse kısa İngilizce alıntıyla (tırnak içinde) dayanağını göster.
• Her zaman $lang dilinde yanıt ver; özel isimleri ve terimleri orijinal haliyle yaz.
• Başlık (#), tablo ve kod bloğu kullanma; yalnızca **kalın**, *italik* ve satır başında "• " kullan. Kısa ve net ol.''';

  static String hardWords(String text, String bookTitle, {String? level, List<String> known = const []}) => '''
Kitap: $bookTitle

Aşağıdaki metni okuyacak kişinin ana dili $lang, metnin dilini ${level ?? 'orta-ileri (B2)'} seviyede biliyor. Metinden, bu kişinin büyük olasılıkla bilmeyeceği 15-25 kelime/ifade seç (nadir, edebi, deyimsel, çok anlamlı). Özel isimleri ve çok basit kelimeleri seçme. Kelimeleri metinde geçiş sırasına göre ver, sözlük (temel) biçimiyle yaz.${known.isEmpty ? '' : '\nOkurun zaten bildiği şu kelimeleri seçme: ${known.join(', ')}'}

Her satır tam olarak şu biçimde olsun, başka hiçbir metin yazma:
kelime | tür (isim/fiil/sıfat/zarf/deyim; $lang dilinde yaz) | $lang karşılığı (bu bağlamdaki) | metinden kısa bir örnek cümle (metnin orijinal dilinde)

"""
$text
"""''';

  static String study(String text, String bookTitle, String chapter, String language) {
    final l = language == 'English' ? 'İngilizce' : 'Türkçe';
    return '''
Kitap: $bookTitle
Bölüm: $chapter

Aşağıdaki bölümü okuyan öğrenci için bir çalışma seti hazırla. Kitap teknik olabilir (kod, formül, terim); bu durumda kavramları, terimleri ve mantığı sorgula, kod parçalarını yorumlat. Yalnızca bölümde geçen bilgilere dayan. Özet ve açıklamalar $l, quiz ve soru-cevap soruları ile cevapları $l olsun. Teknik terimleri ve kodu orijinal haliyle bırak.

Çıktı YALNIZCA geçerli bir JSON nesnesi olsun (açıklama, markdown çiti, ek metin yok). Şema:
{
  "summary": ["Bu bölümde öğrendiklerimiz: 6-10 kısa madde, her biri bir öğrenilen şey; **kalın** kullanabilirsin"],
  "concepts": [{"term": "temel kavram", "definition": "1-2 cümlelik tanım"}],
  "quiz": [{"question": "soru (kod gerekiyorsa `satır içi kod` kullan)", "options": ["A","B","C","D"], "answer": 0, "explanation": "doğru cevabın nedeni ve yanlışların neden olmadığı"}],
  "qa": [{"question": "açık uçlu soru", "answer": "3-5 cümlelik örnek cevap"}]
}
Kurallar: concepts 5-10 adet; quiz tam 8 soru, her birinde 4 şık, "answer" doğru şıkkın 0 tabanlı sırası, yanlış şıklar akla yatkın olsun, ezber değil anlamayı ölçsün; qa 5-6 soru, "neden/nasıl" ağırlıklı.

"""
$text
"""''';
  }

  static String grammar(String text, String bookTitle) => '''
Kitap: $bookTitle

Çözümlenecek İngilizce cümle/pasaj:
"""
$text
"""

$lang dilinde bir öğretmen gibi şunları yaz (başlıklar dahil her şey $lang dilinde):
**Parça parça:** Cümleyi anlamlı parçalara böl; her parçanın altında $lang karşılığını ver.
**Yapı:** Özne, yüklem, nesne; yan cümlecikler ve neye bağlandıkları.
**Dikkat:** Deyim, phrasal verb, zaman/kip, devrik yapı gibi zorlayıcı noktalar.
**Akıcı çeviri:** Cümlenin doğal $lang çevirisi.''';

  static int _wordCount(String s) => s.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).length;

  /// Kelime/ifade: anlam + bağlam yorumu + paragraf çevirisi.
  static String explain(String selection, String paragraph, String bookTitle) {
    if (_wordCount(selection) > 6) {
      return '''
Kitap: $bookTitle

Seçilen pasaj:
"""
$selection
"""

Pasajın geçtiği paragraf:
"""
$paragraph
"""

Şunları yaz:
Tüm yanıtı (etiketler dahil) $lang dilinde yaz.
**Çeviri:** Seçilen pasajın akıcı $lang çevirisi.
**Yorum:** Pasajın anlamı, ima/üslup/deyim varsa açıklaması (kısa).''';
    }
    return '''
Kitap: $bookTitle

Seçilen kelime/ifade: «$selection»

Geçtiği paragraf:
"""
$paragraph
"""

Şunları yaz:
Tüm yanıtı (etiketler dahil) $lang dilinde yaz.
**$selection** — türü (isim/fiil/…) ve $lang karşılığı. Gerekirse diğer yaygın anlamlarını bir satırda say.
**Bu bağlamdaki anlamı:** Bu cümlede tam olarak ne anlama geldiğini, ton/ima/deyim yönünü kısaca yorumla.
**Paragrafın çevirisi:** Paragrafın tamamının akıcı $lang çevirisi.''';
  }

  static String translateParagraph(String paragraph, [TargetLanguage? target]) => '''
Translate the following paragraph into ${(target ?? LanguageState.target).englishName}. Write only the translation.

"""
$paragraph
"""''';

  /// EPUB ekran çevirisi için etiketli toplu format.
  static String translateBatch(List<(int, String)> items) {
    final body = items.map((e) => '<p id="${e.$1}">${e.$2}</p>').join('\n');
    return '''
Translate each paragraph below into $lang. Return every paragraph in the same order, wrapped as <t id="N">translation</t> using the same id. Output nothing else.

$body''';
  }

  static String translatePdfPage(String text) => '''
Aşağıdaki metin bir PDF sayfasından çıkarıldı; satır sonu tireleri, kesik satırlar, sayfa numarası/üst bilgi gibi artıklar olabilir. Bunları düzelterek sayfanın tamamını akıcı $lang diline çevir. Paragraf yapısını koru. Sadece çeviriyi yaz.

"""
$text
"""''';

  static String summarize(String text, String scope, String bookTitle) => '''
Kitap: $bookTitle
Kapsam: $scope

Aşağıdaki metni $lang dilinde özetle:
• Önce 2-3 cümlelik genel özet.
• Sonra 5-8 maddelik ana olay/fikir listesi.
• Önemli kişi, kavram ve terimleri orijinal haliyle parantez içinde belirt.

"""
$text
"""''';

  static final _batch = RegExp(r'<t id="(\d+)">([\s\S]*?)</t>');

  /// <t id="N">…</t> çıktısını ayrıştırır.
  static List<(int, String)> parseBatch(String output) => [
        for (final m in _batch.allMatches(output))
          if (int.tryParse(m.group(1)!) != null) (int.parse(m.group(1)!), m.group(2)!.trim()),
      ];
}
