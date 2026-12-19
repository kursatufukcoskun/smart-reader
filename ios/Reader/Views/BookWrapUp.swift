import SwiftUI

/// Kitap karnesi: okuma süresi, gün/oturum sayısı, vurgu-not-kelime sayıları ve vurgulardan yapay zekâ kapanış özeti.
struct BookWrapUpView: View {
    let book: Book
    @EnvironmentObject var tracker: ReadingTracker
    @EnvironmentObject var highlights: HighlightStore
    @EnvironmentObject var vocab: VocabStore
    @EnvironmentObject var journal: JournalStore
    @EnvironmentObject var bookCards: BookCardStore
    @EnvironmentObject var settings: ReaderSettings
    @StateObject private var ai = AIAssistant()
    @State private var copiedMd = false
    @Environment(\.dismiss) private var dismiss

    private var entries: [ReadingEntry] { tracker.entries(for: book.id) }
    private var seconds: Double { entries.reduce(0) { $0 + $1.seconds } }
    private var sessions: Int { entries.reduce(0) { $0 + $1.sessions } }
    private var days: Int { Set(entries.map(\.day)).count }
    private var span: Int {
        let dates = entries.compactMap { ReadingTracker.date(from: $0.day) }
        guard let lo = dates.min(), let hi = dates.max() else { return 0 }
        return (Calendar.current.dateComponents([.day], from: lo, to: hi).day ?? 0) + 1
    }
    private var marks: [Highlight] { highlights.forBook(book.id).filter { !$0.isInsight } }
    private var notes: Int { marks.filter { !$0.note.isEmpty }.count }
    private var journalEntries: [JournalEntry] { journal.forBook(book.id) }
    private var words: Int { vocab.entries.filter { $0.bookID == book.id && !$0.isCard }.count }
    private var cards: Int { vocab.entries.filter { $0.bookID == book.id && $0.isCard }.count }

    private func tile(_ value: String, _ label: String, _ icon: String) -> some View {
        VStack(spacing: 6) {
            Image(systemName: icon).font(.title3).foregroundStyle(Color.accentColor)
            Text(value).font(.title2.weight(.semibold).monospacedDigit())
            Text(label).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 14)
        .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 14))
    }

    private func summarize() {
        var text = ""
        for h in marks {
            text += "- \"\(h.text.replacingOccurrences(of: "\n", with: " "))\""
            if !h.note.isEmpty { text += " — not: \(h.note)" }
            text += "\n"
        }
        if !journalEntries.isEmpty {
            text += "\nOkurun bölüm sonu günlüğü:\n"
            for j in journalEntries {
                text += "- \(j.chapterTitle)\(j.mood.map { " (\($0))" } ?? "")\(j.note.isEmpty ? "" : ": \(j.note)")\n"
            }
        }
        let config = settings.config(.smart)
        let body = String(text.prefix(60_000))
        ai.start(AIRequest(
            title: "Kapanış özeti: \(book.title)",
            system: Prompts.summarySystem,
            user: Prompts.wrapUp(title: book.title, author: book.author, highlights: body),
            config: config,
            maxTokens: 2048,
            cacheKey: ResponseCache.key("wrapup", config.cacheID, book.id.uuidString, body)))
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    VStack(spacing: 6) {
                        Text("🎉").font(.system(size: 44))
                        Text("Kitabı tamamladın!").font(.title2.weight(.bold))
                        Text(book.title).font(.headline).multilineTextAlignment(.center)
                        if !book.author.isEmpty { Text(book.author).font(.subheadline).foregroundStyle(.secondary) }
                    }
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 130), spacing: 12)], spacing: 12) {
                        tile(Duration.text(seconds), "okuma süresi", "clock")
                        tile("\(span > 0 ? span : days)", span > 1 ? "günde (\(days) gün okudun)" : "gün", "calendar")
                        tile("\(sessions)", "oturum", "book")
                        tile("\(marks.count)", "vurgu (\(notes) not)", "highlighter")
                        tile("\(words)", "öğrenilen kelime", "text.book.closed")
                        tile("\(journalEntries.count)", "bölüm günlüğü", "book.closed")
                        tile("\(cards)", "tekrar kartı", "rectangle.on.rectangle.angled")
                    }
                    if !journalEntries.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("Okuma günlüğün").font(.headline)
                            ForEach(journalEntries) { j in
                                HStack(alignment: .top, spacing: 10) {
                                    Text(j.mood ?? "✍️").font(.title3)
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(j.chapterTitle).font(.subheadline.weight(.semibold))
                                        if !j.note.isEmpty {
                                            Text(j.note).font(.footnote).foregroundStyle(.secondary)
                                        }
                                    }
                                    Spacer()
                                }
                                .padding(12)
                                .background(.quaternary.opacity(0.4), in: RoundedRectangle(cornerRadius: 12))
                            }
                        }
                    }
                    Button { summarize() } label: {
                        Label("Vurgularımdan kapanış özeti oluştur", systemImage: "sparkles").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(marks.isEmpty && journalEntries.isEmpty)
                    let md = BookMarkdownExporter.export(
                        book: book,
                        totalSeconds: seconds,
                        highlights: highlights.forBook(book.id),
                        journal: journalEntries,
                        cards: bookCards.forBook(book.id)
                    )
                    if let url = BookMarkdownExporter.writeTempFile(book: book, markdown: md) {
                        ShareLink(item: url, subject: Text(book.title), preview: SharePreview("\(book.title).md")) {
                            Label("Obsidian / Markdown (.md) dışa aktar", systemImage: "doc.text")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                    } else {
                        Button {
                            UIPasteboard.general.string = md
                            copiedMd = true
                        } label: {
                            Label(copiedMd ? "Markdown kopyalandı ✓" : "Obsidian / Markdown kopyala", systemImage: "doc.on.doc")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                    }
                    if marks.isEmpty && journalEntries.isEmpty {
                        Text("Bu kitaptan henüz vurgu ya da bölüm notu olmadığı için özet oluşturulamıyor.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                }
                .padding(20)
            }
            .navigationTitle("Kitap karnesi")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Kapat") { dismiss() } } }
            .aiSheet(ai)
        }
    }
}

/// Bölüm sonu nefes anı: 1-2 cümlelik serbest izlenim ve duygu etiketi.
struct ChapterJournalSheet: View {
    let bookID: UUID
    let chapter: Int
    let chapterTitle: String
    var nextEstimate: String? = nil
    @EnvironmentObject var journal: JournalStore
    @EnvironmentObject var sync: SyncManager
    @Environment(\.dismiss) private var dismiss
    @State private var mood: String? = nil
    @State private var note = ""

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(chapterTitle).font(.headline)
                    if let nextEstimate {
                        Text("Sıradaki bölüm ~\(nextEstimate)").font(.caption).foregroundStyle(.secondary)
                    }
                }
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(JournalEntry.moods, id: \.emoji) { m in
                            let selected = mood == m.emoji
                            Button {
                                mood = selected ? nil : m.emoji
                            } label: {
                                Text("\(m.emoji) \(m.label)")
                                    .font(.caption.weight(selected ? .semibold : .regular))
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .background(selected ? Color.accentColor.opacity(0.2) : Color(.secondarySystemFill), in: Capsule())
                                    .overlay(Capsule().stroke(selected ? Color.accentColor : Color.clear, lineWidth: 1))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                TextEditor(text: $note)
                    .frame(minHeight: 110)
                    .padding(8)
                    .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 12))
                    .overlay(alignment: .topLeading) {
                        if note.isEmpty {
                            Text("Bu bölümde aklında ne kaldı veya ne hissettin?")
                                .foregroundStyle(.tertiary)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 16)
                                .allowsHitTesting(false)
                        }
                    }
                Spacer()
            }
            .padding(20)
            .navigationTitle("Bölüm sonu nefes anı")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("Kapat") { dismiss() } }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Kaydet") {
                        journal.upsert(bookID: bookID, chapter: chapter, chapterTitle: chapterTitle, mood: mood, note: note)
                        sync.syncSoon()
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
            .onAppear {
                if let ex = journal.forChapter(bookID, chapter: chapter) {
                    mood = ex.mood
                    note = ex.note
                }
            }
        }
    }
}
