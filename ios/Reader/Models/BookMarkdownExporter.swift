import Foundation

/// Obsidian / Logseq uyumlu zengin Markdown bilgi tabanı dışa aktarıcısı.
enum BookMarkdownExporter {
    private static func yamlEsc(_ s: String) -> String {
        s.replacingOccurrences(of: "\"", with: "\\\"").replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: .whitespaces)
    }

    private static func wikiLink(_ text: String, cardNames: [String]) -> String {
        guard !cardNames.isEmpty, !text.isEmpty else { return text }
        var out = text
        let sorted = cardNames.filter { $0.trimmingCharacters(in: .whitespaces).count >= 3 }.sorted { $0.count > $1.count }
        for name in sorted {
            let trimmed = name.trimmingCharacters(in: .whitespaces)
            let esc = NSRegularExpression.escapedPattern(for: trimmed)
            guard let re = try? NSRegularExpression(pattern: #"(?<!\[\[)\b(\#(esc))\b(?!\]\])"#, options: [.caseInsensitive]) else { continue }
            let ns = out as NSString
            if let m = re.firstMatch(in: out, range: NSRange(location: 0, length: ns.length)) {
                let matched = ns.substring(with: m.range(at: 1))
                out = ns.replacingCharacters(in: m.range, with: "[[\(matched)]]")
            }
        }
        return out
    }

    static func export(
        book: Book,
        totalSeconds: Double,
        highlights: [Highlight],
        journal: [JournalEntry],
        cards: [BookCard]
    ) -> String {
        let df = DateFormatter()
        df.dateFormat = "yyyy-MM-dd"
        let dateStr = df.string(from: Date())
        var tagSet: [String] = []
        for raw in ["smart-reader"] + (book.tags ?? []) {
            let clean = raw.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: " ", with: "-")
            if !clean.isEmpty, !tagSet.contains(clean) { tagSet.append(clean) }
        }
        let cardNames = cards.map(\.name)
        let marks = highlights.filter { !$0.isInsight }
        let insights = highlights.filter { $0.isInsight }

        var lines: [String] = [
            "---",
            "title: \"\(yamlEsc(book.title))\"",
            "author: \"\(yamlEsc(book.author))\"",
            "tags: [\(tagSet.joined(separator: ", "))]",
        ]
        if let series = book.series, !series.isEmpty {
            lines.append("series: \"\(yamlEsc(series))\"")
        }
        lines.append("progress: \(Int((book.progress * 100).rounded()))%")
        lines.append("reading_minutes: \(Int((totalSeconds / 60).rounded()))")
        lines.append("exported_at: \(dateStr)")
        lines.append("---")
        lines.append("")
        lines.append("# \(book.title)")
        var meta: [String] = []
        if !book.author.isEmpty { meta.append("Yazar: \(book.author)") }
        meta.append("Okuma süresi: \(Duration.text(totalSeconds))")
        meta.append("Vurgu: \(marks.count)")
        if !cards.isEmpty { meta.append("Kavram kartı: \(cards.count)") }
        lines.append("> \(meta.joined(separator: " · "))")
        lines.append("")

        if !cards.isEmpty {
            lines.append("## Kavram Kartları")
            for c in cards {
                let aliasText = (c.aliases ?? []).isEmpty ? "" : " · diğer adlar: \((c.aliases ?? []).joined(separator: ", "))"
                let summary = wikiLink(c.summary, cardNames: cardNames.filter { $0 != c.name })
                lines.append("- **[[\(c.name)]]** *(\(BookCard.kindTitle(c.kind))\(aliasText))*: \(summary)")
            }
            lines.append("")
        }

        if !journal.isEmpty || !marks.isEmpty {
            lines.append("## Bölüm Notları & Vurgular")
            let chapters = Array(Set(journal.map(\.chapter) + marks.compactMap(\.chapter))).sorted()
            let ungrouped = marks.filter { $0.chapter == nil }

            for ch in chapters {
                let jList = journal.filter { $0.chapter == ch }
                let hList = marks.filter { $0.chapter == ch }
                let heading = jList.first.flatMap { $0.chapterTitle.isEmpty ? nil : $0.chapterTitle }
                    ?? hList.first.flatMap { $0.location.isEmpty ? nil : $0.location }
                    ?? "Bölüm \(ch + 1)"
                lines.append("")
                lines.append("### \(heading)")
                for j in jList {
                    let mood = j.mood.flatMap { $0.isEmpty ? nil : " (\($0))" } ?? ""
                    lines.append("> ✍️ **Okuma günlüğü\(mood):** \(wikiLink(j.note, cardNames: cardNames))")
                }
                for h in hList {
                    let quote = wikiLink(h.text.replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: .whitespaces), cardNames: cardNames)
                    lines.append("- \"\(quote)\"")
                    if !h.note.isEmpty {
                        lines.append("  - Not: \(wikiLink(h.note.trimmingCharacters(in: .whitespaces), cardNames: cardNames))")
                    }
                }
            }

            if !ungrouped.isEmpty {
                lines.append("")
                lines.append("### Sayfa Vurguları")
                for h in ungrouped {
                    let loc = h.location.isEmpty ? "" : " *(\(h.location))*"
                    let quote = wikiLink(h.text.replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: .whitespaces), cardNames: cardNames)
                    lines.append("- \"\(quote)\"\(loc)")
                    if !h.note.isEmpty {
                        lines.append("  - Not: \(wikiLink(h.note.trimmingCharacters(in: .whitespaces), cardNames: cardNames))")
                    }
                }
            }
            lines.append("")
        }

        if !insights.isEmpty {
            lines.append("## Yapay Zekâ İçgörüleri")
            for h in insights {
                lines.append("- \(wikiLink(h.text.trimmingCharacters(in: .whitespaces), cardNames: cardNames))")
            }
            lines.append("")
        }

        return lines.joined(separator: "\n")
    }

    static func writeTempFile(book: Book, markdown: String) -> URL? {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_ "))
        let clean = book.title.unicodeScalars.filter { allowed.contains($0) }.map(String.init).joined()
            .trimmingCharacters(in: .whitespaces).replacingOccurrences(of: " ", with: "-")
        let name = "\(clean.isEmpty ? "kitap-notlari" : clean).md"
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        do {
            try markdown.write(to: url, atomically: true, encoding: .utf8)
            return url
        } catch {
            return nil
        }
    }
}
