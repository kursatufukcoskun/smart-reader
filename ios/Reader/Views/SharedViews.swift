import SwiftUI
import WebKit

// MARK: - AI panel

struct AIPanelView: View {
    @ObservedObject var ai: AIAssistant
    @EnvironmentObject var vocab: VocabStore
    @State private var followUpInput = ""
    @FocusState private var inputFocused: Bool

    private static let quickPrompts = [
        "Daha basit anlat",
        "Başka örnekle göster",
        "Kodla göster"
    ]

    private var copyableText: String {
        guard !ai.followUps.isEmpty else { return ai.text }
        var parts = [ai.text]
        for m in ai.followUps where !m.text.isEmpty {
            parts.append((m.isUser ? "Soru: " : "Yanıt: ") + m.text)
        }
        return parts.joined(separator: "\n\n---\n\n")
    }

    private func sendFollowUp(_ q: String? = nil) {
        let raw = q ?? followUpInput
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !ai.isStreaming else { return }
        if q == nil { followUpInput = "" }
        inputFocused = false
        ai.askFollowUp(trimmed)
    }

    var body: some View {
        VStack(spacing: 0) {
            // Hafif üst çubuk (NavigationStack yok — iPadOS sheet detent geçişinde safe-area döngüsünü önler)
            HStack(spacing: 12) {
                Button("Kapat") { ai.isPresented = false }
                    .font(.body)
                Spacer(minLength: 4)
                Text(ai.title)
                    .font(.headline)
                    .lineLimit(1)
                    .truncationMode(.tail)
                Spacer(minLength: 4)
                HStack(spacing: 10) {
                    if ai.isStreaming {
                        ProgressView()
                            .controlSize(.small)
                    }
                    Button {
                        UIPasteboard.general.string = copyableText
                    } label: {
                        Image(systemName: "doc.on.doc")
                    }
                    .disabled(ai.text.isEmpty)
                    .accessibilityLabel("Kopyala")
                }
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 12)

            Divider()

            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        if let err = ai.error, ai.followUps.isEmpty {
                            Label(err, systemImage: "exclamationmark.triangle.fill")
                                .foregroundStyle(.red)
                            Button("Tekrar dene") { ai.retry() }
                                .buttonStyle(.borderedProminent)
                        }
                        if ai.text.isEmpty && ai.isStreaming && ai.error == nil {
                            HStack(spacing: 8) {
                                ProgressView()
                                Text("Yapay zekâ düşünüyor…").foregroundStyle(.secondary)
                            }
                        }
                        if !ai.text.isEmpty {
                            RichMarkdownView(text: ai.text, fontSize: 17)
                        }
                        if let draft = ai.vocabDraft, !ai.isStreaming, !ai.text.isEmpty, ai.error == nil {
                            let saved = vocab.contains(draft)
                            HStack(spacing: 14) {
                                Button {
                                    vocab.add(draft, explanation: ai.text)
                                } label: {
                                    Label(saved ? "Defterde (güncelle)" : "Deftere ekle",
                                          systemImage: saved ? "checkmark.circle.fill" : "plus.circle.fill")
                                }
                                .buttonStyle(.borderedProminent)
                                .tint(saved ? .green : .accentColor)
                                PronounceButton(text: draft.word, context: draft.paragraph).font(.title2)
                            }
                        }

                        if !ai.followUps.isEmpty {
                            Divider().padding(.vertical, 4)
                            ForEach(ai.followUps) { msg in
                                if msg.isUser {
                                    HStack {
                                        Spacer(minLength: 36)
                                        Text(msg.text)
                                            .font(.system(size: 15))
                                            .padding(.horizontal, 13)
                                            .padding(.vertical, 9)
                                            .background(Color.accentColor.opacity(0.16), in: RoundedRectangle(cornerRadius: 14))
                                            .textSelection(.enabled)
                                    }
                                } else {
                                    VStack(alignment: .leading, spacing: 6) {
                                        if msg.text.isEmpty && ai.isStreaming {
                                            HStack(spacing: 8) {
                                                ProgressView().controlSize(.small)
                                                Text("Yanıtlanıyor…").font(.subheadline).foregroundStyle(.secondary)
                                            }
                                        } else {
                                            RichMarkdownView(text: msg.text, fontSize: 16)
                                        }
                                    }
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(12)
                                    .background(Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
                                }
                            }
                            if let err = ai.error {
                                Label(err, systemImage: "exclamationmark.triangle.fill")
                                    .font(.subheadline)
                                    .foregroundStyle(.red)
                            }
                        }

                        Color.clear.frame(height: 1).id("ai_panel_bottom")
                    }
                    .padding(20)
                }
                .onChange(of: ai.followUps.count) { _ in
                    withAnimation(.easeOut(duration: 0.2)) {
                        proxy.scrollTo("ai_panel_bottom", anchor: .bottom)
                    }
                }
            }

            if ai.canFollowUp || !ai.followUps.isEmpty {
                Divider()
                VStack(spacing: 8) {
                    if ai.followUps.isEmpty && !ai.isStreaming {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(Self.quickPrompts, id: \.self) { prompt in
                                    Button(prompt) { sendFollowUp(prompt) }
                                        .font(.caption.weight(.medium))
                                        .padding(.horizontal, 11)
                                        .padding(.vertical, 6)
                                        .background(Color.secondary.opacity(0.12), in: Capsule())
                                        .buttonStyle(.plain)
                                }
                            }
                            .padding(.horizontal, 16)
                        }
                    }

                    HStack(spacing: 10) {
                        TextField("Takip sorusu sor…", text: $followUpInput, axis: .vertical)
                            .lineLimit(1...4)
                            .textFieldStyle(.plain)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(Color.secondary.opacity(0.12), in: RoundedRectangle(cornerRadius: 18))
                            .focused($inputFocused)
                            .submitLabel(.send)
                            .onSubmit { sendFollowUp() }

                        Button {
                            sendFollowUp()
                        } label: {
                            Image(systemName: "arrow.up.circle.fill")
                                .font(.system(size: 28))
                        }
                        .disabled(followUpInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || ai.isStreaming)
                        .accessibilityLabel("Gönder")
                    }
                    .padding(.horizontal, 16)
                }
                .padding(.vertical, 10)
            }
        }
    }
}

private struct AISheet: ViewModifier {
    @ObservedObject var ai: AIAssistant
    func body(content: Content) -> some View {
        content.sheet(isPresented: $ai.isPresented) {
            AIPanelView(ai: ai)
                .statusBarHidden(false)
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
    }
}

extension View {
    func aiSheet(_ ai: AIAssistant) -> some View { modifier(AISheet(ai: ai)) }
}

// MARK: - Seçim çubuğu

struct SelectionBar: View {
    var range: () -> Void
    var rangeActive = false
    var xray: () -> Void
    var dictionary: () -> Void
    var explain: () -> Void
    var translate: () -> Void
    var highlight: () -> Void
    var note: () -> Void
    var grammar: () -> Void
    /// Kitap kartı oluştur / "biliyorum" (dil öğrenme modunda) / "örnekle izle"; verilmezse düğme gösterilmez.
    var card: (() -> Void)? = nil
    var known: (() -> Void)? = nil
    var trace: (() -> Void)? = nil

    var body: some View {
        HStack(spacing: 0) {
            Button(action: dictionary) {
                Image(systemName: "character.book.closed").padding(.horizontal, 16).padding(.vertical, 12)
            }
            .accessibilityLabel("Sözlük")
            Divider().frame(height: 24)
            Button(action: xray) {
                Image(systemName: "person.text.rectangle").padding(.horizontal, 16).padding(.vertical, 12)
            }
            .accessibilityLabel("Kim/Ne bu?")
            Divider().frame(height: 24)
            Button(action: explain) {
                Label("Açıkla", systemImage: "text.magnifyingglass")
                    .padding(.horizontal, 18).padding(.vertical, 12)
            }
            Divider().frame(height: 24)
            Button(action: translate) {
                Label("Paragrafı Çevir", systemImage: "character.bubble")
                    .padding(.horizontal, 18).padding(.vertical, 12)
            }
            Divider().frame(height: 24)
            Button(action: highlight) {
                Image(systemName: "highlighter").padding(.horizontal, 16).padding(.vertical, 12)
            }
            Divider().frame(height: 24)
            Button(action: range) {
                Image(systemName: rangeActive ? "flag.checkered" : "flag").padding(.horizontal, 16).padding(.vertical, 12)
            }
            .accessibilityLabel(rangeActive ? "Burada bitir" : "Buradan başla")
            Divider().frame(height: 24)
            Button(action: note) {
                Image(systemName: "note.text.badge.plus").padding(.horizontal, 16).padding(.vertical, 12)
            }
            Divider().frame(height: 24)
            Button(action: grammar) {
                Image(systemName: "text.badge.checkmark").padding(.horizontal, 16).padding(.vertical, 12)
            }
            if let trace {
                Divider().frame(height: 24)
                Button(action: trace) {
                    Label("İzle", systemImage: "point.topleft.down.to.point.bottomright.curvepath")
                        .padding(.horizontal, 14).padding(.vertical, 12)
                }
            }
            if let card {
                Divider().frame(height: 24)
                Button(action: card) {
                    Image(systemName: "rectangle.stack.person.crop").padding(.horizontal, 16).padding(.vertical, 12)
                }
                .accessibilityLabel("Kitap kartı")
            }
            if let known {
                Divider().frame(height: 24)
                Button(action: known) {
                    Label("Biliyorum", systemImage: "checkmark.circle").padding(.horizontal, 14).padding(.vertical, 12)
                }
            }
        }
        .font(.system(size: 16, weight: .medium))
        .background(.regularMaterial, in: Capsule())
        .shadow(color: .black.opacity(0.18), radius: 8, y: 3)
    }
}

// MARK: - Tema paneli

struct ThemePanel: View {
    @EnvironmentObject var settings: ReaderSettings
    var showsTextControls = true
    @State private var showSaveProfile = false
    @State private var newProfileName = ""

    private var systemIsDark: Bool { SystemAppearance.isDark }

    private func lightHaptic() {
        #if !targetEnvironment(macCatalyst)
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        #endif
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            // Okuma profilleri
            VStack(alignment: .leading, spacing: 8) {
                Text("Okuma profilleri").font(.caption).foregroundStyle(.secondary)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(settings.allProfiles) { p in
                            let selected = settings.activeProfile == p.id
                            HStack(spacing: 4) {
                                Button {
                                    settings.applyProfile(p)
                                    lightHaptic()
                                } label: {
                                    Text(p.name).font(.caption.weight(selected ? .semibold : .regular))
                                }
                                .buttonStyle(.plain)
                                if !p.builtIn {
                                    Button {
                                        settings.deleteProfile(p.id)
                                    } label: {
                                        Image(systemName: "xmark.circle.fill").font(.caption2).foregroundStyle(.secondary)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(selected ? Color.accentColor.opacity(0.18) : Color.secondary.opacity(0.12), in: Capsule())
                            .overlay(Capsule().stroke(selected ? Color.accentColor : Color.clear, lineWidth: 1))
                        }
                        Button {
                            showSaveProfile = true
                        } label: {
                            Label("Kaydet…", systemImage: "plus")
                                .font(.caption)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(Color.secondary.opacity(0.12), in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .alert("Profil olarak kaydet", isPresented: $showSaveProfile) {
                TextField("Örn. Akşam roman", text: $newProfileName)
                Button("Vazgeç", role: .cancel) { newProfileName = "" }
                Button("Kaydet") {
                    settings.saveCurrentAsProfile(name: newProfileName)
                    newProfileName = ""
                    lightHaptic()
                }
            }

            Toggle("Sistem görünümüyle eşle", isOn: Binding(
                get: { settings.followSystem },
                set: { settings.setFollowSystem($0, systemDark: systemIsDark) }))
            if settings.followSystem {
                Text("Şu an \(systemIsDark ? "koyu" : "açık") görünüm: seçtiğin tema bu görünüm için kaydedilir; görünüm değişince diğeri otomatik gelir.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(ReaderTheme.allCases) { t in
                        Button {
                            settings.chooseTheme(t)
                            lightHaptic()
                        } label: {
                            VStack(spacing: 6) {
                                Circle()
                                    .fill(t.color)
                                    .overlay(Circle().stroke(settings.theme == t ? Color.accentColor : .gray.opacity(0.4), lineWidth: settings.theme == t ? 3 : 1))
                                    .overlay(Text("Aa").font(.system(size: 15, weight: .semibold)).foregroundStyle(t.textColor))
                                    .frame(width: 46, height: 46)
                                Text(t.title).font(.caption).foregroundStyle(.primary)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.vertical, 2)
            }
            HStack {
                Image(systemName: "sun.max")
                Slider(value: $settings.warmth, in: 0...1)
                Image(systemName: "flame.fill").foregroundStyle(.orange)
            }
            if showsTextControls {
                Toggle("Kağıt dokusu (hafif gren)", isOn: $settings.paperTexture)
            }
            Toggle("İlerlemeyi gizle (sakin mod)", isOn: $settings.hideProgress)
            #if !targetEnvironment(macCatalyst)
            Toggle("Sol kenardan parlaklık ayarı", isOn: $settings.edgeBrightness)
            #endif
            Divider()
            VStack(alignment: .leading, spacing: 10) {
                Picker("Çeviri düzeni", selection: $settings.translationLayout) {
                    ForEach(TranslationLayout.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                Text("Altında/yan yana: orijinalin yanında görünür. Yerine: orijinal gizlenir, çeviri ikonuna dokununca orijinali görürsün (dar ekranda daha rahat).")
                    .font(.caption).foregroundStyle(.secondary)
                Picker("Kolon", selection: $settings.columns) {
                    ForEach(ColumnMode.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                Text(settings.columns == .double
                     ? "EPUB'da \"Sayfa sayfa\" modunda iki sütun yan yana; PDF'te iki sayfa yan yana görünür."
                     : "Tek sütun / tek sayfa.")
                    .font(.caption).foregroundStyle(.secondary)
                Picker("Okuma modu", selection: $settings.readingMode) {
                    ForEach(ReadingMode.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                if settings.readingMode == .scroll {
                    Toggle("Kenara dokununca sayfa atla", isOn: $settings.edgeTap)
                } else {
                    Text("Sağ/sol kenara dokunun veya yana kaydırın.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Toggle("Okurken ekranı açık tut", isOn: $settings.keepAwake)
            }
            if !showsTextControls {
                Toggle("Kenar boşluklarını kırp", isOn: $settings.cropMargins)
            }
            if showsTextControls {
                Divider()
                Picker("Yazı tipi", selection: $settings.font) {
                    ForEach(ReaderFont.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.menu)

                HStack {
                    Image(systemName: "textformat.size.smaller")
                    Slider(value: $settings.fontScale, in: 0.7...2.0, step: 0.05)
                    Image(systemName: "textformat.size.larger")
                }
                HStack {
                    Image(systemName: "text.justify.leading")
                    Slider(value: $settings.lineHeight, in: 1.2...2.2, step: 0.05)
                    Image(systemName: "text.justify")
                }
                HStack {
                    Image(systemName: "arrow.left.and.right.square")
                    Slider(value: $settings.margin, in: 2...22, step: 1)
                    Image(systemName: "arrow.left.and.right.square.fill")
                }
                VStack(alignment: .leading, spacing: 2) {
                    HStack { Text("Yazı kalınlığı").font(.caption).foregroundStyle(.secondary); Spacer(); Text("\(settings.fontWeight)").font(.caption).foregroundStyle(.secondary) }
                    Slider(value: Binding(get: { Double(settings.fontWeight) }, set: { settings.fontWeight = Int(($0 / 50).rounded()) * 50 }), in: 300...700, step: 50)
                }
                VStack(alignment: .leading, spacing: 2) {
                    HStack {
                        Text("Satır genişliği (kaydırma)").font(.caption).foregroundStyle(.secondary)
                        Spacer()
                        Text(settings.maxWidthCh == 0 ? "Tam ekran" : "\(settings.maxWidthCh) karakter").font(.caption).foregroundStyle(.secondary)
                    }
                    Slider(value: Binding(get: { Double(settings.maxWidthCh) }, set: { settings.maxWidthCh = $0 < 40 ? 0 : Int($0.rounded()) }), in: 0...85, step: 1)
                }
                VStack(alignment: .leading, spacing: 2) {
                    HStack { Text("Paragraf aralığı").font(.caption).foregroundStyle(.secondary); Spacer(); Text(String(format: "%.1f em", settings.paragraphSpacing)).font(.caption).foregroundStyle(.secondary) }
                    Slider(value: $settings.paragraphSpacing, in: 0...2.0, step: 0.1)
                }
                VStack(alignment: .leading, spacing: 2) {
                    HStack {
                        Text("İlk satır girintisi").font(.caption).foregroundStyle(.secondary)
                        Spacer()
                        Text(settings.paragraphIndent < 0.01 ? "Kapalı" : String(format: "%.2f em", settings.paragraphIndent)).font(.caption).foregroundStyle(.secondary)
                    }
                    Slider(value: $settings.paragraphIndent, in: 0...2.5, step: 0.25)
                }
                VStack(alignment: .leading, spacing: 2) {
                    HStack {
                        Text("Harf aralığı").font(.caption).foregroundStyle(.secondary)
                        Spacer()
                        Text(abs(settings.letterSpacing) < 0.001 ? "Normal" : String(format: "%.2f em", settings.letterSpacing)).font(.caption).foregroundStyle(.secondary)
                    }
                    Slider(value: $settings.letterSpacing, in: -0.02...0.12, step: 0.01)
                }
                Toggle("Biyonik okuma (kelime başları kalın)", isOn: $settings.bionic)
                Toggle("Satır odaklayıcı (şerit dışını karart)", isOn: $settings.readingRuler)
                Toggle("Paragraf odaklama (okunan dışını soldur)", isOn: $settings.paragraphFocus)
                Picker("İpucu yoğunluğu", selection: $settings.glossLevel) {
                    ForEach(GlossLevel.allCases) { Text("Kelime ipucu: \($0.title)").tag($0) }
                }
                .pickerStyle(.menu)
                Picker("Hizalama", selection: $settings.textAlign) {
                    ForEach(TextAlignMode.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                Picker("Tireleme", selection: $settings.hyphenation) {
                    ForEach(HyphenMode.allCases) { Text("Tireleme: \($0.title)").tag($0) }
                }
                .pickerStyle(.menu)
                Divider()
                LearnSettingsSection()
            }
        }
        .padding(20)
        .frame(width: 340)
    }
}

// MARK: - Göz konforu: e-ink gri tonlama + sıcak ışık filtresi

private struct ReaderChrome: ViewModifier {
    @EnvironmentObject var settings: ReaderSettings
    @State private var brightnessHUD: CGFloat? = nil
    @State private var dragStartBrightness: CGFloat? = nil
    @State private var hideTask: Task<Void, Never>? = nil

    func body(content: Content) -> some View {
        content
            .grayscale(settings.theme.isEink ? 1 : 0)
            .overlay(alignment: .leading) {
                #if !targetEnvironment(macCatalyst)
                if settings.edgeBrightness {
                    GeometryReader { geo in
                        Color.clear
                            .contentShape(Rectangle())
                            .frame(width: 24)
                            .gesture(
                                DragGesture(minimumDistance: 8)
                                    .onChanged { v in
                                        let start = dragStartBrightness ?? UIScreen.main.brightness
                                        if dragStartBrightness == nil { dragStartBrightness = start }
                                        let delta = -v.translation.height / max(geo.size.height * 0.7, 260)
                                        let next = min(1.0, max(0.02, start + delta))
                                        UIScreen.main.brightness = next
                                        brightnessHUD = next
                                        hideTask?.cancel()
                                    }
                                    .onEnded { _ in
                                        dragStartBrightness = nil
                                        hideTask?.cancel()
                                        hideTask = Task { @MainActor in
                                            try? await Task.sleep(nanoseconds: 900_000_000)
                                            withAnimation(.easeOut(duration: 0.2)) { brightnessHUD = nil }
                                        }
                                    }
                            )
                    }
                    .frame(width: 24)
                }
                #endif
            }
            .overlay(alignment: .leading) {
                if let b = brightnessHUD {
                    HStack(spacing: 6) {
                        Image(systemName: "sun.max.fill").font(.caption)
                        Text("\(Int((b * 100).rounded()))%").font(.caption.monospacedDigit().weight(.semibold))
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(.regularMaterial, in: Capsule())
                    .shadow(color: .black.opacity(0.16), radius: 6, y: 2)
                    .padding(.leading, 32)
                    .transition(.opacity)
                    .allowsHitTesting(false)
                }
            }
            .overlay {
                if settings.warmth > 0 {
                    Color(red: 1.0, green: 0.62, blue: 0.25)
                        .opacity(0.08 + settings.warmth * 0.30)
                        .blendMode(.multiply)
                        .ignoresSafeArea()
                        .allowsHitTesting(false)
                }
            }
    }
}

extension View {
    func readerChrome() -> some View { modifier(ReaderChrome()) }
}

// MARK: - Sayfa modunda "soldan sağa kaydırınca kitaptan çık" hareketini kapatır

struct SwipeBackGuard: UIViewControllerRepresentable {
    var disabled: Bool

    func makeUIViewController(context: Context) -> Holder { Holder() }
    func updateUIViewController(_ vc: Holder, context: Context) {
        vc.disabled = disabled
        vc.apply()
    }

    final class Holder: UIViewController {
        var disabled = false

        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            apply()
        }
        override func viewWillDisappear(_ animated: Bool) {
            super.viewWillDisappear(animated)
            setEnabled(true)   // kitaplığa dönünce normal hale getir
        }
        func apply() { setEnabled(!disabled) }

        private func setEnabled(_ on: Bool) {
            guard let nav = navigationController else { return }
            nav.interactivePopGestureRecognizer?.isEnabled = on
            if #available(iOS 26.0, *) { nav.interactiveContentPopGestureRecognizer?.isEnabled = on }
        }
    }
}

// MARK: - WKWebView sarmalayıcı

struct WebViewHost: UIViewRepresentable {
    let webView: WKWebView
    func makeUIView(context: Context) -> WKWebView { webView }
    func updateUIView(_ uiView: WKWebView, context: Context) {}
}

/// Zayıf referanslı script handler (WKUserContentController güçlü tutar).
final class WeakScriptHandler: NSObject, WKScriptMessageHandler {
    weak var target: WKScriptMessageHandler?
    init(_ target: WKScriptMessageHandler) { self.target = target }
    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        target?.userContentController(userContentController, didReceive: message)
    }
}

func jsString(_ s: String) -> String {
    guard let data = try? JSONEncoder().encode(s), let str = String(data: data, encoding: .utf8) else { return "\"\"" }
    return str
}


/// Başka cihazda daha yeni bir konum varsa çıkan soru.
struct RemoteProgressBar: View {
    var label: String
    var accept: () -> Void
    var keep: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 1) {
                Text("Diğer cihazda kaldığın yer").font(.subheadline.weight(.semibold))
                Text(label).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            Button(action: keep) {
                Text("Burada kal")
                    .font(.subheadline.weight(.medium))
                    .padding(.horizontal, 12).padding(.vertical, 8)
                    .background(Color.secondary.opacity(0.18), in: Capsule())
            }
            Button(action: accept) {
                Text("Oraya geç")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14).padding(.vertical, 8)
                    .background(Color.accentColor, in: Capsule())
            }
        }
        .buttonStyle(.plain)
        .padding(.leading, 18).padding(.trailing, 10).padding(.vertical, 8)
        .background(.regularMaterial, in: Capsule())
        .shadow(color: .black.opacity(0.18), radius: 8, y: 3)
    }
}

/// Başka bir yere atlayınca çıkan soru: kalıcı mı, geçici mi?
struct JumpBar: View {
    /// Dönülecek yerin etiketi ("Bölüm 3", "Sayfa 12")
    var from: String
    var keep: () -> Void
    var back: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "line.3.horizontal")
                .font(.caption.weight(.bold))
                .foregroundStyle(.tertiary)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text("Buraya atladın").font(.subheadline.weight(.semibold))
                Text("Kalıcı olsun mu?").font(.caption).foregroundStyle(.secondary)
            }
            Button(action: back) {
                Label("Geri dön", systemImage: "arrow.uturn.backward")
                    .font(.subheadline.weight(.medium))
                    .padding(.horizontal, 12).padding(.vertical, 8)
                    .background(Color.secondary.opacity(0.18), in: Capsule())
            }
            .accessibilityHint(from)
            Button(action: keep) {
                Text("Burada kal")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14).padding(.vertical, 8)
                    .background(Color.accentColor, in: Capsule())
            }
        }
        .buttonStyle(.plain)
        .padding(.leading, 14).padding(.trailing, 10).padding(.vertical, 8)
        .background(.regularMaterial, in: Capsule())
        .shadow(color: .black.opacity(0.18), radius: 8, y: 3)
    }
}

/// Sürüklenebilir "Buraya atladın" çubuğu: yazıyı kapatıyorsa tutup başka yere bırakılır, yeri hatırlanır.
/// Uzun basınca "Konumu sıfırla" çıkar.
struct DraggableJumpBar: View {
    var from: String
    var keep: () -> Void
    var back: () -> Void
    /// Çubuğun varsayılan (alt orta) konumunun alt boşluğu
    var bottomPadding: CGFloat

    @AppStorage("jumpBarX") private var savedX: Double = 0
    @AppStorage("jumpBarY") private var savedY: Double = 0
    @GestureState private var drag: CGSize = .zero
    @State private var size = CGSize(width: 330, height: 52)

    private static var windowSize: CGSize {
        UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            .first?.keyWindow?.bounds.size ?? UIScreen.main.bounds.size
    }

    /// Çubuk pencerenin dışına çıkmasın (Mac'te pencere küçülse de erişilebilir kalır).
    private func clamp(_ x: Double, _ y: Double) -> CGSize {
        let win = Self.windowSize
        let maxX = max(0, (win.width - size.width) / 2 - 8)
        let minY = -max(0, win.height - bottomPadding - size.height - 60)
        let maxY = max(0, bottomPadding - 8)
        return CGSize(width: min(max(x, -maxX), maxX), height: min(max(y, minY), maxY))
    }

    var body: some View {
        let off = clamp(savedX + drag.width, savedY + drag.height)
        JumpBar(from: from, keep: keep, back: back)
            .background(GeometryReader { g in
                Color.clear
                    .onAppear { size = g.size }
                    .onChange(of: g.size) { _, s in size = s }
            })
            .padding(.bottom, bottomPadding)
            .offset(off)
            .gesture(
                DragGesture(minimumDistance: 6)
                    .updating($drag) { v, state, _ in state = v.translation }
                    .onEnded { v in
                        let c = clamp(savedX + v.translation.width, savedY + v.translation.height)
                        savedX = c.width
                        savedY = c.height
                    })
            .contextMenu {
                Button { savedX = 0; savedY = 0 } label: { Label("Konumu sıfırla", systemImage: "arrow.counterclockwise") }
            }
    }
}


/// Sistemin açık/koyu görünümü (okuyucudaki `preferredColorScheme` geçersiz kılmasından etkilenmez: ekran düzeyinde okunur).
enum SystemAppearance {
    static var isDark: Bool {
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        return (scene?.screen.traitCollection.userInterfaceStyle ?? UITraitCollection.current.userInterfaceStyle) == .dark
    }
}


/// Okuyucu açıkken ekranın kendiliğinden kapanmasını engeller (ayardan kapatılabilir; sesli okurken ekran kapanabilir).
struct KeepScreenAwake: ViewModifier {
    @EnvironmentObject var settings: ReaderSettings
    @ObservedObject var speech: SpeechController

    private func apply() {
        UIApplication.shared.isIdleTimerDisabled = settings.keepAwake && !speech.isActive
    }

    func body(content: Content) -> some View {
        content
            .onAppear { apply() }
            .onChange(of: settings.keepAwake) { _, _ in apply() }
            .onChange(of: speech.isActive) { _, _ in apply() }
            .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
    }
}

extension View {
    func keepScreenAwake(speech: SpeechController) -> some View { modifier(KeepScreenAwake(speech: speech)) }
}


/// Kitaba uzun aradan sonra dönünce çıkan "son kaldığın yeri hatırlat" önerisi.
struct ResumeBar: View {
    var days: Int
    var ask: () -> Void
    var dismiss: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 1) {
                Text("\(days) gün aradan sonra döndün").font(.subheadline.weight(.semibold))
                Text("Kaldığın yeri 3 cümleyle hatırlatayım mı?").font(.caption).foregroundStyle(.secondary)
            }
            Button(action: ask) {
                Text("Hatırlat")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14).padding(.vertical, 8)
                    .background(Color.accentColor, in: Capsule())
            }
            Button(action: dismiss) {
                Image(systemName: "xmark.circle.fill").font(.system(size: 20)).foregroundStyle(.secondary)
            }
            .accessibilityLabel("Kapat")
        }
        .buttonStyle(.plain)
        .padding(.leading, 18).padding(.trailing, 10).padding(.vertical, 8)
        .background(.regularMaterial, in: Capsule())
        .shadow(color: .black.opacity(0.18), radius: 8, y: 3)
    }
}


/// Okuyucu içeriğinin yok sayacağı güvenli alan kenarları. Mac'te (Catalyst) üst kenar yok sayılmaz:
/// sistemin başlık çubuğu (kapat/küçült/büyüt düğmeleri) içeriğin altında kalmasın diye içerik onun altından başlar.
let readerContentIgnoredEdges: Edge.Set = {
    #if targetEnvironment(macCatalyst)
    return [.bottom, .horizontal]
    #else
    return .all
    #endif
}()


/// Sayfalar arası işaretleme başladığında çıkan bilgi çubuğu.
struct RangeAnchorBar: View {
    var preview: String
    var cancel: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "flag.fill").foregroundStyle(.orange)
            VStack(alignment: .leading, spacing: 1) {
                Text("Başlangıç işaretlendi").font(.subheadline.weight(.semibold))
                Text("“\(preview)…” · Sayfayı çevir, bitireceğin yeri seçip “Burada bitir” de")
                    .font(.caption).foregroundStyle(.secondary).lineLimit(2)
            }
            Button("İptal", action: cancel).font(.subheadline.weight(.medium))
        }
        .buttonStyle(.plain)
        .padding(.leading, 18).padding(.trailing, 14).padding(.vertical, 8)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 22))
        .shadow(color: .black.opacity(0.18), radius: 8, y: 3)
        .padding(.horizontal, 16)
    }
}
