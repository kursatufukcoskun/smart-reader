import Combine
import SwiftUI

/// Okurken araya giren tek soruluk hatırlama kartı.
struct CheckpointQuiz: Equatable {
    let id = UUID()
    let passage: String
    var loading = true
    var revealed = false
    var question: String?
    var answer: String?
}

/// Sıkılmadan okuma: zorlanma önerisi, bölüm başı yönlendirici sorular, okurken ara soru ve odak süresi biterken iyi bırakma yeri.
/// Linux `EpubReaderModel` / Android `ReaderEngagement` ile aynı davranış.
@MainActor
final class ReaderEngagement: ObservableObject {
    @Published private(set) var struggle: StruggleKind?
    @Published private(set) var preChapterOffer: Int?
    @Published private(set) var checkpoint: CheckpointQuiz?
    @Published private(set) var stopHint: StopHint?

    private weak var model: EPUBReaderModel?
    private var monitor = EngagementMonitor()
    private var counter: CheckpointCounter
    private var preOffered = Set<Int>()
    private var stopHintRun = -1
    private var tickTimer: Timer?
    private var struggleTask: Task<Void, Never>?
    private var preTask: Task<Void, Never>?
    private var focusSub: AnyCancellable?

    init(model: EPUBReaderModel) {
        self.model = model
        self.counter = CheckpointCounter(every: model.settings.checkpointWords)
    }

    func start() {
        tickTimer?.invalidate()
        tickTimer = Timer.scheduledTimer(withTimeInterval: 15, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
        focusSub = model?.focus?.$remainingSec.sink { [weak self] _ in
            // @Published değeri yazılmadan önce yayınlar; okumayı bir sonraki tura bırak.
            Task { @MainActor in self?.onFocus() }
        }
    }

    func stop() {
        tickTimer?.invalidate()
        tickTimer = nil
        focusSub = nil
        struggleTask?.cancel()
        preTask?.cancel()
    }

    private func tick() {
        guard let m = model, m.isRestored, m.book.chapterWords != nil, m.tracker.isActive, !busy else { return }
        recordEngagement(m.book.wordPosition)
    }

    /// Okur başka bir şeyle meşgulken (sesli okuma, hız okuma, pacer, yapay zekâ paneli) izleme yapılmaz.
    private var busy: Bool {
        guard let m = model else { return true }
        return m.speech.isActive || m.rsvpOpen || m.pacerOpen || m.ai.isPresented || m.study != nil || m.hasSelection
    }

    /// Konum değişti (kelime cinsinden). `jumped`: bölüm değişimi/atlama.
    func onPosition(_ pos: Double, jumped: Bool) {
        guard let m = model else { return }
        counter.every = m.settings.checkpointWords
        if jumped {
            monitor.jumped()
            counter.jumped(pos)
            return
        }
        if busy {
            counter.jumped(pos)
            return
        }
        recordEngagement(pos)
        if counter.record(pos), m.settings.checkpointWords > 0, checkpoint == nil { askCheckpoint() }
    }

    private func recordEngagement(_ pos: Double) {
        guard let m = model, m.settings.struggleHints, struggle == nil else { return }
        guard let k = monitor.record(Date(), pos: pos, wpm: m.tracker.wordsPerMinute) else { return }
        struggle = k
        struggleTask?.cancel()
        struggleTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 30_000_000_000)
            if !Task.isCancelled { self?.struggle = nil }
        }
    }

    func struggleText(_ k: StruggleKind) -> String {
        switch k {
        case .skimming: return "Hızlı geçiyorsun, göz gezdiriyor gibisin."
        case .rereading: return "Bu kısma birkaç kez döndün, zor gibi."
        case .slow: return "Bu kısım ağır gidiyor gibi."
        }
    }

    func dismissStruggle() {
        struggle = nil
        struggleTask?.cancel()
        monitor.acknowledged(Date())
    }

    /// Ekrandaki paragrafları sade bir dille yeniden anlatır.
    func simplifyVisible() {
        dismissStruggle()
        guard let m = model else { return }
        Task {
            let raw = (try? await m.webView.evaluateJavaScript("window.__llmVisibleParagraphs()") as? String) ?? ""
            let items = (try? JSONSerialization.jsonObject(with: Data(raw.utf8))) as? [[String: Any]] ?? []
            let text = items.compactMap { $0["text"] as? String }.joined(separator: "\n\n")
            guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                m.alertMessage = "Ekranda sadeleştirilecek metin bulunamadı."
                return
            }
            let cfg = m.settings.config(.fast)
            m.ai.start(AIRequest(
                title: "Sade anlatım",
                system: Prompts.assistantSystem,
                user: Prompts.simplify(text: String(text.prefix(12_000)), bookTitle: m.book.title),
                config: cfg,
                maxTokens: 2048,
                cacheKey: ResponseCache.key("simplify", cfg.cacheID, text)))
        }
    }

    func struggleSummarize() {
        dismissStruggle()
        model?.summarizeChapter()
    }

    func struggleListen() {
        dismissStruggle()
        if let m = model, !m.speech.isActive { m.toggleSpeech() }
    }

    // MARK: - Bölüm başı sorular

    /// Bölüm yüklenip konum geri yüklendiğinde çağrılır. `startFraction`: bölümün açıldığı kaydırma oranı.
    func onChapterShown(startFraction: Double) {
        guard let m = model, m.settings.preChapterQuestions, let cw = m.book.chapterWords, m.chapterIndex < cw.count else { return }
        let idx = m.chapterIndex
        guard startFraction <= 0.02, cw[idx] >= 600, preOffered.insert(idx).inserted else { return }
        preChapterOffer = idx
        preTask?.cancel()
        preTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 25_000_000_000)
            if !Task.isCancelled { self?.preChapterOffer = nil }
        }
    }

    func dismissPreChapter() {
        preChapterOffer = nil
        preTask?.cancel()
    }

    func showPreChapter() {
        dismissPreChapter()
        guard let m = model else { return }
        Task {
            let text = (try? await m.webView.evaluateJavaScript("window.__llmChapterText()") as? String) ?? ""
            guard text.trimmingCharacters(in: .whitespacesAndNewlines).count >= 300 else {
                m.alertMessage = "Bu bölümde soru hazırlamak için yeterli metin yok."
                return
            }
            let idx = m.chapterIndex
            let cfg = m.settings.config(.fast)
            m.ai.start(AIRequest(
                title: "Bu bölüme başlarken",
                system: Prompts.assistantSystem,
                user: Prompts.preChapter(text: String(text.prefix(60_000)), chapter: m.chapterTitle(idx), bookTitle: m.book.title),
                config: cfg,
                maxTokens: 1024,
                cacheKey: ResponseCache.key("prech", cfg.cacheID, m.book.id.uuidString, String(idx))))
        }
    }

    // MARK: - Ara soru

    private func askCheckpoint() {
        guard let m = model else { return }
        Task {
            let upto = (try? await m.webView.evaluateJavaScript("window.__llmTextUpToViewport()") as? String) ?? ""
            let maxChars = min(max(counter.every * 7, 2000), 12_000)
            let passage = upto.count > maxChars ? String(upto.suffix(maxChars)) : upto
            guard passage.trimmingCharacters(in: .whitespacesAndNewlines).count >= 400 else { return }
            let q = CheckpointQuiz(passage: passage)
            checkpoint = q
            do {
                let out = try await LLMClient.complete(m.settings.config(.fast), system: Prompts.assistantSystem,
                                                       user: Prompts.checkpoint(text: passage, bookTitle: m.book.title), maxTokens: 400)
                guard let card = Prompts.parseFlashcard(out) else { throw CancellationError() }
                if checkpoint?.id == q.id {
                    var done = q
                    done.loading = false
                    done.question = card.question
                    done.answer = card.answer
                    checkpoint = done
                }
            } catch {
                // Sessizce vazgeç: ara soru okumayı bölmemeli.
                if checkpoint?.id == q.id { checkpoint = nil }
            }
        }
    }

    func revealCheckpoint() { checkpoint?.revealed = true }

    func dismissCheckpoint() { checkpoint = nil }

    func addCheckpointCard() {
        guard let m = model, let q = checkpoint, let question = q.question, let answer = q.answer else { return }
        let quote = q.passage.count > 300 ? "…" + String(q.passage.suffix(300)) : q.passage
        let ok = m.vocab?.addCard(question: question, answer: answer, quote: quote, bookID: m.book.id, bookTitle: m.book.title) ?? false
        checkpoint = nil
        m.toast = ok ? "Tekrar kartı eklendi" : "Bu kart zaten ekli"
    }

    // MARK: - İyi bırakma yeri

    private func onFocus() {
        guard let m = model, let f = m.focus else { return }
        if stopHint != nil && f.phase != .focus { stopHint = nil }
        guard m.settings.stopHints, m.isRestored, f.phase == .focus, !f.paused, f.goalKind == .timed else { return }
        guard m.tracker.activeBook == m.book.id else { return }
        let left = f.remainingSec
        guard left <= 120, left > 5, stopHintRun != f.runId else { return }
        stopHintRun = f.runId
        Task { await computeStopHint(remaining: left) }
    }

    private func computeStopHint(remaining: Int) async {
        guard let m = model, m.book.chapterWords != nil else { return }
        let s = (try? await m.webView.evaluateJavaScript("window.__llmNextBreak ? window.__llmNextBreak() : 'null'") as? String) ?? ""
        let obj = (try? JSONSerialization.jsonObject(with: Data(s.utf8))) as? [String: Any]
        let breakWords = (obj?["words"] as? NSNumber)?.doubleValue
        let t = m.tracker
        stopHint = planStop(
            breakSeconds: breakWords.map { t.secondsToRead(words: $0) },
            chapterSeconds: t.secondsToRead(words: m.chapterWordsLeft),
            remainingSeconds: remaining)
    }

    func stopHintText(_ h: StopHint) -> String {
        let place = h.isChapterEnd ? "Bölüm sonuna" : "Sonraki sahne arasına"
        let d = Self.durationText(h.seconds)
        switch h.advice {
        case .withinTime: return "Odak süresi bitiyor · \(place) ~\(d): orada bırakmak iyi olur."
        case .extend: return "Odak süresi bitiyor · \(place) ~\(d) var."
        case .far: return "Odak süresi bitiyor · doğal bir ara yakında değil (~\(d))."
        }
    }

    private static func durationText(_ seconds: Double) -> String {
        let m = Int((seconds / 60).rounded())
        if seconds < 30 { return "<1 dk" }
        if m < 60 { return "\(max(m, 1)) dk" }
        return "\(m / 60) sa \(m % 60) dk"
    }

    func extendFocusToBreak() {
        guard let h = stopHint else { return }
        stopHint = nil
        model?.focus?.extend(minutes: h.extendMinutes)
    }

    func stopHintBookmark() {
        stopHint = nil
        model?.toggleBookmark()
    }

    func dismissStopHint() { stopHint = nil }

    /// baseScript'e ek: iyi bırakma yeri için sonraki sahne arası/başlığa kadar kelime sayısı.
    static let script = #"""
    (function () {
      if (window.__llmNextBreak) return;
      var BLOCKS = 'p,li,blockquote,h1,h2,h3,h4,h5,h6,dd,dt,figcaption';
      function plain(el) {
        if (!el.querySelector('rt')) return el.innerText || el.textContent || '';
        var c = el.cloneNode(true);
        c.querySelectorAll('rt').forEach(function (r) { r.remove(); });
        return c.textContent || '';
      }
      function isSceneBreak(el) {
        if (el.tagName === 'HR') return true;
        if (/^H[1-6]$/.test(el.tagName)) return true;
        var cls = (el.className && typeof el.className === 'string') ? el.className : '';
        if (/(scene|space-?break|section-?break|ornament|asterism|separator|dinkus)/i.test(cls)) return true;
        var t = (el.textContent || '').replace(/\s+/g, '');
        return t.length > 0 && t.length <= 12 && /^[*•·⁂§#~◆◇❧☙✦✧—–\-_=.oO0]+$/.test(t) && /[*•·⁂§#~◆◇❧☙✦✧]/.test(t);
      }
      window.__llmNextBreak = function () {
        var paged = !!document.getElementById('llm-paged');
        var mid = (paged ? window.innerWidth : window.innerHeight) * 0.5;
        var words = 0, seen = false;
        var els = document.querySelectorAll(BLOCKS + ',hr,div');
        for (var i = 0; i < els.length; i++) {
          var el = els[i];
          if (el.closest('.llm-tr')) continue;
          var brk = isSceneBreak(el);
          if (el.tagName === 'DIV' && !brk) continue;
          if (!brk && el.querySelector(BLOCKS)) continue;
          var r = el.getBoundingClientRect();
          if (r.height === 0 && el.tagName !== 'HR') continue;
          if ((paged ? r.right : r.bottom) <= mid) continue;
          if (brk) {
            if (seen) return JSON.stringify({ words: words });
            continue;
          }
          seen = true;
          var t = plain(el).trim();
          if (t) words += t.split(/\s+/).length;
          if (words > 8000) return 'null';
        }
        return 'null';
      };
    })();
    """#
}

/// Sıkılmadan okuma bantları (üstte) ve ara soru kartı (altta).
struct EngagementOverlays: View {
    @ObservedObject var engagement: ReaderEngagement
    var topPadding: CGFloat
    var bottomPadding: CGFloat

    var body: some View {
        ZStack {
            VStack(spacing: 8) {
                if let h = engagement.stopHint {
                    bar(engagement.stopHintText(h), onDismiss: { engagement.dismissStopHint() }) {
                        if h.advice == .extend { Button("\(h.extendMinutes) dk uzat", action: { engagement.extendFocusToBreak() }) }
                        if h.advice == .far { Button("Yer imi bırak", action: { engagement.stopHintBookmark() }) }
                    }
                }
                if let k = engagement.struggle {
                    bar(engagement.struggleText(k), onDismiss: { engagement.dismissStruggle() }) {
                        if k != .skimming { Button("Sadeleştir", action: { engagement.simplifyVisible() }) }
                        Button("Özetle", action: { engagement.struggleSummarize() })
                        Button("Dinle", action: { engagement.struggleListen() })
                    }
                }
                if engagement.preChapterOffer != nil {
                    bar("Bu bölüme başlarken: aklında tutman için 3 soru", onDismiss: { engagement.dismissPreChapter() }) {
                        Button("Soruları göster", action: { engagement.showPreChapter() })
                    }
                }
                Spacer()
            }
            .padding(.top, topPadding)
            .padding(.horizontal, 12)

            if let q = engagement.checkpoint {
                VStack {
                    Spacer()
                    HStack {
                        Spacer()
                        quizCard(q)
                    }
                }
                .padding(.bottom, bottomPadding)
                .padding(.horizontal, 12)
            }
        }
        .animation(.easeInOut(duration: 0.2), value: engagement.struggle)
        .animation(.easeInOut(duration: 0.2), value: engagement.preChapterOffer)
        .animation(.easeInOut(duration: 0.2), value: engagement.checkpoint)
    }

    private func bar<A: View>(_ text: String, onDismiss: @escaping () -> Void, @ViewBuilder actions: () -> A) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top) {
                Text(text).font(.subheadline).frame(maxWidth: .infinity, alignment: .leading)
                Button(action: onDismiss) {
                    Image(systemName: "xmark").font(.footnote.weight(.semibold))
                        .frame(width: 28, height: 24, alignment: .topTrailing)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .accessibilityLabel("Kapat")
            }
            // Eylemler solda ve dolgulu: sağ üstteki çarpıyla karışmasın.
            HStack(spacing: 8) { actions() }
                .font(.subheadline.weight(.semibold))
                .buttonStyle(.bordered)
                .buttonBorderShape(.capsule)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .frame(maxWidth: 560)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
        .shadow(radius: 6, y: 2)
        .transition(.move(edge: .top).combined(with: .opacity))
    }

    @ViewBuilder
    private func quizCard(_ q: CheckpointQuiz) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            if q.loading {
                HStack(spacing: 10) {
                    ProgressView().controlSize(.small)
                    Text("Az önce okuduğun için kısa bir soru…").font(.subheadline)
                }
            } else {
                HStack {
                    Label("Hatırlıyor musun?", systemImage: "brain.head.profile").font(.subheadline.weight(.semibold))
                    Spacer()
                    Button(action: { engagement.dismissCheckpoint() }) { Image(systemName: "xmark").font(.footnote.weight(.semibold)) }
                        .buttonStyle(.plain)
                        .foregroundStyle(.secondary)
                }
                Text(q.question ?? "").font(.body)
                if q.revealed {
                    Text(q.answer ?? "").font(.callout).italic().foregroundStyle(.secondary)
                }
                HStack(spacing: 14) {
                    Spacer()
                    if !q.revealed {
                        Button("Cevabı göster", action: { engagement.revealCheckpoint() })
                    } else {
                        Button("Tekrar kartı yap", action: { engagement.addCheckpointCard() })
                        Button("Devam", action: { engagement.dismissCheckpoint() }).fontWeight(.semibold)
                    }
                }
                .font(.subheadline)
            }
        }
        .padding(14)
        .frame(maxWidth: 380, alignment: .leading)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
        .shadow(radius: 8, y: 2)
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }
}
