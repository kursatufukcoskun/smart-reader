import SwiftUI

struct FocusMenuButton: View {
    @EnvironmentObject var focus: FocusController
    var bookID: UUID? = nil
    var chapterIndex: Int? = nil
    var chapterEstimate: String? = nil
    @State private var showCustom = false
    @State private var customText = "25"

    var body: some View {
        Menu {
            if focus.isRunning {
                if focus.phase == .focus {
                    Button { focus.pauseResume() } label: {
                        Label(focus.paused ? "Devam et" : "Duraklat", systemImage: focus.paused ? "play.fill" : "pause.fill")
                    }
                    Button(role: .destructive) { focus.stop() } label: {
                        Label("Oturumu bitir", systemImage: "stop.fill")
                    }
                } else {
                    Button { focus.skipBreak() } label: {
                        Label("Molayı atla", systemImage: "forward.fill")
                    }
                }
            } else {
                if let ch = chapterIndex {
                    Button {
                        focus.startChapterGoal(chapters: 1, currentChapter: ch, bookID: bookID)
                    } label: {
                        Label(chapterEstimate.map { "Bu bölümü bitir (~\($0))" } ?? "Bu bölümü bitir", systemImage: "book.pages")
                    }
                    Button {
                        focus.startChapterGoal(chapters: 2, currentChapter: ch, bookID: bookID)
                    } label: {
                        Label("2 bölüm oku", systemImage: "books.vertical")
                    }
                }
                Button { focus.startPageGoal(pages: 10, bookID: bookID) } label: {
                    Label("10 sayfa oku", systemImage: "doc.text")
                }
                Button { focus.startPageGoal(pages: 20, bookID: bookID) } label: {
                    Label("20 sayfa oku", systemImage: "doc.on.doc")
                }
                Divider()
                ForEach([15, 25, 45, 60], id: \.self) { m in
                    Button { focus.startTimed(minutes: m, bookID: bookID) } label: {
                        Label("\(m) dk odak + 5 dk mola", systemImage: "timer")
                    }
                }
                Button { showCustom = true } label: {
                    Label("Özel süre…", systemImage: "slider.horizontal.3")
                }
            }
        } label: {
            if focus.isRunning {
                HStack(spacing: 4) {
                    Image(systemName: focus.phase == .onBreak ? "cup.and.saucer" : (focus.paused ? "pause.fill" : "timer"))
                        .font(.caption)
                    Text(focus.clock)
                        .font(.caption.monospacedDigit().weight(.medium))
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(Color.accentColor.opacity(0.15), in: Capsule())
            } else {
                Image(systemName: "timer")
            }
        }
        .alert("Odak süresi (dakika)", isPresented: $showCustom) {
            TextField("25", text: $customText).keyboardType(.numberPad)
            Button("Vazgeç", role: .cancel) {}
            Button("Başlat") {
                if let m = Int(customText), m >= 1 { focus.startTimed(minutes: m, bookID: bookID) }
            }
        }
    }
}

struct FocusAlertsModifier: ViewModifier {
    @EnvironmentObject var focus: FocusController

    func body(content: Content) -> some View {
        content
            .alert(
                "Odak oturumu tamamlandı 🎉",
                isPresented: Binding(get: { focus.finished != nil }, set: { if !$0 { focus.finished = nil } }),
                presenting: focus.finished
            ) { _ in
                if focus.phase == .onBreak {
                    Button("Molayı atla") { focus.skipBreak(); focus.finished = nil }
                }
                Button("Tamam", role: .cancel) { focus.finished = nil }
            } message: { s in
                let goal = s.goalLabel.isEmpty ? "" : "Hedef: \(s.goalLabel)\n"
                let brk = focus.phase == .onBreak ? "\nMola başladı: \(focus.breakMinutes) dk" : ""
                Text("\(goal)Odak: \(s.minutes) dk · Aktif okuma: \(Duration.text(s.readSeconds))\nSayfa: ~\(Int(s.pages.rounded())) · Vurgu: \(s.highlights)\(brk)")
            }
            .alert("Mola bitti", isPresented: $focus.breakFinished) {
                Button("Şimdilik değil", role: .cancel) {}
                Button("\(focus.focusMinutes) dk başlat") { focus.startTimed(minutes: focus.focusMinutes, breakMin: focus.breakMinutes) }
            } message: {
                Text("Yeni bir odak oturumuna hazır mısın?")
            }
    }
}

extension View {
    func focusAlerts() -> some View { modifier(FocusAlertsModifier()) }
}
