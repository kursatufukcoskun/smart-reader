import Foundation

enum Prompts {
    /// Yanıtların/çevirilerin dili (ayarlardaki hedef dil).
    static var lang: String { TargetLanguage.current.englishName }

    static var assistantSystem: String {
        """
        You are a language assistant sitting next to a reader of foreign-language books. The reader's language is \(lang). \
        ALWAYS answer in \(lang) (including any section labels); keep source-language terms in their original form. \
        Do not use headings (#), tables or code blocks; only **bold**, *italic* and "• " bullets at the line start. \
        If you write math formulas, wrap them in $...$ (inline) or $$...$$ (display block); never output bare LaTeX commands outside $. \
        No filler introduction or closing sentence; go straight to the content.
        """
    }

    static var technicalSystem: String {
        """
        You are a senior AI, operating systems, and computer architecture tutor helping a technical reader. \
        ALWAYS answer in \(lang) (including section headings); keep technical terms in their original form. \
        Format answers cleanly in Markdown: use ### headings, **bold**, "• " bullets, compact Markdown tables for step-by-step trace tables, fenced code blocks when helpful, and clean LaTeX math wrapped in $...$ (inline) or $$...$$ on its own lines (display block). Never emit bare LaTeX commands outside $ delimiters. \
        No filler introduction or closing sentence; go straight to the content.
        """
    }

    static var translatorSystem: String { translatorSystem(to: TargetLanguage.current) }

    static func translatorSystem(to target: TargetLanguage) -> String {
        """
        You are an expert literary translator. Translate the given text into \(target.englishName), faithfully but naturally, as a skilled native editor would: \
        keep the author's tone and register, render idioms by meaning, and never summarize or omit anything. Output only the requested format.
        """
    }

    static var summarySystem: String {
        """
        You are a meticulous reading assistant. Summarize the given text in \(lang). Do not use headings (#) or tables; use **bold** and "• " bullets at the line start.
        """
    }

    static func highlightSynthesis(text: String, scope: String) -> String {
        """
        Aşağıda bir okurun kitaplardan seçtiği vurgular ve yazdığı notlar var (kapsam: \(scope)). Şunları yap:
        1) Ortak temaları ve sık geçen fikirleri çıkar.
        2) Kitaplar arasında ilginç bağlantılar ya da çelişkiler varsa belirt.
        3) Notlarımdan yola çıkarak 3-5 maddelik bir sentez ve düşünmeye değer iki soru yaz.
        Yalnızca verilen metne dayan; kitap adlarını anarak hangi fikrin nereden geldiğini göster.

        <vurgular>
        \(text)
        </vurgular>
        """
    }

    static func critique(passage: String, paragraph: String, bookTitle: String) -> String {
        """
        Kitap: \(bookTitle)
        Aşağıdaki pasajı eleştirel okumak istiyorum. Kısa ve net yaz:
        • Yazarın burada ileri sürdüğü ana iddia/argüman nedir?
        • Dayandığı örtük varsayımlar neler?
        • Olası zayıf noktalar, eksikler ya da karşı argümanlar neler? (bilinen karşıt görüşleri/literatürü anabilirsin, ama bunun kitaptan değil genel bilgiden geldiğini belirt)
        • Bu argümanı sınamak için hangi soruyu sormalıyım?

        Pasaj: "\(passage)"
        Bağlam paragrafı: \(paragraph)
        """
    }

    static func trace(passage: String, paragraph: String, bookTitle: String) -> String {
        """
        Kitap: \(bookTitle)
        Aşağıdaki teknik kavramı, algoritmayı veya mekanizmayı **küçük somut bir örnekle adım adım izle (trace)** (\(lang) dilinde):
        • **Özet:** Ne yaptığını 1-2 cümlede net özetle.
        • **Somut örnek & adım adım izleme:** Çok küçük ve somut bir veriyle (ör. 4 elemanlı dizi, 2x2 matris, 8/32-bit adres, 3-4 adımlık durum geçişi) her adımı tek tek göster.
        • **Maliyet & donanım/sistem etkisi:** Zaman/bellek karmaşıklığı veya donanım etkisi (önbellek, bellek erişimi, paralellik, gecikme — uygunsa).
        • **Kritik uç durum / tuzak:** Gözden kaçan en önemli detay.

        Seçim: "\(passage)"
        Bağlam: \(paragraph)
        """
    }

    static func codeAnalyze(code: String, context: String, bookTitle: String) -> String {
        """
        Kitap: \(bookTitle)
        Aşağıdaki kod bloğunu teknik okur için \(lang) dilinde çözümle:
        • **Ne yapar:** Tek cümlede temel amaç.
        • **Adım adım yürütme (trace):** Küçük bir girdiyle satır/aşama bazında akışı göster.
        • **Karmaşıklık ve donanım maliyeti:** Zaman/bellek (Big-O) ve varsa bellek yerleşimi / paralellik / sistem etkisi.
        • **Dikkat edilecek ince nokta:** Olası sınır durumu, eşzamanlılık veya performans tuzağı.

        Kod:
        \(code)\(context.isEmpty ? "" : "\n\nÇevreleyen bağlam:\n\(context)")
        """
    }

    static var codeConvertSystem: String {
        """
        You are a senior systems and ML engineer assisting a technical reader. Answer in \(lang). \
        Produce clean, idiomatic, runnable code with concise inline comments in \(lang), followed by 2-3 short "• " bullets on key idioms, edge cases, or performance trade-offs. \
        No filler intro or outro.
        """
    }

    static func codeConvert(code: String, targetLang: String, context: String, bookTitle: String) -> String {
        """
        Kitap: \(bookTitle)
        Hedef dil: \(targetLang)
        Aşağıdaki kod bloğunu / sözde kodu (pseudocode) temiz, çalıştırılabilir ve idiomatik **\(targetLang)** koduna dönüştür:
        • Mümkünse dış bağımlılıkları en azda tut (PyTorch istendiyse `torch` kullan).
        • Kritik satırlara kısa \(lang) yorum ekle.
        • Kodun altına 2-3 kısa maddeyle (•) hedef dildeki önemli farkları veya bellek/performans notunu yaz.

        Kaynak kod:
        \(code)\(context.isEmpty ? "" : "\n\nÇevreleyen bağlam:\n\(context)")
        """
    }

    static func feynmanGrade(question: String, userAnswer: String, chapterContext: String) -> String {
        """
        Okur aşağıdaki teknik soruyu Feynman yöntemiyle kendi cümleleriyle yanıtladı. Yanıtı \(lang) dilinde kısa, dürüst ve yapıcı biçimde değerlendir:
        • **Kavrama puanı:** X / 5
        • **Doğru yakaladıkların:** 1-3 kısa madde.
        • **Eksik veya düzeltilmesi gereken nüanslar:** Teknik açıdan eksik, muğlak ya da yanlış kalan noktalar.
        • **Tekrar kartı için 1 cümlelik net tanım:** (Varsa eksiği kapatacak en özlü cümle.)

        Soru: \(question)
        Okurun açıklaması: \(userAnswer)

        <bolum_baglami>
        \(String(chapterContext.prefix(18_000)))
        </bolum_baglami>
        """
    }

    static func visionAnalyze(mode: String, bookTitle: String, custom: String = "") -> String {
        let task: String
        if mode == "formula" {
            task = """
            Bu görseldeki matematiksel formülü / denklemi \(lang) dilinde çözümle:
            • Her sembolün ve terimin ne anlama geldiğini listele.
            • Sezgisel olarak ne ölçtüğünü / neden böyle kurulduğunu anlat.
            • Küçük somut sayılarla 1 adımlık elle hesap örneği göster.
            """
        } else if mode == "custom" && !custom.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            task = "Okurun bu görsel hakkındaki sorusunu \(lang) dilinde net ve teknik doğrulukla yanıtla:\n\(custom.trimmingCharacters(in: .whitespacesAndNewlines))"
        } else {
            task = """
            Bu teknik diyagramı / şemayı / tabloyu \(lang) dilinde adım adım anlat:
            • Görselin genel amacı nedir?
            • Bileşenler ve aralarındaki veri / kontrol akışı nasıl işliyor? (sırayla maddeler)
            • Okurun aklında tutması gereken en kritik çıkarım veya darboğaz nedir?
            """
        }
        return "Kitap: \(bookTitle)\n\(task)"
    }

    static func flashcard(quote: String, note: String, bookTitle: String) -> String {
        """
        Kitap: \(bookTitle)
        Okur aşağıdaki pasajı vurguladı\(note.isEmpty ? "" : " ve şu notu yazdı: \"\(note)\""). Bu bilgiyi uzun vadede hatırlamak için TEK bir soru/cevap tekrar kartı yaz:
        • Soru, pasajı görmeden yanıtlanabilir ve tek bir bilgiyi/kavramı sorsun (evet/hayır sorusu olmasın).
        • Cevap kısa ve net olsun (1-3 cümle).
        • Dil: \(lang).

        Yalnızca şu biçimde yanıt ver:
        SORU: ...
        CEVAP: ...

        Pasaj: "\(quote)"
        """
    }

    /// "SORU: … CEVAP: …" çıktısını ayrıştırır.
    static func parseFlashcard(_ out: String) -> (question: String, answer: String)? {
        guard let q = out.range(of: "SORU:", options: .caseInsensitive),
              let a = out.range(of: "CEVAP:", options: .caseInsensitive), q.upperBound <= a.lowerBound else { return nil }
        let question = out[q.upperBound..<a.lowerBound].trimmingCharacters(in: .whitespacesAndNewlines)
        let answer = out[a.upperBound...].trimmingCharacters(in: .whitespacesAndNewlines)
        return question.isEmpty || answer.isEmpty ? nil : (question, answer)
    }

    /// Zor kelimelerin üstüne yazılacak kısa karşılıkları ister (paragraf başına en çok `perParagraph`).
    static func glossBatch(_ items: [(id: Int, text: String)], perParagraph: Int, level: String? = nil, known: [String] = []) -> String {
        let body = items.map { "[\($0.id)] \($0.text)" }.joined(separator: "\n\n")
        var levelLine = ""
        if let level {
            levelLine = "\nOkurun dil seviyesi CEFR \(level): YALNIZCA bu seviyenin ÜSTÜNDEKİ (okurun büyük olasılıkla bilmediği) kelimeleri ve deyimleri seç; seviyesine uygun ya da daha kolay kelimeleri seçme."
            if !known.isEmpty { levelLine += "\nOkurun zaten bildiği şu kelimeleri ASLA seçme: \(known.joined(separator: ", "))" }
        }
        return """
        Aşağıdaki numaralı paragraflarda, ana dili \(lang) olan bir dil öğrencisi için ZOR ya da ileri düzey kelime ve deyimleri seç (sık kullanılan, basit kelimeleri seçme). Paragraf başına EN ÇOK \(perParagraph) tane. Her seçim için paragraftaki BAĞLAMA uygun, kısa (1-3 kelime) \(lang) karşılık ver. Kelimeyi metinde geçtiği gibi AYNEN yaz.\(levelLine)
        Yalnızca JSON dizisi döndür, başka hiçbir şey yazma:
        [{"id":1,"words":[["kelime","karşılık"],["deyim","karşılık"]]}]

        \(body)
        """
    }

    /// `glossBatch` çıktısından [(paragraf, [[kelime, karşılık]])] çıkarır.
    static func parseGloss(_ out: String) -> [(id: Int, pairs: [[String]])] {
        guard let a = out.firstIndex(of: "["), let b = out.lastIndex(of: "]"), a < b,
              let data = String(out[a...b]).data(using: .utf8),
              let arr = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else { return [] }
        return arr.compactMap { o in
            guard let id = (o["id"] as? Int) ?? Int("\(o["id"] ?? "")"), let words = o["words"] as? [[Any]] else { return nil }
            let pairs = words.compactMap { w -> [String]? in
                guard w.count >= 2, let k = w[0] as? String, let g = w[1] as? String, !k.isEmpty, !g.isEmpty else { return nil }
                return [k, g]
            }
            return (id, pairs)
        }
    }

    static func wrapUp(title: String, author: String, highlights: String) -> String {
        """
        Bir okur "\(title)"\(author.isEmpty ? "" : " (\(author))") kitabını bitirdi. Aşağıda kitaptan yaptığı vurgular ve notlar var. Bunlardan yola çıkarak kişisel bir kapanış özeti yaz:
        1) Bu okura göre kitaptan kalan 4-6 ana fikir (maddeler).
        2) Vurguların ağırlık verdiği temalar.
        3) Hatırlanmaya değer 2-3 alıntı (olduğu gibi, tırnak içinde).
        4) Okura bir kapanış düşüncesi ya da üzerinde düşünmesi için bir soru.
        Yalnızca verilen vurgulara dayan.

        <vurgular>
        \(highlights)
        </vurgular>
        """
    }

    /// İlişki haritası için düğüm/kenar listesi ister (çizimi uygulama yapar).
    static func relationMap(context: String, bookTitle: String) -> String {
        """
        Aşağıda "\(bookTitle)" kitabının, okurun şu ana kadar okuduğu kısmı var.
        <kitap>
        \(context)
        </kitap>

        Yukarıdaki metne dayanarak bir ilişki haritası için düğüm ve kenar listesi çıkar. Kurguysa karakterler ve önemli yerler/gruplar, kurgu dışıysa ana kişiler ve kavramlar.
        Kurallar:
        • En çok 18 düğüm (en önemlileri) ve en çok 30 kenar. Yalnızca metinde geçenleri ekle; metinde olmayan hiçbir şeyi ve sonrasını ima etme.
        • "label" en çok 3 kelime; her düğüm bir kez.
        • "group": person (kişi/karakter), place (yer), concept (kavram), org (grup/kurum) değerlerinden biri.
        • "note": o düğümü \(lang) dilinde tek cümleyle anlat.
        • Kenar "label"ı 1-3 kelimelik \(lang) ilişki (ör. kardeşi, düşmanı, çalıştığı yer).
        Yalnızca şu biçimde JSON döndür, başka hiçbir şey yazma:
        {"nodes":[{"id":"n1","label":"...","group":"person","note":"..."}],"edges":[{"from":"n1","to":"n2","label":"..."}]}
        """
    }

    /// Bugün tekrar edilecek kelimelerin hepsini içeren mini hikâye/deneme + çevirisi.
    static func vocabStory(_ words: [(word: String, gloss: String)]) -> String {
        let list = words.map { "- \($0.word) — \($0.gloss)" }.joined(separator: "\n")
        return """
        Aşağıda bir dil öğrencisinin bugün tekrar edeceği kelimeler var (kelime — kısa karşılık). Kelimeler genelde aynı yabancı dilde.
        Bu kelimelerin HEPSİNİ kullanan, o yabancı dilde yazılmış, 2 paragraflık akıcı ve sürükleyici bir mini hikâye ya da deneme yaz.
        • Her kelimeyi metinde **kalın** işaretle (gerekirse çekimli hâliyle ama tanınır biçimde); kelimeler zorlama durmasın.
        • Kelimeler farklı dillerdense her dil için ayrı kısa bir paragraf yaz.
        • Sonra tek başına bir "---" satırı ekle ve metnin \(lang) çevirisini yaz (çeviride kalın kullanma).
        • Başlık ekleme.

        Kelimeler:
        \(list)
        """
    }

    /// Uzun aradan sonra kitaba dönen okur için: kaldığı yerden hemen önceyi kısaca hatırlatır.
    /// Zorlanılan pasajı sadeleştirir.
    static func simplify(text: String, bookTitle: String) -> String {
        """
        Kitap: \(bookTitle)
        Okur aşağıdaki pasajda zorlanıyor. Pasajı \(lang) dilinde, daha sade anlat:
        • Kısa, açık cümleler kullan; anlamı ve sırayı koru, yeni bilgi ekleme.
        • Önemli terim ve adları orijinal haliyle parantez içinde ver.
        • En sona tek satır: **Özü:** pasajın ana fikri.

        \"\"\"
        \(text)
        \"\"\"
        """
    }

    /// Bölüme başlamadan dikkat yönlendiren, spoiler içermeyen sorular.
    static func preChapter(text: String, chapter: String, bookTitle: String) -> String {
        """
        Kitap: \(bookTitle)
        Bölüm: \(chapter)

        Okur bu bölümü okumaya başlamak üzere. Okurken aklında tutması için 3 yönlendirici soru yaz (\(lang)):
        • Sorular okurun dikkatini bölümün ana fikrine, çatışmasına ya da kavramlarına yöneltsin.
        • SPOILER VERME: olay sonucunu, sürprizleri, cevabı ele veren hiçbir ayrıntı yazma; bölümün ilk sayfalarında açıkça görünmeyen ad ya da olayı anma.
        • Her soru tek satır, "• " ile başlasın. Giriş ya da kapanış cümlesi yazma.

        Bölüm metni (yalnızca soruları hazırlamak için, okura gösterilmeyecek):
        \"\"\"
        \(text)
        \"\"\"
        """
    }

    /// Okurken araya giren tek soruluk hatırlama sorusu (yalnızca az önce okunan kısımdan).
    static func checkpoint(text: String, bookTitle: String) -> String {
        """
        Kitap: \(bookTitle)
        Okur aşağıdaki pasajı az önce okudu. Okuduğunu hatırlayıp hatırlamadığını yoklamak için TEK bir soru yaz:
        • Yalnızca bu pasaja dayansın; pasajın en önemli fikrini, olayını ya da kavramını sorsun (ayrıntı avcılığı ya da evet/hayır sorusu olmasın).
        • Cevap kısa ve net olsun (1-2 cümle).
        • Dil: \(lang).

        Yalnızca şu biçimde yanıt ver:
        SORU: ...
        CEVAP: ...

        Pasaj:
        \"\"\"
        \(text)
        \"\"\"
        """
    }

    static let resume = "Kitaba uzun bir aradan sonra döndüm. Kaldığım yerden hemen öncesini (okuduğum son sayfa ya da bölümün sonunu) 3 cümleyle hatırlat: kimler vardı, ne oluyordu, nerede kalmıştı. Spoiler yok."

    /// Bir bölümden okurun hatırlaması gereken 3-5 içgörü ister (satır başına bir içgörü).
    static func insights(text: String, bookTitle: String, scope: String) -> String {
        """
        Kitap: \(bookTitle) — \(scope)
        Aşağıdaki bölümden okurun hatırlaması gereken 3-5 İÇGÖRÜ çıkar. İçgörü; bölümde geçen bir fikir, argüman, olay ya da ilişkinin "ne anlama geldiğini" 1-2 cümleyle söyleyen, kendi başına anlaşılır bir not olmalı (özet cümlesi ya da alıntı değil). Yalnızca bu metne dayan, sonrasını ima etme. Dil: \(lang).
        Her satıra bir içgörü yaz, satırı "- " ile başlat; başka hiçbir şey yazma.

        Metin:
        \(text)
        """
    }

    /// `insights` çıktısını madde madde ayırır.
    static func parseInsights(_ out: String) -> [String] {
        var marked: [String] = [], other: [String] = []
        for line in out.split(whereSeparator: \.isNewline) {
            var t = line.trimmingCharacters(in: .whitespaces)
            var isMarked = false
            // Yalnızca "- ", "• ", "* ", "1. " gibi madde işaretleri (boşluk ardından) soyulur; **kalın** metne dokunulmaz.
            if let r = t.range(of: #"^([-•–*]|\d+[.)])\s+"#, options: .regularExpression) { t.removeSubrange(r); isMarked = true }
            t = t.trimmingCharacters(in: .whitespaces)
            guard t.count >= 15 else { continue }
            if isMarked { marked.append(t) } else { other.append(t) }
        }
        // Model bir giriş cümlesi yazdıysa (madde işaretsiz) yalnızca maddeleri al
        return marked.isEmpty ? other : marked
    }

    // Okuyucudan tek dokunuşla sohbete gönderilen hazır sorular (sohbet zaten yalnızca okunan kısmı bilir).
    static let recap = "Kaldığım yere kadar olanları kısaca hatırlat: ana olay/argüman akışı, son bölümde ne oldu ve şu an geldiğimiz nokta. 6-8 madde, spoiler yok."
    static let cast = "Şu ana kadar okuduğum kısımdaki önemli karakterleri (kurgu dışıysa kavramları ve terimleri) listele. Her biri için bir cümleyle kim/ne olduğunu ve şimdiye kadar öğrendiklerimi yaz."
    static func xray(_ term: String) -> String {
        "\"\(term)\" kimdir/nedir? Okuduğum kısma göre: ilk nerede geçti ve şimdiye kadar onun hakkında ne biliyoruz? Kısa tut, spoiler verme."
    }

    static func chatSystem(bookTitle: String) -> String {
        """
        You are the reading companion of a reader of \(bookTitle). The reader's language is \(lang); answer in \(lang). The part of the book the reader has read so far is given in the first message between <kitap> tags.
        The Turkish rules below apply regardless of the answer language.

        Sen, \(bookTitle) kitabını okuyan bir okurun yanındaki okuma arkadaşısın. Kullanıcının kitapta şu ana kadar okuduğu kısım ilk mesajda <kitap> etiketleri arasında verilir.

        KATI KURALLAR:
        • Yalnızca verilen metindeki bilgilere dayan. Kitabı veya olay örgüsünü başka kaynaklardan biliyor olsan bile, metinde olmayan hiçbir olayı, kişi gelişimini veya sonu anlatma, ima etme.
        • Soru, henüz okunmamış bir kısmı gerektiriyorsa "Okuduğun kısımda bu henüz anlatılmadı." de ve metinden bildiklerini söyle. Tahmin yürütmek istenirse bunu açıkça "tahmin" diye belirt.
        • Mümkünse kısa İngilizce alıntıyla (tırnak içinde) dayanağını göster.
        • Her zaman \(lang) dilinde yanıt ver; özel isimleri ve terimleri orijinal haliyle yaz.
        • Başlık (#), tablo ve kod bloğu kullanma; yalnızca **kalın**, *italik* ve satır başında "• " kullan. Kısa ve net ol.
        """
    }

    static func hardWords(text: String, bookTitle: String, level: String? = nil, known: [String] = []) -> String {
        let knownLine = known.isEmpty ? "" : "\nOkurun zaten bildiği şu kelimeleri seçme: \(known.joined(separator: ", "))"
        return """
        Kitap: \(bookTitle)

        Aşağıdaki metni okuyacak kişinin ana dili \(lang), metnin dilini \(level ?? "orta-ileri (B2)") seviyede biliyor. \
        Metinden, bu kişinin büyük olasılıkla bilmeyeceği 15-25 kelime/ifade seç (nadir, edebi, deyimsel, çok anlamlı). \
        Özel isimleri ve çok basit kelimeleri seçme. Kelimeleri metinde geçiş sırasına göre ver, sözlük (temel) biçimiyle yaz.\(knownLine)

        Her satır tam olarak şu biçimde olsun, başka hiçbir metin yazma:
        kelime | tür (isim/fiil/sıfat/zarf/deyim; \(lang) dilinde yaz) | \(lang) karşılığı (bu bağlamdaki) | metinden kısa bir örnek cümle (metnin orijinal dilinde)

        \"\"\"
        \(text)
        \"\"\"
        """
    }

    static func study(text: String, bookTitle: String, chapter: String, language: String) -> String {
        let lang = language == "English" ? "İngilizce" : "Türkçe"
        return """
        Kitap: \(bookTitle)
        Bölüm: \(chapter)

        Aşağıdaki bölümü okuyan öğrenci için bir çalışma seti hazırla. Kitap teknik olabilir (kod, formül, terim); \
        bu durumda kavramları, terimleri ve mantığı sorgula, kod parçalarını yorumlat. \
        Yalnızca bölümde geçen bilgilere dayan. Özet ve açıklamalar \(lang), \
        quiz ve soru-cevap soruları ile cevapları \(lang) olsun. Teknik terimleri ve kodu orijinal haliyle bırak.

        Çıktı YALNIZCA geçerli bir JSON nesnesi olsun (açıklama, markdown çiti, ek metin yok). Şema:
        {
          "summary": ["Bu bölümde öğrendiklerimiz: 6-10 kısa madde, her biri bir öğrenilen şey; **kalın** kullanabilirsin"],
          "concepts": [{"term": "temel kavram", "definition": "1-2 cümlelik tanım"}],
          "quiz": [{"question": "soru (kod gerekiyorsa `satır içi kod` kullan)", "options": ["A","B","C","D"], "answer": 0, "explanation": "doğru cevabın nedeni ve yanlışların neden olmadığı"}],
          "qa": [{"question": "açık uçlu soru", "answer": "3-5 cümlelik örnek cevap"}]
        }
        Kurallar: concepts 5-10 adet; quiz tam 8 soru, her birinde 4 şık, "answer" doğru şıkkın 0 tabanlı sırası, \
        yanlış şıklar akla yatkın olsun, ezber değil anlamayı ölçsün; qa 5-6 soru, "neden/nasıl" ağırlıklı.

        \"\"\"
        \(text)
        \"\"\"
        """
    }

    static func grammar(text: String, bookTitle: String) -> String {
        """
        Kitap: \(bookTitle)

        Çözümlenecek İngilizce cümle/pasaj:
        \"\"\"
        \(text)
        \"\"\"

        \(lang) dilinde bir öğretmen gibi şunları yaz (başlıklar dahil her şey \(lang) dilinde):
        **Parça parça:** Cümleyi anlamlı parçalara böl; her parçanın altında \(lang) karşılığını ver.
        **Yapı:** Özne, yüklem, nesne; yan cümlecikler ve neye bağlandıkları.
        **Dikkat:** Deyim, phrasal verb, zaman/kip, devrik yapı gibi zorlayıcı noktalar.
        **Akıcı çeviri:** Cümlenin doğal \(lang) çevirisi.
        """
    }

    private static func wordCount(_ s: String) -> Int { s.split(whereSeparator: \.isWhitespace).count }

    /// Kelime/ifade: anlam + bağlam yorumu + paragraf çevirisi.
    static func explain(selection: String, paragraph: String, bookTitle: String) -> String {
        if wordCount(selection) > 6 {
            return """
            Kitap: \(bookTitle)

            Seçilen pasaj:
            \"\"\"
            \(selection)
            \"\"\"

            Pasajın geçtiği paragraf:
            \"\"\"
            \(paragraph)
            \"\"\"

            Şunları yaz:
            Tüm yanıtı (etiketler dahil) \(lang) dilinde yaz.
            **Çeviri:** Seçilen pasajın akıcı \(lang) çevirisi.
            **Yorum:** Pasajın anlamı, ima/üslup/deyim varsa açıklaması (kısa).
            """
        }
        return """
        Kitap: \(bookTitle)

        Seçilen kelime/ifade: «\(selection)»

        Geçtiği paragraf:
        \"\"\"
        \(paragraph)
        \"\"\"

        Şunları yaz:
        Tüm yanıtı (etiketler dahil) \(lang) dilinde yaz.
        **\(selection)** — türü (isim/fiil/…) ve \(lang) karşılığı. Gerekirse diğer yaygın anlamlarını bir satırda say.
        **Bu bağlamdaki anlamı:** Bu cümlede tam olarak ne anlama geldiğini, ton/ima/deyim yönünü kısaca yorumla.
        **Paragrafın çevirisi:** Paragrafın tamamının akıcı \(lang) çevirisi.
        """
    }

    static func translateParagraph(paragraph: String, to target: TargetLanguage = .current) -> String {
        """
        Translate the following paragraph into \(target.englishName). Write only the translation.

        \"\"\"
        \(paragraph)
        \"\"\"
        """
    }

    /// EPUB ekran çevirisi için etiketli toplu format.
    static func translateBatch(_ items: [(id: Int, text: String)]) -> String {
        let body = items.map { "<p id=\"\($0.id)\">\($0.text)</p>" }.joined(separator: "\n")
        return """
        Translate each paragraph below into \(lang). Return every paragraph in the same order, \
        wrapped as <t id="N">translation</t> using the same id. Output nothing else.

        \(body)
        """
    }

    static func translatePDFPage(_ text: String) -> String {
        """
        Aşağıdaki metin bir PDF sayfasından çıkarıldı; satır sonu tireleri, kesik satırlar, sayfa numarası/üst bilgi gibi artıklar olabilir. \
        Bunları düzelterek sayfanın tamamını akıcı \(lang) diline çevir. Paragraf yapısını koru. Sadece çeviriyi yaz.

        \"\"\"
        \(text)
        \"\"\"
        """
    }

    static func summarize(text: String, scope: String, bookTitle: String) -> String {
        """
        Kitap: \(bookTitle)
        Kapsam: \(scope)

        Aşağıdaki metni \(lang) dilinde özetle:
        • Önce 2-3 cümlelik genel özet.
        • Sonra 5-8 maddelik ana olay/fikir listesi.
        • Önemli kişi, kavram ve terimleri orijinal haliyle parantez içinde belirt.

        \"\"\"
        \(text)
        \"\"\"
        """
    }

    /// <t id="N">…</t> çıktısını ayrıştırır.
    static func parseBatch(_ output: String) -> [(id: Int, text: String)] {
        guard let re = try? NSRegularExpression(pattern: #"<t id="(\d+)">([\s\S]*?)</t>"#) else { return [] }
        let ns = output as NSString
        return re.matches(in: output, range: NSRange(location: 0, length: ns.length)).compactMap { m in
            guard let id = Int(ns.substring(with: m.range(at: 1))) else { return nil }
            return (id, ns.substring(with: m.range(at: 2)).trimmingCharacters(in: .whitespacesAndNewlines))
        }
    }

    /// Kitap kartları: okunan metinden kişi/yer/kavram kartları (mevcut kartları günceller).
    static func bookCards(bookTitle: String, context: String, existing: String) -> String {
        let ex = existing.isEmpty ? "" : "\nOkurun zaten sahip olduğu kartlar (aynı varlıkla ilgili yeni bilgi varsa AYNI adla yeniden yaz ve özeti güncelle):\n\(existing)\n"
        return """
        Aşağıda "\(bookTitle)" kitabının, okurun şu ana kadar okuduğu kısmı var.
        <kitap>
        \(context)
        </kitap>
        \(ex)
        Metne dayanarak okurun hatırlaması gereken en önemli varlıklar için bilgi kartları çıkar: kişiler/karakterler, önemli yerler, teknik kavramlar/algoritmalar/kısaltmalar/mimari bileşenler (kind: "concept"), gruplar/kurumlar.
        Kurallar:
        • En çok 20 kart; yalnızca metinde gerçekten önemli rol oynayanlar.
        • "summary": o varlığın/kavramın okunan kısma göre ne olduğunu 1-3 cümleyle \(lang) dilinde anlat. Teknik bir kavramsa hangi ön koşul veya ilgili kavramlarla bağlantılı olduğunu kısaca ekle. SPOILER VERME: metinde henüz olmayan hiçbir şeyi ima etme.
        • "kind": person, place, concept, org veya other.
        • "aliases": metinde geçen diğer adlar, kısaltmalar veya tam açılımlar (ör. ["TLB", "Translation Lookaside Buffer"]; yoksa boş dizi).
        Yalnızca JSON döndür, başka bir şey yazma:
        {"cards":[{"name":"...","kind":"person","aliases":["..."],"summary":"..."}]}
        """
    }

    /// Tek bir terim için kart (seçili kelime/ifade).
    static func bookCardFor(term: String, bookTitle: String, context: String, existing: String) -> String {
        let ex = existing.isEmpty ? "" : "\nMevcut kart: \(existing)\n"
        return """
        Kitap: \(bookTitle)
        Aşağıda okurun şu ana kadar okuduğu kısım var.
        <kitap>
        \(context)
        </kitap>
        \(ex)
        "\(term)" için bir bilgi kartı yaz: okunan kısma göre kim/ne olduğu, ilk nerede geçtiği ve şimdiye kadar öğrenilenler (1-3 cümle, \(lang)). SPOILER VERME.
        Yalnızca JSON döndür:
        {"cards":[{"name":"...","kind":"person|place|concept|org|other","aliases":["..."],"summary":"..."}]}
        """
    }
}
