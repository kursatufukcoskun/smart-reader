import SwiftUI

struct SyncButton: View {
    @EnvironmentObject var sync: SyncManager

    var body: some View {
        Button {
            sync.syncSoon()
        } label: {
            if let p = sync.progress {
                ZStack {
                    Circle().stroke(.quaternary, lineWidth: 2.5)
                    Circle().trim(from: 0, to: p.fraction).stroke(.tint, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    Text(verbatim: "%\(p.percent)").font(.system(size: 9, weight: .semibold)).monospacedDigit()
                }
                .frame(width: 28, height: 28)
                .accessibilityLabel(p.text)
            } else {
                switch sync.state {
                case .syncing: ProgressView()
                case .error: Image(systemName: "exclamationmark.icloud")
                case .signedOut: Image(systemName: "icloud.slash")
                case .idle: Image(systemName: "checkmark.icloud")
                }
            }
        }
        .disabled(!sync.isSignedIn)
    }
}

struct SyncSettingsRows: View {
    @EnvironmentObject var sync: SyncManager

    var body: some View {
        if sync.isSignedIn {
            LabeledContent("Durum") {
                switch sync.state {
                case .syncing: Text(sync.progress?.text ?? "Senkronlanıyor…")
                case .error(let m): Text(m).foregroundStyle(.red).multilineTextAlignment(.trailing)
                default: Text("Bağlı").foregroundStyle(.green)
                }
            }
            if let p = sync.progress {
                ProgressView(value: p.fraction) { Text(p.text).font(.footnote) }
            }
            if let note = sync.transferNote {
                Text(note).font(.footnote).foregroundStyle(.secondary)
            }
            if let d = sync.lastSync {
                LabeledContent("Son senkron", value: d.formatted(.relative(presentation: .named)))
            }
            Button("Şimdi senkronla") { sync.syncSoon() }
                .disabled(sync.state == .syncing)
            Button("Bağlantıyı kes", role: .destructive) { sync.signOut() }
        } else {
            Button {
                Task { await sync.signIn() }
            } label: {
                Label("Google ile bağlan", systemImage: "icloud.and.arrow.up")
            }
            if case .error(let m) = sync.state {
                Text(m).font(.footnote).foregroundStyle(.red)
            }
        }
    }
}
