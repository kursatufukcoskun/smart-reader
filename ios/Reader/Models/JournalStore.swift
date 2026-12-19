import Foundation
import SwiftUI

/// Bölüm sonu nefes anı / okuma günlüğü kaydı. Senkronlanır: journal.json.
struct JournalEntry: Identifiable, Codable, Hashable {
    var id = UUID()
    var bookID: UUID
    var chapter: Int = 0
    var chapterTitle: String = ""
    var mood: String?
    var note: String = ""
    var createdAt = Date()
    var updatedAt: Date?
    var stamp: Date { updatedAt ?? createdAt }

    static let moods: [(emoji: String, label: String)] = [
        ("💡", "İlham"),
        ("🔥", "Heyecan"),
        ("🤔", "Düşündürücü"),
        ("❤️", "Dokunaklı"),
        ("😮", "Şaşırtıcı"),
        ("🌙", "Dingin")
    ]
}

@MainActor
final class JournalStore: ObservableObject {
    @Published private(set) var items: [JournalEntry] = []
    private(set) var deleted: [UUID: Date] = [:]
    private var saveTask: Task<Void, Never>?
    private var url: URL { Paths.base.appendingPathComponent("journal.json") }
    private var deletedURL: URL { Paths.base.appendingPathComponent("journal-deleted.json") }

    init() { load() }

    func forBook(_ bookID: UUID) -> [JournalEntry] {
        items
            .filter { $0.bookID == bookID }
            .sorted { $0.chapter != $1.chapter ? $0.chapter < $1.chapter : $0.createdAt < $1.createdAt }
    }

    func forChapter(_ bookID: UUID, chapter: Int) -> JournalEntry? {
        items.first { $0.bookID == bookID && $0.chapter == chapter }
    }

    func upsert(bookID: UUID, chapter: Int, chapterTitle: String, mood: String?, note: String) {
        let trimmed = note.trimmingCharacters(in: .whitespacesAndNewlines)
        let existing = forChapter(bookID, chapter: chapter)
        if trimmed.isEmpty && (mood == nil || mood!.isEmpty) {
            if let existing { delete([existing.id]) }
            return
        }
        if var ex = existing, let idx = items.firstIndex(where: { $0.id == ex.id }) {
            ex.chapterTitle = chapterTitle
            ex.mood = mood
            ex.note = trimmed
            ex.updatedAt = Date()
            items[idx] = ex
        } else {
            items.append(JournalEntry(bookID: bookID, chapter: chapter, chapterTitle: chapterTitle, mood: mood, note: trimmed, updatedAt: Date()))
        }
        scheduleSave()
    }

    func delete(_ ids: [UUID]) {
        let now = Date()
        for id in ids { deleted[id] = now }
        items.removeAll { ids.contains($0.id) }
        scheduleSave()
    }

    func deleteBook(_ bookID: UUID) { delete(items.filter { $0.bookID == bookID }.map(\.id)) }

    func replaceFromSync(items: [JournalEntry], deleted: [UUID: Date]) {
        self.items = items
        self.deleted = deleted
        save()
    }

    private func scheduleSave() {
        saveTask?.cancel()
        saveTask = Task {
            try? await Task.sleep(nanoseconds: 400_000_000)
            guard !Task.isCancelled else { return }
            save()
        }
    }

    func save() {
        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .iso8601
        if let data = try? enc.encode(items) { try? data.write(to: url, options: .atomic) }
        if let ddata = try? enc.encode(deleted) { try? ddata.write(to: deletedURL, options: .atomic) }
    }

    private func load() {
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        if let data = try? Data(contentsOf: url), let list = try? dec.decode([JournalEntry].self, from: data) {
            items = list
        }
        if let data = try? Data(contentsOf: deletedURL), let map = try? dec.decode([UUID: Date].self, from: data) {
            deleted = map
        }
    }
}
