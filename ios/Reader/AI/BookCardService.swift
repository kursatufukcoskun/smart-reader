import Foundation

/// Okunan metinden kitap kartları üretir / günceller. Spoiler koruması için bağlam yalnızca okunan kısımdır.
@MainActor
enum BookCardService {
    enum CardError: LocalizedError {
        case noText, unreadable, noCard
        var errorDescription: String? {
            switch self {
            case .noText: return "Okunan kısımdan metin çıkarılamadı."
            case .unreadable: return "Kartlar okunamadı, tekrar dene."
            case .noCard: return "Bu terim için kart çıkarılamadı."
            }
        }
    }

    private static let maxContext = 120_000

    private static func tail(_ s: String) -> String { s.count > maxContext ? String(s.suffix(maxContext)) : s }

    private static func parse(_ out: String) throws -> [[String: Any]] {
        guard let a = out.firstIndex(of: "{"), let b = out.lastIndex(of: "}"), a < b,
              let data = String(out[a...b]).data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { throw CardError.unreadable }
        let arr = obj["cards"] as? [[String: Any]] ?? []
        return arr.filter { !(($0["name"] as? String)?.trimmingCharacters(in: .whitespaces).isEmpty ?? true) }
    }

    private static func toCard(_ book: Book, _ c: [String: Any], chapter: Int?, page: Int?) -> BookCard {
        let kinds = BookCard.kinds.map(\.key)
        let rawKind = c["kind"] as? String ?? "other"
        let aliases = (c["aliases"] as? [String] ?? []).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        let summary = (c["summary"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return BookCard(bookID: book.id, name: (c["name"] as? String ?? "").trimmingCharacters(in: .whitespaces),
                        kind: kinds.contains(rawKind) ? rawKind : "other",
                        aliases: aliases.isEmpty ? nil : aliases, summary: String(summary.prefix(600)),
                        firstChapter: chapter, firstPage: page, asOfChapter: chapter, asOfPage: page)
    }

    private static func existing(_ store: BookCardStore, _ b: Book) -> String {
        store.forBook(b.id).prefix(40).map { c in
            "- \(c.name)\((c.aliases ?? []).isEmpty ? "" : " (\((c.aliases ?? []).joined(separator: ", ")))"): \(c.summary)"
        }.joined(separator: "\n")
    }

    /// Okunan kısımdan kartları çıkarır ve ekler/günceller. (eklenen, güncellenen) döner.
    static func updateAll(store: BookCardStore, settings: ReaderSettings, book: Book, context: BookContext,
                          chapter: Int? = nil, page: Int? = nil) async throws -> (added: Int, updated: Int) {
        guard !context.text.isEmpty else { throw CardError.noText }
        let cfg = settings.config(.smart)
        let out = try await LLMClient.complete(cfg, system: "You output only valid JSON, with no commentary.",
                                               user: Prompts.bookCards(bookTitle: book.title, context: tail(context.text), existing: existing(store, book)),
                                               maxTokens: 4000)
        var added = 0, updated = 0
        for c in try parse(out) {
            let had = store.find(book.id, term: c["name"] as? String ?? "") != nil
            store.upsert(toCard(book, c, chapter: chapter, page: page))
            if had { updated += 1 } else { added += 1 }
        }
        return (added, updated)
    }

    /// Seçili terim için tek kart; kartı döner.
    static func forTerm(store: BookCardStore, settings: ReaderSettings, book: Book, term: String, context: BookContext,
                        chapter: Int? = nil, page: Int? = nil) async throws -> BookCard {
        guard !context.text.isEmpty else { throw CardError.noText }
        let ex = store.find(book.id, term: term)
        let cfg = settings.config(.fast)
        let out = try await LLMClient.complete(cfg, system: "You output only valid JSON, with no commentary.",
                                               user: Prompts.bookCardFor(term: term, bookTitle: book.title, context: tail(context.text),
                                                                         existing: ex.map { "\($0.name): \($0.summary)" } ?? ""),
                                               maxTokens: 800)
        guard var first = try parse(out).first else { throw CardError.noCard }
        if let ex { first["name"] = ex.name }
        return store.upsert(toCard(book, first, chapter: chapter, page: page))
    }
}
