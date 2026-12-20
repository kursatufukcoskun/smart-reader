import Foundation
import SwiftUI

enum FocusPhase: String { case idle, focus, onBreak }
enum FocusGoalKind: String { case timed, chapters, pages }

struct FocusSession: Codable, Identifiable, Equatable {
    var id: String { "\(start.timeIntervalSince1970)-\(end.timeIntervalSince1970)" }
    var start: Date
    var end: Date
    var minutes: Int
    var bookID: UUID?
    var readSeconds: Double
    var words: Int
    var highlights: Int
    var goalLabel: String

    var pages: Double { Double(words) / Book.wordsPerPage }
}

/// Odak modu: Pomodoro (dakika) veya kitap ritimli hedef (bölüm sonu / N bölüm / N sayfa).
@MainActor
final class FocusController: ObservableObject {
    @Published private(set) var phase: FocusPhase = .idle
    @Published private(set) var goalKind: FocusGoalKind = .timed
    @Published private(set) var goalTarget: Int = 25
    @Published private(set) var paused = false
    @Published var focusMinutes = 25
    @Published var breakMinutes = 5
    @Published private(set) var remainingSec = 0
    @Published private(set) var elapsedSec = 0
    @Published private(set) var chaptersDone = 0
    @Published private(set) var pagesRead: Double = 0
    @Published private(set) var sessions: [FocusSession] = []
    @Published var finished: FocusSession?
    @Published var breakFinished = false
    /// Her yeni oturumda artar (arayüz "bu oturum için gösterildi" takibi için).
    private(set) var runId = 0

    private weak var tracker: ReadingTracker?
    private weak var highlights: HighlightStore?
    private var timer: Timer?
    private var startedAt = Date()
    private var secAtStart: Double = 0
    private var wordsAtStart: Int = 0
    private var hlAtStart: Int = 0
    private var startChapter = 0
    private var activeBookID: UUID?

    private static var fileURL: URL { Paths.base.appendingPathComponent("focus-sessions.json") }

    init() {
        load()
    }

    func attach(tracker: ReadingTracker, highlights: HighlightStore) {
        self.tracker = tracker
        self.highlights = highlights
    }

    var isRunning: Bool { phase != .idle }

    private func fmt(_ sec: Int) -> String {
        let s = max(0, sec)
        return String(format: "%02d:%02d", s / 60, s % 60)
    }

    var clock: String {
        if phase == .onBreak || goalKind == .timed { return fmt(remainingSec) }
        switch goalKind {
        case .chapters:
            return goalTarget == 1 ? "Bölüm sonu · \(fmt(elapsedSec))" : "\(chaptersDone)/\(goalTarget) bölüm · \(fmt(elapsedSec))"
        case .pages:
            return "\(Int(floor(pagesRead)))/\(goalTarget) s · \(fmt(elapsedSec))"
        case .timed:
            return fmt(remainingSec)
        }
    }

    private func totalReadSeconds() -> Double {
        tracker?.entries.reduce(0) { $0 + $1.seconds } ?? 0
    }

    private func totalReadWords() -> Int {
        tracker?.entries.reduce(0) { $0 + $1.words } ?? 0
    }

    private func beginRun(kind: FocusGoalKind, target: Int, focusMin: Int, breakMin: Int, bookID: UUID?, curChapter: Int = 0) {
        timer?.invalidate()
        goalKind = kind
        goalTarget = target
        focusMinutes = focusMin
        breakMinutes = breakMin
        phase = .focus
        paused = false
        remainingSec = kind == .timed ? focusMin * 60 : 0
        elapsedSec = 0
        chaptersDone = 0
        pagesRead = 0
        startedAt = Date()
        secAtStart = totalReadSeconds()
        wordsAtStart = totalReadWords()
        hlAtStart = highlights?.items.count ?? 0
        startChapter = curChapter
        activeBookID = bookID
        runId += 1

        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
    }

    func startTimed(minutes: Int, breakMin: Int = 5, bookID: UUID? = nil) {
        let m = min(240, max(1, minutes))
        beginRun(kind: .timed, target: m, focusMin: m, breakMin: breakMin, bookID: bookID)
    }

    func startChapterGoal(chapters: Int, currentChapter: Int, breakMin: Int = 5, bookID: UUID? = nil) {
        let c = min(20, max(1, chapters))
        beginRun(kind: .chapters, target: c, focusMin: focusMinutes, breakMin: breakMin, bookID: bookID, curChapter: currentChapter)
    }

    func startPageGoal(pages: Int, breakMin: Int = 5, bookID: UUID? = nil) {
        let p = min(200, max(1, pages))
        beginRun(kind: .pages, target: p, focusMin: focusMinutes, breakMin: breakMin, bookID: bookID)
    }

    func onReadingProgress(bookID: UUID, chapterIndex: Int, atChapterEnd: Bool) {
        guard phase == .focus, !paused, goalKind == .chapters else { return }
        if let active = activeBookID, active != bookID { return }
        let passed = (chapterIndex - startChapter) + (atChapterEnd ? 1 : 0)
        if passed > chaptersDone {
            chaptersDone = passed
            if chaptersDone >= goalTarget && elapsedSec >= 20 {
                completeFocus()
            }
        }
    }

    private func tick() {
        guard !paused, phase != .idle else { return }
        if phase == .onBreak {
            remainingSec -= 1
            if remainingSec <= 0 { completeBreak() }
            return
        }
        elapsedSec += 1
        pagesRead = max(0, Double(totalReadWords() - wordsAtStart) / Book.wordsPerPage)
        if goalKind == .timed {
            remainingSec -= 1
            if remainingSec <= 0 { completeFocus() }
        } else if goalKind == .pages {
            if pagesRead >= Double(goalTarget) && elapsedSec >= 15 {
                completeFocus()
            }
        }
    }

    func pauseResume() {
        guard isRunning else { return }
        paused.toggle()
    }

    func stop(save: Bool = true) {
        if phase == .focus && save && elapsedSec >= 60 {
            completeFocus(earlySec: elapsedSec)
            return
        }
        timer?.invalidate()
        timer = nil
        phase = .idle
        paused = false
        remainingSec = 0
        elapsedSec = 0
    }

    func skipBreak() { completeBreak() }

    /// Süreli odak oturumunu uzatır (iyi bir bırakma yerine varmak için).
    func extend(minutes: Int) {
        guard phase == .focus, goalKind == .timed, minutes > 0 else { return }
        focusMinutes += minutes
        remainingSec += minutes * 60
    }

    private var goalLabel: String {
        switch goalKind {
        case .timed: return "\(focusMinutes) dk"
        case .chapters: return goalTarget == 1 ? "Bölüm sonu" : "\(goalTarget) bölüm"
        case .pages: return "\(goalTarget) sayfa"
        }
    }

    private func completeFocus(earlySec: Int? = nil) {
        let durSec = earlySec ?? (goalKind == .timed ? focusMinutes * 60 : elapsedSec)
        let mins = max(1, Int((Double(durSec) / 60.0).rounded()))
        let s = FocusSession(
            start: startedAt,
            end: Date(),
            minutes: mins,
            bookID: activeBookID,
            readSeconds: max(0, totalReadSeconds() - secAtStart),
            words: max(0, totalReadWords() - wordsAtStart),
            highlights: max(0, (highlights?.items.count ?? 0) - hlAtStart),
            goalLabel: goalLabel
        )
        sessions.append(s)
        save()
        finished = s
        #if !targetEnvironment(macCatalyst)
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        #endif
        if earlySec != nil || breakMinutes <= 0 {
            timer?.invalidate()
            timer = nil
            phase = .idle
            paused = false
        } else {
            phase = .onBreak
            paused = false
            remainingSec = breakMinutes * 60
        }
    }

    private func completeBreak() {
        timer?.invalidate()
        timer = nil
        phase = .idle
        paused = false
        breakFinished = true
    }

    private func load() {
        guard let data = try? Data(contentsOf: Self.fileURL) else { return }
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        if let list = try? dec.decode([FocusSession].self, from: data) {
            sessions = list
        }
    }

    private func save() {
        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .iso8601
        if let data = try? enc.encode(sessions) {
            try? data.write(to: Self.fileURL, options: .atomic)
        }
    }
}
