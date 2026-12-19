import SwiftUI

// MARK: - Konum çakışması

func relativeTime(_ d: Date?) -> String {
    guard let d else { return "" }
    let f = RelativeDateTimeFormatter()
    f.locale = Locale(identifier: "tr_TR")
    f.unitsStyle = .short
    return f.localizedString(for: d, relativeTo: Date())
}

/// Başka cihazda farklı bir konum varsa iki konumu yan yana gösterir; hangisinin korunacağı sorulur.
struct PositionConflictSheet: View {
    let local: PosInfo
    let remote: PosInfo
    var onChoice: (ConflictChoice) -> Void
    @Environment(\.dismiss) private var dismiss

    private func card(_ title: String, _ info: PosInfo, highlight: Bool) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.subheadline.weight(.semibold))
            Text(info.whereText).font(.headline).lineLimit(2)
            ProgressView(value: min(max(info.progress, 0), 1))
            Text("%\(Int((info.progress * 100).rounded()))" + (info.when == nil ? "" : " · \(relativeTime(info.when))"))
                .font(.caption).foregroundStyle(.secondary)
            if let s = info.snippet, !s.isEmpty {
                Text("“\(s)…”").font(.system(size: 14, design: .serif)).italic().foregroundStyle(.secondary)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(highlight ? Color.accentColor : Color.secondary.opacity(0.4), lineWidth: highlight ? 2 : 1))
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 14) {
                card("Bu cihaz", local, highlight: false)
                card(remote.device ?? "Diğer cihaz", remote, highlight: true)
                Spacer()
                Button { onChoice(.jump); dismiss() } label: { Text("Oraya geç").frame(maxWidth: .infinity) }
                    .buttonStyle(.borderedProminent)
                Button { onChoice(.jumpAndBookmark); dismiss() } label: { Text("Oraya geç, buraya yer imi bırak").frame(maxWidth: .infinity) }
                    .buttonStyle(.bordered)
                Button { onChoice(.stay); dismiss() } label: { Text("Burada kal").frame(maxWidth: .infinity) }
                    .buttonStyle(.bordered)
            }
            .padding()
            .navigationTitle("Farklı yerlerde kalmışsın")
            .navigationBarTitleDisplayMode(.inline)
        }
        .interactiveDismissDisabled()
    }
}

// MARK: - Hız okuma (RSVP)

enum Rsvp {
    /// Odak harfinin sırası: kelime uzadıkça sağa kayar.
    static func orp(_ w: String) -> Int {
        let n = w.count
        if n <= 1 { return 0 }
        if n <= 5 { return 1 }
        if n <= 9 { return 2 }
        if n <= 13 { return 3 }
        return 4
    }

    static func endsSentence(_ w: String) -> Bool {
        var t = Substring(w)
        while let l = t.last, "\"”’)".contains(l) { t = t.dropLast() }
        return t.last.map { ".!?…".contains($0) } ?? false
    }

    static func endsClause(_ w: String) -> Bool {
        var t = Substring(w)
        while let l = t.last, "\"”’)".contains(l) { t = t.dropLast() }
        return t.last.map { ",;:—–".contains($0) } ?? false
    }

    /// Bir kelimenin ekranda kalma süresi (sn): uzun kelime ve noktalamada bekler.
    static func delay(_ w: String, wpm: Int) -> Double {
        var f = 1.0
        if w.count > 8 { f += 0.25 }
        if w.count > 12 { f += 0.25 }
        if endsSentence(w) { f += 1.2 } else if endsClause(w) { f += 0.5 }
        return 60.0 / Double(max(wpm, 50)) * f
    }
}

/// Hız okuma: kelimeler tek tek, sabit bir "odak harfi" etrafında gösterilir.
struct RsvpView: View {
    @EnvironmentObject var settings: ReaderSettings
    var loadWords: () async -> (words: [String], start: Int)
    var nextChapter: () async -> [String]?
    var onProgress: (Double) -> Void
    var onClose: (Double) -> Void

    @State private var words: [String] = []
    @State private var i = 0
    @State private var playing = false
    @State private var loading = true
    @State private var finished = false
    @State private var runner: Task<Void, Never>?

    private func persist() { if !words.isEmpty { onProgress(Double(i) / Double(words.count)) } }

    private func play() {
        if finished { finished = false; i = 0 }
        guard !words.isEmpty else { return }
        playing = true
        runner?.cancel()
        runner = Task {
            var sinceSave = 0
            while playing && !Task.isCancelled {
                let w = words[min(i, words.count - 1)]
                try? await Task.sleep(nanoseconds: UInt64(Rsvp.delay(w, wpm: settings.rsvpWpm) * 1_000_000_000))
                if Task.isCancelled || !playing { break }
                if i + 1 >= words.count {
                    if let next = await nextChapter(), !next.isEmpty { words = next; i = 0; continue }
                    playing = false; finished = true; persist(); break
                }
                i += 1
                sinceSave += 1
                if sinceSave >= 25 { sinceSave = 0; persist() }
            }
        }
    }

    private func pause() { playing = false; runner?.cancel(); persist() }

    private func prevSentence() {
        var j = max(0, i - 2)
        while j > 0 && !Rsvp.endsSentence(words[j - 1]) { j -= 1 }
        i = j
    }

    var body: some View {
        let fg = settings.theme.textColor
        let word = words.indices.contains(i) ? words[i] : ""
        let chars = Array(word)
        let o = chars.isEmpty ? 0 : min(Rsvp.orp(word), chars.count - 1)
        let left = String(chars.prefix(o))
        let pivot = chars.isEmpty ? "" : String(chars[o])
        let right = chars.isEmpty ? "" : String(chars.suffix(from: o + 1))
        let remainingMin = words.isEmpty ? 0 : Double(words.count - i) / Double(max(settings.rsvpWpm, 1))
        ZStack {
            settings.theme.color.ignoresSafeArea()
            if loading {
                ProgressView()
            } else {
                VStack(spacing: 16) {
                    HStack {
                        Spacer()
                        Button { pause(); onClose(words.isEmpty ? 0 : Double(i) / Double(words.count)) } label: {
                            Image(systemName: "xmark").font(.title3).foregroundStyle(fg)
                        }
                        .accessibilityLabel("Hız okumadan çık")
                    }
                    Spacer()
                    HStack(spacing: 0) {
                        Text(left).frame(maxWidth: .infinity, alignment: .trailing)
                        Text(pivot).foregroundStyle(Color.red).fontWeight(.bold)
                        Text(right).frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .font(.system(size: 46, design: .serif))
                    .foregroundStyle(fg)
                    .lineLimit(1)
                    .frame(height: 90)
                    Text(contextText(word))
                        .font(.footnote).foregroundStyle(fg.opacity(0.45)).multilineTextAlignment(.center).padding(.horizontal)
                    if finished { Text("Kitabın sonu 🎉").foregroundStyle(fg) }
                    Spacer()
                    Slider(value: Binding(get: { Double(i) }, set: { i = Int($0) }),
                           in: 0...Double(max(words.count - 1, 1)),
                           onEditingChanged: { editing in if !editing { persist() } })
                    HStack(spacing: 18) {
                        Button { prevSentence() } label: { Image(systemName: "backward.end.fill") }
                        Button { i = max(0, i - 10) } label: { Image(systemName: "gobackward.10") }
                        Button { playing ? pause() : play() } label: { Image(systemName: playing ? "pause.fill" : "play.fill").font(.title) }
                            .buttonStyle(.borderedProminent)
                        Spacer().frame(width: 8)
                        Button { settings.rsvpWpm = max(100, settings.rsvpWpm - 25) } label: { Image(systemName: "minus") }
                        Text("\(settings.rsvpWpm) klm/dk").font(.subheadline.weight(.semibold)).monospacedDigit()
                        Button { settings.rsvpWpm = min(1000, settings.rsvpWpm + 25) } label: { Image(systemName: "plus") }
                    }
                    .foregroundStyle(fg)
                    Text("Bölümde ~\(remainingMin < 1 ? "<1" : String(Int(remainingMin))) dk kaldı")
                        .font(.caption).foregroundStyle(fg.opacity(0.6))
                }
                .padding()
            }
        }
        .task {
            let r = await loadWords()
            words = r.words
            i = r.start
            loading = false
        }
        .onDisappear { runner?.cancel(); playing = false }
    }

    private func contextText(_ word: String) -> String {
        guard !words.isEmpty else { return "" }
        let a = max(0, i - 12), b = min(words.count, i + 14)
        let before = words[a..<min(i, words.count)].joined(separator: " ")
        let after = i + 1 < b ? words[(i + 1)..<b].joined(separator: " ") : ""
        return "\(before)  \(word)  \(after)"
    }
}

// MARK: - Dil öğrenme: ipucuna dokununca

struct GlossTapSheet: View {
    let tap: GlossTap
    var know: () -> Void
    var addToVocab: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(tap.word).font(.title.bold())
            Text(tap.gloss).font(.title3)
            HStack {
                Button { know(); dismiss() } label: { Text("Biliyorum").frame(maxWidth: .infinity) }.buttonStyle(.borderedProminent)
                Button { addToVocab(); dismiss() } label: { Text("Deftere ekle").frame(maxWidth: .infinity) }.buttonStyle(.bordered)
            }
            Spacer()
        }
        .padding(20)
    }
}

/// Dil öğrenme modu ayarları (CEFR seviyesi, otomatik ipucu).
struct LearnSettingsSection: View {
    @EnvironmentObject var settings: ReaderSettings
    @EnvironmentObject var knownWords: KnownWordStore

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Toggle("Dil öğrenme modu", isOn: $settings.learnMode)
            Text("İpuçları ve zor kelimeler seviyene göre seçilir; bildiklerin tekrar gösterilmez.")
                .font(.footnote).foregroundStyle(.secondary)
            if settings.learnMode {
                Picker("Seviyen (CEFR)", selection: $settings.learnLevel) {
                    ForEach(["A2", "B1", "B2", "C1", "C2"], id: \.self) { Text($0).tag($0) }
                }
                .pickerStyle(.segmented)
                Toggle("Kaydırınca otomatik ipucu ekle", isOn: $settings.learnAuto)
                Text("Bilinen kelime sayın: \(knownWords.items.count)").font(.footnote).foregroundStyle(.secondary)
            }
        }
    }
}

// MARK: - Kitap kartları

/// Kitap kartları listesi: arama, tür süzgeci, spoiler korumalı görünüm, düzenleme/silme.
struct BookCardsView: View {
    let bookID: UUID
    /// Mevcut okuma konumu (spoiler koruması); ikisi de nil ise tüm kartlar gösterilir.
    var chapter: Int?
    var page: Int?
    var onUpdate: (() async -> String)?
    var focusID: UUID?
    var onJump: ((Int?, Int?) -> Void)? = nil
    @EnvironmentObject var store: BookCardStore
    @EnvironmentObject var library: LibraryStore
    @EnvironmentObject var highlights: HighlightStore
    @EnvironmentObject var journal: JournalStore
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var kind: String?
    @State private var showAll = false
    @State private var showNetwork = false
    @State private var busy = false
    @State private var message: String?
    @State private var editing: BookCard?

    private var guarded: Bool { chapter != nil || page != nil }

    private var visible: [BookCard] {
        let all = store.forBook(bookID)
        return (guarded && !showAll) ? all.filter { $0.visible(chapter: chapter, page: page) } : all
    }

    private var list: [BookCard] {
        visible.filter { c in
            (kind == nil || c.kind == kind) &&
            (query.isEmpty || c.name.localizedCaseInsensitiveContains(query) || c.summary.localizedCaseInsensitiveContains(query)
             || (c.aliases ?? []).contains { $0.localizedCaseInsensitiveContains(query) })
        }
    }

    var body: some View {
        NavigationStack {
            List {
                if let onUpdate {
                    Section {
                        Button {
                            busy = true
                            message = nil
                            Task { message = await onUpdate(); busy = false }
                        } label: {
                            if busy { HStack { ProgressView(); Text("Kartlar hazırlanıyor…") } }
                            else { Label("Okuduğum kısımdan güncelle", systemImage: "sparkles") }
                        }
                        .disabled(busy)
                        if let message { Text(message).font(.footnote).foregroundStyle(.secondary) }
                    }
                }
                Section {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack {
                            ForEach(BookCard.kinds, id: \.key) { k in
                                Button { kind = kind == k.key ? nil : k.key } label: {
                                    Text(k.title).font(.subheadline)
                                        .padding(.horizontal, 12).padding(.vertical, 6)
                                        .background(kind == k.key ? Color.accentColor.opacity(0.25) : Color.secondary.opacity(0.15), in: Capsule())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    if guarded {
                        let hidden = store.forBook(bookID).count - visible.count
                        if hidden > 0 || showAll {
                            Toggle("Henüz okumadığım kartları da göster (spoiler olabilir)", isOn: $showAll).font(.footnote)
                        }
                    }
                }
                Section("Kartlar (\(visible.count))") {
                    if list.isEmpty {
                        Text(store.forBook(bookID).isEmpty
                             ? "Henüz kart yok. “Okuduğum kısımdan güncelle” ile kişi, yer ve kavram kartları çıkar; ya da bir kelimeyi seçip “Kitap kartı” de."
                             : "Eşleşen kart yok.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                    ForEach(list) { c in
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(c.name).font(.headline)
                                Spacer()
                                Text(BookCard.kindTitle(c.kind)).font(.caption).foregroundStyle(.secondary)
                            }
                            Text(c.summary).font(.subheadline)
                            if let a = c.aliases, !a.isEmpty {
                                Text("Diğer adlar: \(a.joined(separator: ", "))").font(.caption).foregroundStyle(.secondary)
                            }
                            let cross = store.crossBookMatches(for: c, books: library.books, highlights: highlights.items, journal: journal.items)
                            if !cross.isEmpty {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text("Diğer kitaplarından bağlantılar (\(cross.count))")
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(Color.accentColor)
                                    ForEach(cross) { m in
                                        Text("• \(m.bookTitle) (\(m.sourceKind)): \(m.snippet)")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                            .lineLimit(3)
                                    }
                                }
                                .padding(8)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(Color.accentColor.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
                                .padding(.top, 2)
                            }
                            if let onJump, c.firstChapter != nil || c.firstPage != nil {
                                Button {
                                    onJump(c.firstChapter, c.firstPage)
                                    dismiss()
                                } label: {
                                    Label(
                                        c.firstChapter.map { "İlk tanıma git (Bölüm \($0 + 1))" } ?? "İlk tanıma git (Sayfa \((c.firstPage ?? 0) + 1))",
                                        systemImage: "arrow.uturn.backward.circle"
                                    )
                                    .font(.caption.weight(.medium))
                                }
                                .buttonStyle(.borderless)
                                .padding(.top, 2)
                            }
                        }
                        .padding(.vertical, 2)
                        .listRowBackground(c.id == focusID ? Color.accentColor.opacity(0.12) : nil)
                        .swipeActions {
                            Button(role: .destructive) { store.delete([c.id]) } label: { Label("Sil", systemImage: "trash") }
                            Button { editing = c } label: { Label("Düzenle", systemImage: "pencil") }.tint(.orange)
                        }
                    }
                }
            }
            .searchable(text: $query, prompt: "Kart ara")
            .navigationTitle("Kitap kartları")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { showNetwork = true } label: { Label("Bilgi ağı", systemImage: "point.3.connected.trianglepath.dotted") }
                }
                ToolbarItem(placement: .topBarTrailing) { Button("Kapat") { dismiss() } }
            }
            .sheet(item: $editing) { c in BookCardEditor(card: c).presentationDetents([.large]) }
            .sheet(isPresented: $showNetwork) {
                CrossBookNetworkSheet(concepts: store.sharedConcepts(books: library.books))
                    .presentationDetents([.medium, .large])
            }
        }
    }
}

struct CrossBookNetworkSheet: View {
    let concepts: [SharedConcept]
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Group {
                if concepts.isEmpty {
                    ContentUnavailableView(
                        "Henüz ortak kavram yok",
                        systemImage: "point.3.connected.trianglepath.dotted",
                        description: Text("Farklı kitaplarda “Kitap kartları → Güncelle” kullandıkça ortak kavramlar burada otomatik bağlanır.")
                    )
                } else {
                    List(concepts) { sc in
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text(sc.name).font(.headline)
                                Spacer()
                                Text("\(sc.mentions.count) kitap")
                                    .font(.caption.weight(.semibold))
                                    .padding(.horizontal, 8).padding(.vertical, 2)
                                    .background(Color.accentColor.opacity(0.16), in: Capsule())
                            }
                            ForEach(Array(sc.mentions.enumerated()), id: \.offset) { _, m in
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("• \(m.bookTitle)").font(.caption.weight(.semibold))
                                    if !m.summary.isEmpty {
                                        Text(m.summary).font(.caption).foregroundStyle(.secondary)
                                    }
                                }
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }
            }
            .navigationTitle("Kitaplar arası bilgi ağı")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Kapat") { dismiss() } } }
        }
    }
}

struct BookCardEditor: View {
    @State var card: BookCard
    @State private var aliasesText = ""
    @EnvironmentObject var store: BookCardStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section("Ad") { TextField("Ad", text: $card.name) }
                Section("Diğer adlar (virgülle)") { TextField("Takma adlar", text: $aliasesText) }
                Section("Tür") {
                    Picker("Tür", selection: $card.kind) {
                        ForEach(BookCard.kinds, id: \.key) { Text($0.title).tag($0.key) }
                    }
                    .pickerStyle(.segmented)
                }
                Section("Özet") { TextEditor(text: $card.summary).frame(minHeight: 140) }
            }
            .navigationTitle("Kartı düzenle")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("Vazgeç") { dismiss() } }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Kaydet") {
                        var c = card
                        c.name = c.name.trimmingCharacters(in: .whitespaces)
                        let a = aliasesText.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
                        c.aliases = a.isEmpty ? nil : a
                        if !c.name.isEmpty { store.update(c) }
                        dismiss()
                    }
                }
            }
            .onAppear { aliasesText = (card.aliases ?? []).joined(separator: ", ") }
        }
    }
}

// MARK: - Seri ve koleksiyonlar

/// Seri adı + sırası ve koleksiyonlar (elle düzenlenen raflar).
struct SeriesSheet: View {
    let bookID: UUID
    @EnvironmentObject var library: LibraryStore
    @Environment(\.dismiss) private var dismiss
    @State private var series = ""
    @State private var index = ""
    @State private var collections: [String] = []
    @State private var newCollection = ""

    var body: some View {
        NavigationStack {
            Form {
                Section("Seri") {
                    TextField("Seri adı (ör. Dune)", text: $series)
                    TextField("Serideki sırası", text: $index).keyboardType(.decimalPad)
                    let known = library.allSeries.filter { $0 != series }
                    if !known.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack { ForEach(known, id: \.self) { k in Button(k) { series = k }.buttonStyle(.bordered) } }
                        }
                    }
                }
                Section("Koleksiyonlar") {
                    HStack {
                        TextField("Yeni koleksiyon (ör. Yaz tatili)", text: $newCollection)
                        Button("Ekle") {
                            let t = newCollection.trimmingCharacters(in: .whitespaces)
                            if !t.isEmpty, !collections.contains(where: { $0.caseInsensitiveCompare(t) == .orderedSame }) { collections.append(t) }
                            newCollection = ""
                        }
                        .disabled(newCollection.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                    ForEach(collections, id: \.self) { c in
                        HStack { Label(c, systemImage: "folder"); Spacer(); Button { collections.removeAll { $0 == c } } label: { Image(systemName: "xmark.circle") }.buttonStyle(.plain) }
                    }
                    ForEach(library.allCollections.filter { !collections.contains($0) }, id: \.self) { c in
                        Button { collections.append(c) } label: { Label("+ \(c)", systemImage: "folder.badge.plus") }
                    }
                }
            }
            .navigationTitle("Seri ve koleksiyonlar")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("Vazgeç") { dismiss() } }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Kaydet") {
                        library.setSeries(bookID, series: series, index: Double(index.replacingOccurrences(of: ",", with: ".")))
                        library.setCollections(bookID, collections)
                        dismiss()
                    }
                }
            }
            .onAppear {
                guard let b = library.book(bookID) else { return }
                series = b.series ?? ""
                index = b.seriesIndex.map { $0 == $0.rounded() ? String(Int($0)) : String($0) } ?? ""
                collections = b.collections ?? []
            }
        }
    }
}
