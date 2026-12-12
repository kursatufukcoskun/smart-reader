import Foundation
import SwiftUI

/// Dil öğrenme modunda "bildiğim kelime" (senkronlanır: known-words.json). Kimlik: "<dil>:<kelime küçük harf>".
struct KnownWord: Identifiable, Codable, Hashable {
    var id: String
    var lang: String
    var word: String
    var updatedAt: Date
    var stamp: Date { updatedAt }
}

@MainActor
final class KnownWordStore: ObservableObject {
    @Published private(set) var items: [KnownWord] = []
    /// Silme kayıtları; anahtarlar büyük harfli ("EN:DOG") — diğer platformlarla aynı.
    private(set) var deleted: [String: Date] = [:]
    private var keys: Set<String> = []
    private var saveTask: Task<Void, Never>?
    private var url: URL { Paths.base.appendingPathComponent("known-words.json") }
    private var deletedURL: URL { Paths.base.appendingPathComponent("known-words-deleted.json") }

    init() { load() }

    /// Küçük harf, çevresindeki noktalama atılmış.
    static func normalize(_ w: String) -> String {
        let junk = CharacterSet.alphanumerics.inverted
        return w.lowercased().trimmingCharacters(in: junk)
    }

    private func rebuildKeys() { keys = Set(items.map { $0.id.uppercased() }) }

    func isKnown(_ lang: String, _ word: String) -> Bool {
        keys.contains("\(lang):\(Self.normalize(word))".uppercased())
    }

    /// Kelimeleri bilinenlere ekler; eklenen sayıyı döner.
    @discardableResult
    func mark(_ lang: String, _ words: [String]) -> Int {
        var n = 0
        for raw in words {
            let w = Self.normalize(raw)
            if w.isEmpty || isKnown(lang, w) { continue }
            items.append(KnownWord(id: "\(lang):\(w)", lang: lang, word: w, updatedAt: Date()))
            keys.insert("\(lang):\(w)".uppercased())
            n += 1
        }
        if n > 0 { scheduleSave() }
        return n
    }

    func unmark(_ lang: String, _ word: String) {
        let id = "\(lang):\(Self.normalize(word))"
        deleted[id.uppercased()] = Date()
        items.removeAll { $0.id.uppercased() == id.uppercased() }
        rebuildKeys()
        scheduleSave()
    }

    func count(for lang: String) -> Int { items.filter { $0.lang == lang }.count }

    func replaceFromSync(items: [KnownWord], deleted: [String: Date]) {
        self.items = items
        self.deleted = deleted
        rebuildKeys()
        save()
    }

    private func load() {
        if let data = try? Data(contentsOf: url), let decoded = try? JSONDecoder().decode([KnownWord].self, from: data) {
            items = decoded
        }
        if let d = try? Data(contentsOf: deletedURL), let m = try? JSONDecoder().decode([String: Date].self, from: d) {
            deleted = Dictionary(m.map { ($0.key.uppercased(), $0.value) }, uniquingKeysWith: { max($0, $1) })
        }
        rebuildKeys()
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
        if let data = try? JSONEncoder().encode(deleted) { try? data.write(to: deletedURL, options: .atomic) }
    }
}
