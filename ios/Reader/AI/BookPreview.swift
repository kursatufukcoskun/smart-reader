import Foundation
import PDFKit

/// Kitaplıkta "Bu kitap ne hakkında?" için kitabın örnek metnini (içindekiler + başlangıç + son kısım) hazırlar.
enum BookPreview {
    static let headChars = 30_000
    static let tailChars = 6_000

    /// Kitabı okuyucuda açmadan, diskteki dosyasından örnek metin üretir. Metin yoksa nil.
    static func sample(for book: Book) async -> String? {
        await Task.detached(priority: .userInitiated) { () -> String? in
            let s = book.kind == .epub ? epubSample(book) : pdfSample(book)
            return s.trimmingCharacters(in: .whitespacesAndNewlines).count >= 200 ? s : nil
        }.value
    }

    private static func epubSample(_ book: Book) -> String {
        guard let pkg = try? EPUBPackage.load(from: Paths.epubRoot(for: book)) else { return "" }
        var out = ""
        let toc = pkg.toc.map(\.title).filter { !$0.isEmpty }
        if !toc.isEmpty { out += "İÇİNDEKİLER:\n" + toc.prefix(80).map { "- \($0)" }.joined(separator: "\n") + "\n\n" }
        var head = ""
        var used = 0
        for (i, item) in pkg.spine.enumerated() {
            let t = HTMLText.extract(from: item.url)
            if t.isEmpty { continue }
            head += t + "\n\n"
            used = i
            if head.count >= headChars { break }
        }
        out += String(head.prefix(headChars))
        // Son bölümden kısa bir parça (sonuç/özet bölümleri için)
        if used < pkg.spine.count - 1, let last = pkg.spine.last {
            let t = HTMLText.extract(from: last.url)
            if !t.isEmpty { out += "\n\n[… kitabın son bölümünden …]\n" + String(t.suffix(tailChars)) }
        }
        return out
    }

    private static func pdfSample(_ book: Book) -> String {
        guard let doc = PDFDocument(url: Paths.file(for: book)), !doc.isLocked else { return "" }
        var head = ""
        var i = 0
        while i < doc.pageCount, head.count < headChars {
            if let t = doc.page(at: i)?.string { head += PDFText.paragraphs(in: t).joined(separator: "\n\n") + "\n\n" }
            i += 1
        }
        var out = String(head.prefix(headChars))
        if i < doc.pageCount {
            var tail = ""
            var j = doc.pageCount - 1
            while j >= i, tail.count < tailChars {
                if let t = doc.page(at: j)?.string { tail = PDFText.paragraphs(in: t).joined(separator: "\n\n") + "\n\n" + tail }
                j -= 1
            }
            if !tail.isEmpty { out += "\n\n[… kitabın son sayfalarından …]\n" + String(tail.suffix(tailChars)) }
        }
        return out
    }
}

extension Prompts {
    static func bookPreview(title: String, author: String, sample: String) -> String {
        """
        Okur "\(title)"\(author.isEmpty ? "" : " (\(author))") kitabını/yazısını okumaya başlamadan önce ön bilgi edinmek istiyor. Aşağıda içindekiler, başlangıç ve son kısımdan örnekler var. Şunları yaz:
        1) Bu metin ne hakkında? (2-3 cümle)
        2) Ana konular ve temel fikirler (4-6 madde).
        3) Okumak için gereken ön bilgi ve hedef okur (teknikse hangi kavramları bilmek gerekir).
        4) Okurken dikkat edilecekler ya da kısa bir okuma önerisi.
        Spoiler verme; kurgu ise sonu açıklama. Yalnızca verilen örneğe dayan, örnekte olmayan şeyi uydurma; emin değilsen belirt.

        <orneklem>
        \(sample)
        </orneklem>
        """
    }
}
