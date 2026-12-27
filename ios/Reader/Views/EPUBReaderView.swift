import SwiftUI

/// EPUB'u arka planda açıp okuyucu modelini hazırlar.
struct EPUBLoader: View {
    let book: Book
    @EnvironmentObject var library: LibraryStore
    @EnvironmentObject var settings: ReaderSettings
    @EnvironmentObject var highlights: HighlightStore
    @EnvironmentObject var tracker: ReadingTracker
    @EnvironmentObject var bookmarks: BookmarkStore
    @EnvironmentObject var knownWords: KnownWordStore
    @EnvironmentObject var encounters: EncounterStore
    @EnvironmentObject var bookCards: BookCardStore
    @EnvironmentObject var focus: FocusController
    @EnvironmentObject var vocab: VocabStore
    @State private var model: EPUBReaderModel?
    @State private var error: String?

    var body: some View {
        Group {
            if let model {
                EPUBReaderView(model: model)
            } else if let error {
                ContentUnavailableView("Kitap açılamadı", systemImage: "exclamationmark.triangle", description: Text(error))
            } else {
                ProgressView("Kitap açılıyor…")
            }
        }
        .task {
            guard model == nil else { return }
            do {
                let root = Paths.epubRoot(for: book)
                let pkg = try await Task.detached { try EPUBPackage.load(from: root) }.value
                let m = EPUBReaderModel(book: book, package: pkg, settings: settings, library: library, highlights: highlights, bookmarks: bookmarks, tracker: tracker)
                m.knownWords = knownWords
                m.bookCards = bookCards
                m.focus = focus
                m.vocab = vocab
                m.encounters = encounters
                if let h = highlights.pendingJump, h.bookID == book.id {
                    highlights.pendingJump = nil
                    m.jumpAfterOpen(h)
                }
                model = m
            } catch {
                self.error = error.localizedDescription
            }
        }
    }
}

struct EPUBReaderView: View {
    @ObservedObject var model: EPUBReaderModel
    @EnvironmentObject var settings: ReaderSettings
    @State private var showTOC = false
    @EnvironmentObject var bookmarkStore: BookmarkStore
    @EnvironmentObject var vocab: VocabStore
    @EnvironmentObject var bookCardStore: BookCardStore
    @EnvironmentObject var focus: FocusController
    @State private var showConflict = false
    @State private var conflictFor: Date?
    @State private var showSearch = false
    @State private var showWrapUp = false
    @State private var showJournal = false
    @State private var splitRefOpen = false
    @State private var splitRefChapter = 0
    @State private var splitRefText = ""
    @State private var showTheme = false
    @State private var showChat = false
    @State private var tocTab = 0
    @State private var barMode = 0
    /// Tam ekran okuma: araç çubukları varsayılan olarak gizli, ortaya dokununca açılır
    @State private var chrome = false
    @EnvironmentObject var tracker: ReadingTracker

    /// Herhangi bir alt/modal sheet açık mı?
    private var hasActiveSheet: Bool {
        model.ai.isPresented || showTOC || showChat || showSearch || showJournal || showWrapUp
            || showConflict || model.cardsOpen || model.study != nil || model.hardWords != nil
            || model.editing != nil || model.dictionaryTerm != nil || model.footnote != nil
            || model.glossTap != nil || model.vocabHit != nil
    }

    /// iPadOS'ta durum çubuğunu gizlemek, sheet `.large` konumuna büyütülünce UIKit'te
    /// `_updatePresentedViewControllerStatusBarAppearanceIfNeeded` sonsuz layout döngüsüne (0x8BADF00D) yol açar.
    private var hideStatusBar: Bool {
        UIDevice.current.userInterfaceIdiom != .pad && !chrome && !hasActiveSheet
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            settings.theme.color.ignoresSafeArea()
            WebViewHost(webView: model.webView)
                .ignoresSafeArea(edges: readerContentIgnoredEdges)
            if splitRefOpen {
                splitRefOverlay
            }
            if chrome {
                bottomBar
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            } else if settings.hideProgress || focus.phase == .focus {
                GeometryReader { g in
                    ZStack(alignment: .leading) {
                        Rectangle().fill(settings.theme.textColor.opacity(0.06))
                        Rectangle()
                            .fill(settings.theme.textColor.opacity(0.26))
                            .frame(width: g.size.width * max(0, min(1, model.book.progress)))
                    }
                }
                .frame(height: 2.5)
                .ignoresSafeArea(edges: .bottom)
                .allowsHitTesting(false)
            }
        }
        .toolbar(chrome ? .visible : .hidden, for: .navigationBar)
        .statusBarHidden(hideStatusBar)
        .persistentSystemOverlays(hideStatusBar ? .hidden : .automatic)
        .animation(.easeInOut(duration: 0.2), value: chrome)
        .readerChrome()
        .keepScreenAwake(speech: model.speech)
        .background(SwipeBackGuard(disabled: settings.readingMode == .paged))
        .overlay(alignment: .topTrailing) {
            if focus.isRunning && !chrome {
                Button { chrome = true } label: {
                    Text(focus.clock)
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(settings.theme.textColor.opacity(0.6))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(settings.theme.textColor.opacity(0.08), in: Capsule())
                }
                .buttonStyle(.plain)
                .padding(.top, 8)
                .padding(.trailing, 12)
            }
        }
        .overlay(alignment: .bottom) {
            if model.pacerOpen, !model.hasSelection {
                HStack(spacing: 4) {
                    Button { model.togglePacerPlay() } label: {
                        Image(systemName: model.pacerRunning ? "pause.fill" : "play.fill")
                            .frame(width: 34, height: 34)
                    }
                    Button { model.adjustPacerWpm(-20) } label: {
                        Image(systemName: "minus").frame(width: 30, height: 34)
                    }
                    Text("\(model.pacerWpm) WPM\(model.pacerFromTracker ? " · hızın" : "")")
                        .font(.caption.monospacedDigit().weight(.semibold))
                        .padding(.horizontal, 4)
                    Button { model.adjustPacerWpm(20) } label: {
                        Image(systemName: "plus").frame(width: 30, height: 34)
                    }
                    Button { model.closePacer() } label: {
                        Image(systemName: "xmark").frame(width: 30, height: 34)
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(.regularMaterial, in: Capsule())
                .shadow(color: .black.opacity(0.18), radius: 8, y: 3)
                .padding(.bottom, chrome ? 70 : 28)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.easeOut(duration: 0.2), value: model.pacerOpen)
        .overlay(alignment: .bottom) {
            if model.hasSelection {
                SelectionBar(
                    range: { model.perform(.range) },
                    rangeActive: model.rangeAnchor != nil,
                    xray: { model.perform(.xray) },
                    dictionary: { model.perform(.dictionary) },
                    explain: { model.perform(.explain) },
                    translate: { model.perform(.translateParagraph) },
                    highlight: { model.perform(.highlight) },
                    note: { model.perform(.note) },
                    grammar: { model.perform(.grammar) },
                    card: { model.perform(.card) },
                    known: settings.learnMode ? { model.perform(.known) } : nil,
                    trace: { model.perform(.trace) })
                .padding(.bottom, chrome ? 70 : 28)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.easeOut(duration: 0.2), value: model.hasSelection)
        .overlay(alignment: .top) {
            if model.penMode {
                PenPalette(close: { model.setPenMode(false) })
                    .padding(.top, 8)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .overlay(alignment: .bottom) {
            if model.penResult != nil, !model.hasSelection {
                PenResultBar(
                    dictionary: model.penResult.flatMap { QuickDictionary.term(from: $0.highlight.text) } != nil
                        ? { model.penAction(.dictionary) } : nil,
                    translate: { model.penAction(.translateParagraph) },
                    explain: { model.penAction(.explain) },
                    note: { model.penAction(.note) },
                    undo: { model.undoPen() })
                .padding(.bottom, chrome ? 70 : 28)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .overlay(alignment: .bottom) {
            if model.returnPoint != nil {
                DraggableJumpBar(from: model.returnLabel, keep: { model.keepJump() }, back: { model.returnFromJump() },
                                 bottomPadding: chrome ? 124 : 82)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.easeOut(duration: 0.2), value: model.returnPoint)
        .overlay(alignment: .top) {
            if model.remoteOffer != nil {
                RemoteProgressBar(label: model.remoteLabel,
                                  accept: { model.acceptRemote() },
                                  keep: { model.keepLocalPosition() })
                    .padding(.top, (chrome ? 56 : 8) + (model.penMode ? 54 : 0))
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .overlay(alignment: .top) {
            if let d = model.resumeDays {
                ResumeBar(days: d, ask: { model.askResume() }, dismiss: { model.dismissResume() })
                    .padding(.top, (chrome ? 56 : 8) + (model.penMode ? 54 : 0) + (model.remoteOffer != nil ? 62 : 0))
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .animation(.easeOut(duration: 0.2), value: model.resumeDays)
        .overlay(alignment: .top) {
            if let a = model.rangeAnchor {
                RangeAnchorBar(preview: a.preview, cancel: { model.cancelRange() })
                    .padding(.top, (chrome ? 56 : 8) + (model.penMode ? 54 : 0) + (model.remoteOffer != nil ? 62 : 0) + (model.resumeDays != nil ? 62 : 0))
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .animation(.easeOut(duration: 0.2), value: model.rangeAnchor != nil)
        .overlay {
            // Sıkılmadan okuma: zorlanma önerisi, bölüm başı sorular, iyi bırakma yeri, ara soru
            if !model.rsvpOpen {
                EngagementOverlays(
                    engagement: model.engagement,
                    topPadding: (chrome ? 56 : 8) + (model.penMode ? 54 : 0) + (model.remoteOffer != nil ? 62 : 0)
                        + (model.resumeDays != nil ? 62 : 0) + (model.rangeAnchor != nil ? 62 : 0),
                    bottomPadding: (chrome ? 70 : 28) + (model.atChapterEnd ? 56 : 0))
            }
        }
        .animation(.easeOut(duration: 0.2), value: model.remoteOffer)
        .animation(.easeOut(duration: 0.2), value: model.penMode)
        .animation(.easeOut(duration: 0.2), value: model.penResult)
        .onAppear {
            model.start()
            model.onCenterTap = { chrome.toggle() }
        }
        .onDisappear { model.stop() }
        .navigationTitle(model.package.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { toolbarContent }
        .toolbarBackground(settings.theme.color, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .toolbarColorScheme(settings.theme.isDark ? .dark : .light, for: .navigationBar)
        .preferredColorScheme(settings.theme.isDark ? .dark : .light)
        .toast($model.toast)
        .relationMapSheet(model.relationMap) { model.showRelationMap() }
        .sheet(item: $model.dictionaryTerm) { DictionarySheet(term: $0.term).ignoresSafeArea() }
        .sheet(item: $model.footnote) { info in
            FootnoteSheet(info: info,
                          translate: { model.translateFootnote(info) },
                          goTo: { model.showFootnoteInText(info) },
                          close: { model.footnote = nil })
                .presentationDetents([.fraction(0.4), .large])
        }
        .sheet(isPresented: $showSearch) {
            BookSearchView(model: model.search, close: { showSearch = false })
                .presentationDetents([.large])
        }
        .onChange(of: model.openChat) { _, v in if v { showChat = true; model.openChat = false } }
        .onAppear { model.search.open = { [weak model] hit in showSearch = false; model?.openSearchHit(hit) } }
        .sheet(item: $model.hardWords) { HardWordsView(model: $0).presentationDetents([.large]) }
        .fullScreenCover(isPresented: $model.rsvpOpen) {
            RsvpView(loadWords: { await model.rsvpWords() },
                     nextChapter: { await model.rsvpNextChapter() },
                     onProgress: { model.rsvpProgress($0) },
                     onClose: { model.closeRsvp($0) })
        }
        .sheet(item: $model.vocabHit) { e in
            VocabRecallSheet(entry: e) { model.gradeVocab(e, remembered: $0) }
                .presentationDetents([.medium, .large])
        }
        .sheet(item: $model.glossTap) { t in
            GlossTapSheet(tap: t,
                          know: { model.knowGlossWord(t) },
                          addToVocab: {
                              if let d = VocabDraft.make(word: t.word, paragraph: t.paragraph, book: model.book) {
                                  vocab.add(d, explanation: "**\(t.word)** — \(t.gloss)")
                                  model.toast = "Kelime defterine eklendi"
                              }
                              model.glossTap = nil
                          })
                .presentationDetents([.fraction(0.32)])
        }
        .confirmationDialog(
            "Kodu hangi dile dönüştürelim?",
            isPresented: Binding(get: { model.pendingCodeConvert != nil }, set: { if !$0 { model.pendingCodeConvert = nil } }),
            titleVisibility: .visible
        ) {
            if let req = model.pendingCodeConvert {
                ForEach(["Python / PyTorch", "Rust", "C++ (Modern C++20)", "Go", "TypeScript"], id: \.self) { lang in
                    Button(lang) { model.convertCodeBlock(code: req.code, context: req.context, targetLang: lang) }
                }
            }
            Button("Vazgeç", role: .cancel) { model.pendingCodeConvert = nil }
        }
        .sheet(isPresented: $model.cardsOpen, onDismiss: { model.cardsFocus = nil }) {
            BookCardsView(bookID: model.book.id, chapter: model.chapterIndex,
                          onUpdate: { await model.updateBookCards() }, focusID: model.cardsFocus,
                          onJump: { ch, _ in if let ch { model.jumpToChapter(ch) } })
                .presentationDetents([.large])
        }
        .sheet(isPresented: $showConflict) {
            if let r = model.remotePos {
                PositionConflictSheet(local: model.localPos, remote: r, onChoice: { model.resolveConflict($0) })
                    .presentationDetents([.medium, .large])
            }
        }
        .onChange(of: model.remoteOffer) { _, o in
            if let o, o.updatedAt != conflictFor { conflictFor = o.updatedAt; showConflict = true }
        }
        .onAppear {
            if let o = model.remoteOffer, o.updatedAt != conflictFor { conflictFor = o.updatedAt; showConflict = true }
        }
        .sheet(item: $model.study) { StudyView(model: $0).presentationDetents([.large]) }
        .sheet(isPresented: $showWrapUp) { BookWrapUpView(book: model.book).presentationDetents([.large]) }
        .sheet(isPresented: $showJournal) {
            let cw = model.book.chapterWords
            let nextEst = (cw != nil && model.chapterIndex + 1 < cw!.count)
                ? Duration.text(tracker.secondsToRead(words: Double(cw![model.chapterIndex + 1])))
                : nil
            ChapterJournalSheet(bookID: model.book.id, chapter: model.chapterIndex, chapterTitle: model.currentChapterTitle, nextEstimate: nextEst)
                .presentationDetents([.medium, .large])
        }
        .overlay(alignment: .bottom) {
            if model.atChapterEnd && !model.hasSelection {
                HStack(spacing: 10) {
                    Button { showJournal = true } label: {
                        Label("Bölüm notu", systemImage: "square.and.pencil")
                            .font(.subheadline.weight(.semibold))
                            .padding(.horizontal, 14).padding(.vertical, 11)
                            .background(.regularMaterial, in: Capsule())
                            .shadow(color: .black.opacity(0.18), radius: 8, y: 3)
                    }
                    .buttonStyle(.plain)
                    Button { if model.isBookEnd { showWrapUp = true } else { model.prepareStudy() } } label: {
                        Label(model.isBookEnd ? "Kitabı bitirdin: karneni gör" : "Bölümü pekiştir",
                              systemImage: model.isBookEnd ? "party.popper.fill" : "graduationcap.fill")
                            .font(.subheadline.weight(.semibold))
                            .padding(.horizontal, 18).padding(.vertical, 11)
                            .background(.regularMaterial, in: Capsule())
                            .shadow(color: .black.opacity(0.18), radius: 8, y: 3)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.bottom, chrome ? 70 : 28)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.easeOut(duration: 0.2), value: model.atChapterEnd)
        .overlay(alignment: .bottom) {
            if model.speech.isActive {
                SpeechBar(speech: model.speech)
                    .padding(.bottom, chrome ? 62 : 16)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.easeOut(duration: 0.2), value: model.speech.isActive)
        .onDisappear { model.speech.stop() }
        .sheet(isPresented: $showTOC) { tocSheet }
        .sheet(isPresented: $showChat) { ChatView(chat: model.chat).presentationDetents([.large]) }
        .sheet(item: $model.editing) { e in
            HighlightEditor(draft: e.highlight, focusNote: e.focusNote,
                            onSave: { model.saveHighlight($0) },
                            onDelete: { model.deleteHighlight($0) })
                .presentationDetents([.large])
        }
        .aiSheet(model.ai)
        .alert("Bilgi", isPresented: Binding(get: { model.alertMessage != nil }, set: { if !$0 { model.alertMessage = nil } })) {
            Button("Tamam", role: .cancel) {}
        } message: { Text(model.alertMessage ?? "") }
    }

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        #if !targetEnvironment(macCatalyst)
        ToolbarItem(placement: .topBarTrailing) {
            Button { model.togglePenMode() } label: {
                Image(systemName: model.penMode ? "pencil.tip.crop.circle.fill" : "pencil.tip.crop.circle")
            }
            .accessibilityLabel("Kalem modu")
        }
        #endif
        ToolbarItem(placement: .topBarTrailing) {
            Button { showSearch = true } label: { Image(systemName: "magnifyingglass") }
                .keyboardShortcut("f", modifiers: .command)
                .accessibilityLabel("Kitapta ara")
        }
        ToolbarItem(placement: .topBarTrailing) {
            FocusMenuButton(
                bookID: model.book.id,
                chapterIndex: model.chapterIndex,
                chapterEstimate: model.book.chapterWords != nil ? Duration.text(tracker.secondsToRead(words: model.chapterWordsLeft)) : nil
            )
        }
        ToolbarItem(placement: .topBarTrailing) {
            Button { showTOC = true } label: { Image(systemName: "list.bullet") }
        }
        ToolbarItem(placement: .topBarTrailing) {
            Button {
                #if !targetEnvironment(macCatalyst)
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                #endif
                model.toggleBookmark()
            } label: { Image(systemName: model.isBookmarkedHere ? "bookmark.fill" : "bookmark") }
        }
        ToolbarItem(placement: .topBarTrailing) {
            Menu {
                Button { model.translateVisible() } label: { Label("Ekrandakini çevir", systemImage: "character.bubble") }
                Button { model.toggleTranslations() } label: {
                    Label(model.translationsHidden ? "Çevirileri göster" : "Çevirileri gizle",
                          systemImage: model.translationsHidden ? "eye" : "eye.slash")
                }
                Button(role: .destructive) { model.clearTranslations() } label: { Label("Çevirileri sil", systemImage: "trash") }
                Divider()
                Button { settings.learnMode.toggle() } label: {
                    Label(settings.learnMode ? "Dil öğrenme modunu kapat" : "Dil öğrenme modunu aç", systemImage: "graduationcap")
                }
                Button { model.openRsvp() } label: { Label("Hız okuma", systemImage: "bolt") }
                Button { model.openPacer() } label: { Label(model.pacerOpen ? "Akıllı pacerı kapat" : "Akıllı pacer (otomatik akış)", systemImage: "play.circle") }
                Button { model.glossVisible() } label: { Label("Zor kelimelere ipucu ekle", systemImage: "textformat.abc.dottedunderline") }
                Button { model.toggleGlosses() } label: {
                    Label(model.glossesHidden ? "İpuçlarını göster" : "İpuçlarını gizle", systemImage: model.glossesHidden ? "eye" : "eye.slash")
                }
                Button(role: .destructive) { model.clearGlosses() } label: { Label("İpuçlarını sil", systemImage: "trash") }
            } label: {
                if model.isTranslatingPage || model.isGlossing { ProgressView() } else { Image(systemName: "character.bubble") }
            }
        }
        ToolbarItem(placement: .topBarTrailing) {
            Button { model.toggleSpeech() } label: {
                Image(systemName: model.speech.isActive ? "speaker.wave.2.fill" : "speaker.wave.2")
            }
        }
        ToolbarItem(placement: .topBarTrailing) {
            Button { showChat = true } label: { Image(systemName: "bubble.left.and.text.bubble.right") }
        }
        ToolbarItem(placement: .topBarTrailing) {
            Menu {
                Button { model.askBook(Prompts.recap) } label: { Label("Şimdiye kadar ne oldu?", systemImage: "clock.arrow.circlepath") }
                Button { model.askBook(Prompts.cast) } label: { Label("Karakter ve kavram rehberi", systemImage: "person.2.crop.square.stack") }
                Button { model.showRelationMap() } label: { Label("Karakter ve ilişki haritası", systemImage: "point.3.connected.trianglepath.dotted") }
                Divider()
                Button { model.summarizeChapter() } label: { Label("Bölümü özetle", systemImage: "text.alignleft") }
                Button { model.prepareStudy() } label: { Label("Bölümü pekiştir (özet + quiz)", systemImage: "graduationcap") }
                Button { model.prepareHardWords() } label: { Label("Zor kelimeler", systemImage: "list.bullet.rectangle") }
                Divider()
                Button { model.cardsOpen = true } label: { Label("Kitap kartları", systemImage: "rectangle.stack.person.crop") }
                Button {
                    if !splitRefOpen { splitRefChapter = model.chapterIndex }
                    splitRefOpen.toggle()
                } label: {
                    Label(splitRefOpen ? "Referans bölmesini kapat" : "Referans bölmesi (bölünmüş)", systemImage: "rectangle.split.2x1")
                }
            } label: { Image(systemName: "sparkles") }
        }
        ToolbarItem(placement: .topBarTrailing) {
            Button { showTheme = true } label: { Image(systemName: "textformat.size") }
                .popover(isPresented: $showTheme) {
                    ThemePanel().presentationCompactAdaptation(.popover)
                }
        }
    }

    private var bottomBar: some View {
        HStack {
            Button { model.previousChapter() } label: { Image(systemName: "chevron.left").frame(width: 44, height: 44) }
                .disabled(model.chapterIndex == 0)
            Spacer()
            Button { barMode = (barMode + 1) % 3; tracker.touch() } label: {
                Text(settings.hideProgress ? model.currentChapterTitle : barText)
                    .font(settings.hideProgress ? .footnote : .footnote.monospacedDigit())
                    .lineLimit(1)
                    .foregroundStyle(settings.theme.textColor.opacity(0.6))
                    .frame(minWidth: 220, minHeight: 44)
            }
            .buttonStyle(.plain)
            Spacer()
            Button { model.nextChapter() } label: { Image(systemName: "chevron.right").frame(width: 44, height: 44) }
                .disabled(model.chapterIndex >= model.package.spine.count - 1)
        }
        .padding(.horizontal, 12)
        .frame(height: 50)
        .background(settings.theme.color)
    }

    /// Alt çubuk: dokununca değişir (sayfa+bölüm süresi → kitap süresi → bölüm/sayfa).
    private var barText: String {
        let b = model.book
        let pages = b.pageText.map { "\($0) · %\(Int((b.progress * 100).rounded()))" } ?? chapterLabel
        let slow = tracker.hasSpeedData ? "" : " (tahmini)"
        switch barMode {
        case 0:
            guard b.chapterWords != nil else { return chapterLabel }
            return "\(pages) · bölüm ~\(Duration.text(tracker.secondsToRead(words: model.chapterWordsLeft)))"
        case 1:
            guard b.chapterWords != nil else { return chapterLabel }
            return "Kitap bitimine ~\(Duration.text(tracker.secondsToRead(words: model.bookWordsLeft)))\(slow)"
        default:
            return chapterLabel
        }
    }

    private var chapterLabel: String {
        var t = "Bölüm \(model.chapterIndex + 1) / \(model.package.spine.count)"
        if settings.readingMode == .paged, model.pageTotal > 0 {
            t += "  ·  Sayfa \(model.pageCur) / \(model.pageTotal)"
        }
        return t
    }

    private var splitRefOverlay: some View {
        GeometryReader { geo in
            let wide = geo.size.width >= 700
            if wide {
                HStack(spacing: 0) {
                    Color.clear.allowsHitTesting(false)
                    Divider()
                    splitRefPane.frame(width: min(460, geo.size.width * 0.45))
                }
            } else {
                VStack(spacing: 0) {
                    Color.clear.allowsHitTesting(false)
                    Divider()
                    splitRefPane.frame(height: geo.size.height * 0.46)
                }
            }
        }
    }

    private var splitRefPane: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Menu {
                    ForEach(0..<model.package.spine.count, id: \.self) { i in
                        Button(model.chapterTitle(i)) { splitRefChapter = i }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Text("Referans · \(model.chapterTitle(splitRefChapter))")
                            .font(.caption.weight(.semibold))
                            .lineLimit(1)
                        Image(systemName: "chevron.down").font(.caption2)
                    }
                    .foregroundStyle(settings.theme.textColor)
                }
                Spacer()
                Button { if splitRefChapter > 0 { splitRefChapter -= 1 } } label: { Image(systemName: "chevron.left") }
                    .disabled(splitRefChapter <= 0)
                Button { if splitRefChapter < model.package.spine.count - 1 { splitRefChapter += 1 } } label: { Image(systemName: "chevron.right") }
                    .disabled(splitRefChapter >= model.package.spine.count - 1)
                Button { splitRefOpen = false } label: { Image(systemName: "xmark") }
            }
            .foregroundStyle(settings.theme.textColor)
            .padding(.horizontal, 10).padding(.vertical, 7)
            .background(settings.theme.textColor.opacity(0.08))
            Divider()
            ScrollView {
                Text(splitRefText.isEmpty ? "Yükleniyor…" : splitRefText)
                    .font(.callout)
                    .foregroundStyle(settings.theme.textColor)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(14)
            }
            .background(settings.theme.color)
        }
        .task(id: splitRefChapter) {
            splitRefText = await model.chapterPlainText(splitRefChapter)
        }
    }

    private var tocSheet: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("", selection: $tocTab) {
                    Text("İçindekiler").tag(0)
                    Text("Vurgular").tag(1)
                    Text("Yer imleri").tag(2)
                }
                .pickerStyle(.segmented)
                .padding(12)

                if tocTab == 0 {
                    let cw = model.book.chapterWords
                    let firstSpine: Set<UUID> = {
                        var seen = Set<Int>()
                        var ids = Set<UUID>()
                        for e in model.package.toc {
                            if seen.insert(e.spineIndex).inserted { ids.insert(e.id) }
                        }
                        return ids
                    }()
                    List(model.package.toc) { entry in
                        let showMeta = entry.fragment == nil || firstSpine.contains(entry.id)
                        let words = (showMeta && cw != nil && entry.spineIndex >= 0 && entry.spineIndex < (cw?.count ?? 0)) ? cw![entry.spineIndex] : 0
                        let dense = showMeta && (model.chapterDensity[entry.spineIndex] ?? 0) >= 4
                        Button {
                            model.openTOC(entry)
                            showTOC = false
                        } label: {
                            HStack(spacing: 6) {
                                Text(entry.title)
                                    .padding(.leading, CGFloat(entry.level) * 18)
                                    .foregroundStyle(entry.spineIndex == model.chapterIndex ? Color.accentColor : Color.primary)
                                Spacer(minLength: 4)
                                if dense {
                                    Text("⚡ Yoğun")
                                        .font(.caption2.weight(.semibold))
                                        .foregroundStyle(.orange)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(Color.orange.opacity(0.16), in: Capsule())
                                }
                                if words > 0 {
                                    Text("~\(Duration.text(tracker.secondsToRead(words: Double(words))))")
                                        .font(.caption2.monospacedDigit())
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                    .onAppear { model.ensureChapterDensity() }
                } else if tocTab == 1 {
                    BookHighlightsList(
                        bookID: model.book.id,
                        onSelect: { h in model.goTo(h); showTOC = false },
                        onDelete: { model.deleteHighlight($0) },
                        onInsights: { model.generateInsights() },
                        isGeneratingInsights: model.isGeneratingInsights)
                } else {
                    BookmarkList(
                        bookID: model.book.id,
                        onSelect: { b in model.goTo(b); showTOC = false },
                        onDelete: { model.bookmarks.delete([$0.id]) })
                }
            }
            .navigationTitle(["İçindekiler", "Vurgular ve notlar", "Yer imleri"][tocTab])
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { Button("Kapat") { showTOC = false } }
            }
        }
    }
}
