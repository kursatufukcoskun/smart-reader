import SwiftUI
import PDFKit
import UIKit

struct CapturedVisionImage: Identifiable {
    let id = UUID()
    let image: UIImage
    let pngBase64: String
}

/// PDF üzerinde dikdörtgen sürükleyerek diyagram veya formül kırpar.
struct VisionCropOverlay: View {
    let pdfView: PDFView
    var onCancel: () -> Void
    var onCaptured: (CapturedVisionImage) -> Void

    @State private var start: CGPoint?
    @State private var current: CGPoint?

    private var rect: CGRect? {
        guard let s = start, let c = current else { return nil }
        return CGRect(x: min(s.x, c.x), y: min(s.y, c.y), width: abs(c.x - s.x), height: abs(c.y - s.y))
    }

    var body: some View {
        ZStack(alignment: .top) {
            Color.black.opacity(0.22)
                .ignoresSafeArea()
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 6)
                        .onChanged { v in
                            if start == nil { start = v.startLocation }
                            current = v.location
                        }
                        .onEnded { _ in
                            guard let r = rect, r.width >= 24, r.height >= 24 else {
                                start = nil; current = nil
                                onCancel()
                                return
                            }
                            start = nil; current = nil
                            let format = UIGraphicsImageRendererFormat()
                            format.scale = min(UIScreen.main.scale, 2.0)
                            let renderer = UIGraphicsImageRenderer(bounds: r, format: format)
                            let img = renderer.image { _ in
                                pdfView.drawHierarchy(in: pdfView.bounds, afterScreenUpdates: false)
                            }
                            if let png = img.pngData() {
                                onCaptured(CapturedVisionImage(image: img, pngBase64: png.base64EncodedString()))
                            } else {
                                onCancel()
                            }
                        }
                )

            if let r = rect {
                Rectangle()
                    .fill(Color.orange.opacity(0.14))
                    .overlay(Rectangle().stroke(Color.orange, lineWidth: 2))
                    .frame(width: r.width, height: r.height)
                    .position(x: r.midX, y: r.midY)
                    .allowsHitTesting(false)
            }

            HStack(spacing: 12) {
                Text("Diyagram veya formülün etrafını sürükle")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.white)
                Button("Vazgeç") { onCancel() }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.orange)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(Color.black.opacity(0.82), in: Capsule())
            .padding(.top, 18)
        }
    }
}

struct VisionActionSheet: View {
    let captured: CapturedVisionImage
    var onPin: () -> Void
    var onAnalyze: (String, String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var custom = ""

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                Image(uiImage: captured.image)
                    .resizable()
                    .scaledToFit()
                    .frame(maxHeight: 240)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                    .shadow(color: .black.opacity(0.15), radius: 4, y: 2)

                TextField("İsteğe bağlı özel soru…", text: $custom)
                    .textFieldStyle(.roundedBorder)

                VStack(spacing: 10) {
                    Button {
                        let q = custom.trimmingCharacters(in: .whitespacesAndNewlines)
                        dismiss()
                        onAnalyze(q.isEmpty ? "diagram" : "custom", q)
                    } label: {
                        Label(custom.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Diyagramı adım adım anlat" : "Soruyu sor", systemImage: "sparkles")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)

                    HStack(spacing: 10) {
                        Button {
                            dismiss()
                            onAnalyze("formula", "")
                        } label: {
                            Label("Formülü çöz", systemImage: "function")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)

                        Button {
                            dismiss()
                            onPin()
                        } label: {
                            Label("Ekrana sabitle", systemImage: "pin.fill")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                    }
                }
                Spacer()
            }
            .padding(20)
            .navigationTitle("Seçili şekil / formül")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Kapat") { dismiss() } } }
        }
    }
}

/// PDF üzerinde sürüklenebilir, katlanabilir sabit referans kartı.
struct PinnedImageCard: View {
    let image: UIImage
    var onDismiss: () -> Void
    @State private var collapsed = false
    @State private var offset = CGSize(width: 16, height: 64)
    @State private var dragStart: CGSize?

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Text("📌 Sabit şekil")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.white)
                Spacer()
                Button { collapsed.toggle() } label: {
                    Text(collapsed ? "+" : "−").font(.caption.weight(.bold)).foregroundStyle(.white).padding(.horizontal, 6)
                }
                .buttonStyle(.plain)
                Button { onDismiss() } label: {
                    Text("✕").font(.caption.weight(.bold)).foregroundStyle(.white).padding(.horizontal, 4)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(Color.white.opacity(0.08))

            if !collapsed {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .frame(maxHeight: 220)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                    .padding(8)
            }
        }
        .frame(width: collapsed ? 160 : 280)
        .background(Color(red: 0.09, green: 0.09, blue: 0.11).opacity(0.94), in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.white.opacity(0.16), lineWidth: 1))
        .shadow(color: .black.opacity(0.35), radius: 10, y: 4)
        .offset(offset)
        .gesture(
            DragGesture()
                .onChanged { v in
                    let base = dragStart ?? offset
                    if dragStart == nil { dragStart = base }
                    offset = CGSize(width: base.width + v.translation.width, height: base.height + v.translation.height)
                }
                .onEnded { _ in dragStart = nil }
        )
    }
}
