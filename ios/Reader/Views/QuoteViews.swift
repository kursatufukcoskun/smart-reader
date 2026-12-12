import SwiftUI

// MARK: - Seçenekler

enum QuoteTemplate: String, CaseIterable, Identifiable {
    case classic, minimal, gradient, paper, night, poster
    var id: String { rawValue }
    var title: String {
        switch self {
        case .classic: return "Klasik (okuma temam)"
        case .minimal: return "Minimal"
        case .gradient: return "Gradyan"
        case .paper: return "Kâğıt"
        case .night: return "Gece"
        case .poster: return "Poster"
        }
    }
}

enum QuoteFormat: String, CaseIterable, Identifiable {
    case square, portrait, story, landscape
    var id: String { rawValue }
    var title: String {
        switch self {
        case .square: return "Kare 1:1"
        case .portrait: return "Dikey 4:5"
        case .story: return "Hikâye 9:16"
        case .landscape: return "Yatay 1.91:1"
        }
    }
    var width: CGFloat { self == .landscape ? 1200 : 1080 }
    var minHeight: CGFloat {
        switch self {
        case .square: return 1080
        case .portrait: return 1350
        case .story: return 1920
        case .landscape: return 630
        }
    }
    /// Kare dışındaki biçimlerde yükseklik sabittir ve yazı sığana kadar küçülür.
    var fixed: Bool { self != .square }
}

enum QuoteFontChoice: String, CaseIterable, Identifiable {
    case serif, sans, mono
    var id: String { rawValue }
    var title: String {
        switch self {
        case .serif: return "Serif"
        case .sans: return "Sans"
        case .mono: return "Mono"
        }
    }
    var design: Font.Design {
        switch self {
        case .serif: return .serif
        case .sans: return .default
        case .mono: return .monospaced
        }
    }
}

struct QuoteCardOptions: Equatable {
    var template: QuoteTemplate = .classic
    var format: QuoteFormat = .square
    var font: QuoteFontChoice = .serif
    var showNote = false
    var showCover = false
}

/// Paylaşılacak bir vurgu: metin, kitap, yazar, not ve (varsa) kapak.
struct QuoteItem: Identifiable {
    let id = UUID()
    var text: String
    var title: String
    var author: String
    var note: String
    var cover: UIImage?
}

// MARK: - Kart

/// Vurguyu paylaşmak için alıntı kartı: şablon, boyut, yazı tipi, not ve kapak seçenekleriyle.
struct QuoteCardView: View {
    let item: QuoteItem
    let theme: ReaderTheme
    var options = QuoteCardOptions()

    private struct Palette { var bg: Color; var bg2: Color?; var fg: Color; var accent: Color }

    private var palette: Palette {
        switch options.template {
        case .classic: return Palette(bg: theme.color, bg2: nil, fg: theme.textColor, accent: Color(hex: theme.translationHex))
        case .minimal: return Palette(bg: .white, bg2: nil, fg: Color(hex: "#111111"), accent: Color(hex: "#111111"))
        case .gradient: return Palette(bg: Color(hex: "#4F46E5"), bg2: Color(hex: "#DB2777"), fg: .white, accent: Color(hex: "#FDE68A"))
        case .paper: return Palette(bg: Color(hex: "#F3EAD7"), bg2: nil, fg: Color(hex: "#3B2F1E"), accent: Color(hex: "#8A4B08"))
        case .night: return Palette(bg: Color(hex: "#0B0D12"), bg2: nil, fg: Color(hex: "#E8E6E1"), accent: Color(hex: "#E0B65A"))
        case .poster: return Palette(bg: Color(hex: "#FFD60A"), bg2: nil, fg: Color(hex: "#111111"), accent: Color(hex: "#111111"))
        }
    }

    private var isPoster: Bool { options.template == .poster }
    private var fontSize: CGFloat {
        let base: CGFloat = item.text.count < 120 ? 62 : (item.text.count < 260 ? 52 : 42)
        return isPoster ? base + 8 : base
    }
    private var showsMark: Bool { options.template != .minimal && !isPoster }

    var body: some View {
        let p = palette
        let f = options.format
        let pad = f.width * 0.083
        ZStack(alignment: .topLeading) {
            if let b2 = p.bg2 {
                LinearGradient(colors: [p.bg, b2], startPoint: .topLeading, endPoint: .bottomTrailing)
            } else {
                p.bg
            }
            if options.template == .paper {
                Rectangle().stroke(p.accent.opacity(0.45), lineWidth: 3).padding(28)
            }
            VStack(alignment: .leading, spacing: 20) {
                if showsMark {
                    Text("“")
                        .font(.system(size: 150, weight: .bold, design: options.font.design))
                        .foregroundStyle(p.accent)
                        .frame(height: 90, alignment: .top)
                }
                quote(p)
                if options.showNote, !item.note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Text("✎ \(item.note)")
                        .font(.system(size: 32, design: options.font.design))
                        .italic()
                        .foregroundStyle(p.fg.opacity(0.75))
                        .lineLimit(4)
                }
                footer(p)
            }
            .padding(pad)
        }
        .frame(width: f.width)
        .frame(minHeight: f.minHeight, maxHeight: f.fixed ? f.minHeight : nil, alignment: .topLeading)
    }

    @ViewBuilder
    private func quote(_ p: Palette) -> some View {
        let t = Text(isPoster ? item.text.uppercased() : item.text)
            .font(.system(size: fontSize, weight: isPoster ? .heavy : .regular, design: options.font.design))
            .lineSpacing(10)
            .foregroundStyle(p.fg)
        if options.format.fixed {
            t.minimumScaleFactor(0.3).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        } else {
            t.fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 24)
        }
    }

    private func footer(_ p: Palette) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Rectangle().fill(p.accent).frame(width: 80, height: 5)
            HStack(alignment: .center, spacing: 18) {
                if options.showCover, let c = item.cover {
                    Image(uiImage: c).resizable().scaledToFit().frame(height: 110).clipShape(RoundedRectangle(cornerRadius: 4))
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text(item.title).font(.system(size: 34, weight: .bold, design: options.font.design)).foregroundStyle(p.fg).lineLimit(2)
                    if !item.author.isEmpty {
                        Text(item.author).font(.system(size: 28, design: options.font.design)).foregroundStyle(p.fg.opacity(0.7)).lineLimit(1)
                    }
                }
            }
        }
    }
}

@MainActor
enum QuoteShare {
    static func image(_ item: QuoteItem, theme: ReaderTheme, options: QuoteCardOptions) -> UIImage? {
        let r = ImageRenderer(content: QuoteCardView(item: item, theme: theme, options: options))
        r.scale = 1
        return r.uiImage
    }

    /// Eski API: varsayılan seçeneklerle.
    static func image(text: String, title: String, author: String, theme: ReaderTheme) -> UIImage? {
        image(QuoteItem(text: text, title: title, author: author, note: "", cover: nil), theme: theme, options: QuoteCardOptions())
    }

    static func item(for h: Highlight, library: LibraryStore) -> QuoteItem {
        let b = library.book(h.bookID)
        let cover = b.flatMap { Paths.cover(for: $0) }.flatMap { UIImage(contentsOfFile: $0.path) }
        return QuoteItem(text: h.text, title: h.bookTitle, author: b?.author ?? "", note: h.note, cover: cover)
    }
}

// MARK: - Seçenek sayfası

/// Alıntı kartı seçenekleri + canlı önizleme; birden çok vurgu için toplu paylaşım.
struct QuoteCardSheet: View {
    let items: [QuoteItem]
    @EnvironmentObject var settings: ReaderSettings
    @Environment(\.dismiss) private var dismiss
    @State private var options = QuoteCardOptions()
    @State private var preview: UIImage?
    @State private var all: [UIImage] = []
    @State private var rendering = false

    private func chips<T: Hashable & Identifiable>(_ title: String, _ values: [T], _ sel: Binding<T>, _ label: @escaping (T) -> String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.subheadline.weight(.semibold))
            ScrollView(.horizontal, showsIndicators: false) {
                HStack {
                    ForEach(values) { v in
                        Button { sel.wrappedValue = v } label: {
                            Text(label(v)).font(.subheadline)
                                .padding(.horizontal, 12).padding(.vertical, 6)
                                .background(sel.wrappedValue == v ? Color.accentColor.opacity(0.25) : Color.secondary.opacity(0.15), in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Group {
                        if let preview {
                            Image(uiImage: preview).resizable().scaledToFit().frame(maxHeight: 320).frame(maxWidth: .infinity)
                        } else {
                            ProgressView().frame(maxWidth: .infinity, minHeight: 200)
                        }
                    }
                    chips("Şablon", QuoteTemplate.allCases, $options.template) { $0.title }
                    chips("Boyut", QuoteFormat.allCases, $options.format) { $0.title }
                    chips("Yazı tipi", QuoteFontChoice.allCases, $options.font) { $0.title }
                    Toggle("Notumu ekle", isOn: $options.showNote)
                    Toggle("Kitap kapağını ekle", isOn: $options.showCover)
                }
                .padding()
            }
            .navigationTitle(items.count > 1 ? "Alıntı kartları (\(items.count))" : "Alıntı kartı")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("Kapat") { dismiss() } }
                ToolbarItem(placement: .topBarTrailing) {
                    if items.count > 1 {
                        ShareLink(items: all.map { Image(uiImage: $0) }, preview: { SharePreview("Alıntı kartı", image: $0) }) {
                            Label(rendering ? "Hazırlanıyor…" : "Hepsini paylaş", systemImage: "square.and.arrow.up")
                        }
                        .disabled(all.isEmpty || rendering)
                    } else if let preview {
                        ShareLink(item: Image(uiImage: preview), preview: SharePreview("Alıntı kartı", image: Image(uiImage: preview))) {
                            Label("Paylaş", systemImage: "square.and.arrow.up")
                        }
                    }
                }
            }
            .task(id: options) {
                rendering = true
                let theme = settings.theme
                preview = QuoteShare.image(items[0], theme: theme, options: options)
                all = items.compactMap { QuoteShare.image($0, theme: theme, options: options) }
                rendering = false
            }
        }
    }
}

/// Bir vurguyu görsel alıntı kartı olarak paylaşır (seçenek sayfasını açar).
struct QuoteShareButton: View {
    let highlight: Highlight
    @EnvironmentObject var library: LibraryStore
    @State private var show = false

    var body: some View {
        Button { show = true } label: { Label("Alıntı kartı…", systemImage: "square.and.arrow.up") }
            .sheet(isPresented: $show) {
                QuoteCardSheet(items: [QuoteShare.item(for: highlight, library: library)]).presentationDetents([.large])
            }
    }
}

/// Kitaplık ekranında her gün eski bir vurguyla yeniden karşılaşma kartı.
struct DailyHighlightCard: View {
    @EnvironmentObject var store: HighlightStore
    @EnvironmentObject var library: LibraryStore
    var onOpen: (Highlight) -> Void
    @State private var shift = 0
    @State private var showCard = false

    private var pool: [Highlight] {
        store.items.filter { !$0.isInsight && (30...400).contains($0.text.count) }.sorted { $0.id.uuidString < $1.id.uuidString }
    }

    private var pick: Highlight? {
        let p = pool
        guard !p.isEmpty else { return nil }
        let day = Calendar.current.ordinality(of: .day, in: .era, for: Date()) ?? 0
        return p[((day * 7 + shift) % p.count + p.count) % p.count]
    }

    var body: some View {
        if let h = pick {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Label("Günün vurgusu", systemImage: "quote.opening").font(.footnote.weight(.semibold)).foregroundStyle(.secondary)
                    Spacer()
                    Button { withAnimation { shift += 1 } } label: { Image(systemName: "shuffle") }
                        .accessibilityLabel("Başka bir vurgu")
                }
                Text(h.text.replacingOccurrences(of: "\n", with: " "))
                    .font(.system(size: 18, design: .serif))
                    .lineLimit(6)
                if !h.note.isEmpty {
                    Text("📝 \(h.note)").font(.subheadline).foregroundStyle(.secondary).lineLimit(2)
                }
                Text(h.bookTitle).font(.caption).foregroundStyle(.secondary)
                HStack(spacing: 18) {
                    Button { onOpen(h) } label: { Label("Kitapta aç", systemImage: "book") }
                    Button { showCard = true } label: { Label("Alıntı kartı", systemImage: "square.and.arrow.up") }
                }
                .font(.subheadline)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 16))
            .sheet(isPresented: $showCard) {
                QuoteCardSheet(items: [QuoteShare.item(for: h, library: library)]).presentationDetents([.large])
            }
        }
    }
}
