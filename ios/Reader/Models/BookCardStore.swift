import Foundation
import SwiftUI

/// Kitap içi bilgi kartı (kişi, yer, kavram…): okunan yere kadar öğrenilenlerin özeti. Senkronlanır: bookcards.json.
struct BookCard: Identifiable, Codable, Hashable {
    var id = UUID()
    var bookID: UUID
    var name: String
    /// person | place | concept | org | other
    var kind: String = "other"
    var aliases: [String]?
    var summary: String = ""
    var firstChapter: Int?
    var firstPage: Int?
    var asOfChapter: Int?
    var asOfPage: Int?
    var createdAt = Date()
    var updatedAt: Date?
    var stamp: Date { updatedAt ?? createdAt }

    static let kinds: [(key: String, title: String)] = [("person", "Kişi"), ("place", "Yer"), ("concept", "Kavram"), ("org", "Grup"), ("other", "Diğer")]
    static func kindTitle(_ k: String) -> String { kinds.first { $0.key == k }?.title ?? "Diğer" }

    /// Kartın ilk göründüğü yer verilen konumdan ileride değilse okuyucuya gösterilir (spoiler koruması).
    func visible(chapter: Int? = nil, page: Int? = nil) -> Bool {
        if let c = chapter, let f = firstChapter { return f <= c }
        if let p = page, let f = firstPage { return f <= p }
        return true
    }

    static func norm(_ s: String) -> String {
        s.lowercased().components(separatedBy: CharacterSet.alphanumerics.inverted).filter { !$0.isEmpty }.joined(separator: " ")
    }

    func matches(_ term: String) -> Bool {
        let t = Self.norm(term)
        if t.isEmpty { return false }
        return Self.norm(name) == t || (aliases ?? []).contains { Self.norm($0) == t }
    }
}

@MainActor
final class BookCardStore: ObservableObject {
    @Published private(set) var items: [BookCard] = []
    private(set) var deleted: [UUID: Date] = [:]
    private var saveTask: Task<Void, Never>?
    private var url: URL { Paths.base.appendingPathComponent("bookcards.json") }
    private var deletedURL: URL { Paths.base.appendingPathComponent("bookcards-deleted.json") }

    init() { load() }

    func forBook(_ bookID: UUID) -> [BookCard] {
        items.filter { $0.bookID == bookID }.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    func visible(for bookID: UUID, chapter: Int? = nil, page: Int? = nil) -> [BookCard] {
        forBook(bookID).filter { $0.visible(chapter: chapter, page: page) }
    }

    func find(_ bookID: UUID, term: String) -> BookCard? { forBook(bookID).first { $0.matches(term) } }

    func update(_ card: BookCard) {
        guard let i = items.firstIndex(where: { $0.id == card.id }) else { return }
        var c = card
        c.updatedAt = Date()
        items[i] = c
        scheduleSave()
    }

    func delete(_ ids: [UUID]) {
        let now = Date()
        for id in ids { deleted[id] = now }
        items.removeAll { ids.contains($0.id) }
        scheduleSave()
    }

    func deleteBook(_ bookID: UUID) { delete(items.filter { $0.bookID == bookID }.map(\.id)) }

    /// Aynı adlı/takma adlı kart varsa günceller, yoksa ekler; sonucu döner.
    @discardableResult
    func upsert(_ incoming: BookCard) -> BookCard {
        let existing = find(incoming.bookID, term: incoming.name)
            ?? (incoming.aliases ?? []).compactMap { find(incoming.bookID, term: $0) }.first
        guard var ex = existing, let i = items.firstIndex(where: { $0.id == ex.id }) else {
            var c = incoming
            c.updatedAt = Date()
            items.append(c)
            scheduleSave()
            return c
        }
        var aliases: [String] = []
        for a in (ex.aliases ?? []) + (incoming.aliases ?? []) {
            if !BookCard.norm(a).isEmpty, BookCard.norm(a) != BookCard.norm(ex.name), !aliases.contains(a) { aliases.append(a) }
        }
        if !incoming.summary.isEmpty { ex.summary = incoming.summary }
        if incoming.kind != "other" { ex.kind = incoming.kind }
        ex.aliases = aliases.isEmpty ? nil : aliases
        ex.asOfChapter = incoming.asOfChapter
        ex.asOfPage = incoming.asOfPage
        ex.updatedAt = Date()
        items[i] = ex
        scheduleSave()
        return ex
    }

    func replaceFromSync(items: [BookCard], deleted: [UUID: Date]) {
        self.items = items
        self.deleted = deleted
        save()
    }

    private func load() {
        if let data = try? Data(contentsOf: url), let decoded = try? JSONDecoder().decode([BookCard].self, from: data) { items = decoded }
        if let d = try? Data(contentsOf: deletedURL), let m = try? JSONDecoder().decode([String: Date].self, from: d) {
            deleted = Dictionary(uniqueKeysWithValues: m.compactMap { k, v in UUID(uuidString: k).map { ($0, v) } })
        }
    }

    private func scheduleSave() {
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 400_000_000)
            if Task.isCancelled { return }
            self?.save()
        }
    }

    func save() {
        if let data = try? JSONEncoder().encode(items) { try? data.write(to: url, options: .atomic) }
        let m = Dictionary(uniqueKeysWithValues: deleted.map { ($0.key.uuidString, $0.value) })
        if let data = try? JSONEncoder().encode(m) { try? data.write(to: deletedURL, options: .atomic) }
    }

    /// Bu kartın diğer kitaplardaki kartlar, vurgular ve okuma günlüğüyle eşleşmeleri.
    func crossBookMatches(
        for card: BookCard,
        books: [Book],
        highlights: [Highlight],
        journal: [JournalEntry]
    ) -> [CrossBookMatch] {
        let titles = Dictionary(uniqueKeysWithValues: books.map { ($0.id, $0.title) })
        let terms = Set(([card.name] + (card.aliases ?? [])).map(BookCard.norm).filter { !$0.isEmpty })
        let longTerms = terms.filter { $0.count >= 3 }
        var out: [CrossBookMatch] = []

        for other in items where other.bookID != card.bookID {
            if terms.contains(where: { other.matches($0) }) {
                out.append(CrossBookMatch(
                    bookTitle: titles[other.bookID] ?? "Diğer kitap",
                    sourceKind: "Kart",
                    snippet: other.summary.isEmpty ? other.name : other.summary
                ))
            }
        }
        if !longTerms.isEmpty {
            func containsTerm(_ raw: String) -> Bool {
                let n = " \(BookCard.norm(raw)) "
                return longTerms.contains { n.contains(" \($0) ") }
            }
            for h in highlights where h.bookID != card.bookID && !h.isInsight {
                if out.count >= 8 { break }
                if containsTerm(h.text) || containsTerm(h.note) {
                    out.append(CrossBookMatch(
                        bookTitle: titles[h.bookID] ?? "Diğer kitap",
                        sourceKind: "Vurgu",
                        snippet: h.note.isEmpty ? h.text : "\(h.text) — \(h.note)"
                    ))
                }
            }
            for j in journal where j.bookID != card.bookID && !j.note.isEmpty {
                if out.count >= 10 { break }
                if containsTerm(j.note) {
                    out.append(CrossBookMatch(
                        bookTitle: titles[j.bookID] ?? "Diğer kitap",
                        sourceKind: "Günlük",
                        snippet: "\(j.chapterTitle): \(j.note)"
                    ))
                }
            }
        }
        return out
    }

    /// En az 2 farklı kitapta ortak geçen kavramlar (kitaplar arası bilgi ağı).
    func sharedConcepts(books: [Book]) -> [SharedConcept] {
        let titles = Dictionary(uniqueKeysWithValues: books.map { ($0.id, $0.title) })
        var groups: [String: [BookCard]] = [:]
        for c in items {
            let key = BookCard.norm(c.name)
            if !key.isEmpty { groups[key, default: []].append(c) }
        }
        var out: [SharedConcept] = []
        for (_, list) in groups {
            var byBook: [UUID: BookCard] = [:]
            for c in list where byBook[c.bookID] == nil { byBook[c.bookID] = c }
            guard byBook.count >= 2, let first = byBook.values.first else { continue }
            let mentions = byBook.map { (titles[$0.key] ?? "Kitap", $0.value.summary) }
                .sorted { $0.0.localizedCaseInsensitiveCompare($1.0) == .orderedAscending }
            out.append(SharedConcept(name: first.name, kind: first.kind, mentions: mentions))
        }
        return out.sorted { $0.mentions.count > $1.mentions.count }
    }
}

struct CrossBookMatch: Identifiable {
    let id = UUID()
    let bookTitle: String
    let sourceKind: String
    let snippet: String
}

struct SharedConcept: Identifiable {
    let id = UUID()
    let name: String
    let kind: String
    let mentions: [(bookTitle: String, summary: String)]
}
