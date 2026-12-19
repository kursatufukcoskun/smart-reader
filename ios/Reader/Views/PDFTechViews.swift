import SwiftUI
import PDFKit

private enum PDFQuadRenderer {
    static let labels = ["Sol Üst", "Sol Alt", "Sağ Üst", "Sağ Alt"]

    static func renderPage(_ page: PDFPage, targetWidth: CGFloat = 1800) -> UIImage? {
        let bounds = page.bounds(for: .cropBox)
        guard bounds.width > 0, bounds.height > 0 else { return nil }
        let scale = targetWidth / bounds.width
        let size = CGSize(width: bounds.width * scale, height: bounds.height * scale)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let renderer = UIGraphicsImageRenderer(size: size, format: format)
        return renderer.image { ctx in
            UIColor.white.setFill()
            ctx.fill(CGRect(origin: .zero, size: size))
            ctx.cgContext.translateBy(x: 0, y: size.height)
            ctx.cgContext.scaleBy(x: scale, y: -scale)
            ctx.cgContext.translateBy(x: -bounds.origin.x, y: -bounds.origin.y)
            page.draw(with: .cropBox, to: ctx.cgContext)
        }
    }

    static func cropQuadrant(_ image: UIImage, quad: Int) -> UIImage? {
        guard let cg = image.cgImage else { return nil }
        let w = CGFloat(cg.width)
        let h = CGFloat(cg.height)
        let x0 = quad < 2 ? 0 : floor(w * 0.485)
        let cw = quad < 2 ? floor(w * 0.515) : (w - x0)
        let y0 = (quad % 2 == 0) ? 0 : floor(h * 0.45)
        let ch = (quad % 2 == 0) ? floor(h * 0.55) : (h - y0)
        let rect = CGRect(x: x0, y: y0, width: max(1, cw), height: max(1, ch))
        guard let cropped = cg.cropping(to: rect) else { return nil }
        return UIImage(cgImage: cropped)
    }
}

/// arXiv / 2 sütunlu akademik makale okuma modu: Sol Üst → Sol Alt → Sağ Üst → Sağ Alt (~%10 örtüşmeli).
struct PDFAcademicColumnOverlay: View {
    @ObservedObject var model: PDFReaderModel
    @EnvironmentObject var settings: ReaderSettings
    let onClose: () -> Void

    @State private var quad = 0
    @State private var cachedPageIndex = -1
    @State private var fullImage: UIImage?
    @State private var quadImage: UIImage?

    private func reloadIfNeeded() {
        let idx = model.pageIndex
        if cachedPageIndex != idx || fullImage == nil {
            cachedPageIndex = idx
            if let page = model.pdfView.document?.page(at: idx) {
                fullImage = PDFQuadRenderer.renderPage(page, targetWidth: 1900)
            } else {
                fullImage = nil
            }
        }
        if let full = fullImage {
            quadImage = PDFQuadRenderer.cropQuadrant(full, quad: quad)
        } else {
            quadImage = nil
        }
    }

    private func step(_ delta: Int) {
        let next = quad + delta
        if (0...3).contains(next) {
            quad = next
            reloadIfNeeded()
        } else if next > 3, model.pageIndex < model.pageCount - 1 {
            quad = 0
            model.jump(to: model.pageIndex + 1)
        } else if next < 0, model.pageIndex > 0 {
            quad = 3
            model.jump(to: model.pageIndex - 1)
        }
    }

    var body: some View {
        ZStack {
            settings.theme.color.ignoresSafeArea()
            if let img = quadImage {
                GeometryReader { geo in
                    ScrollView {
                        Image(uiImage: img)
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                            .frame(maxWidth: .infinity)
                            .modifier(PDFThemeModifier(theme: settings.theme))
                            .padding(.top, 56)
                            .padding(.bottom, 76)
                    }
                    .contentShape(Rectangle())
                    .onTapGesture { loc in
                        let frac = loc.x / max(1, geo.size.width)
                        if frac < 0.28 { step(-1) } else if frac > 0.72 { step(1) }
                    }
                }
            } else {
                ProgressView()
            }
        }
        .overlay(alignment: .top) {
            HStack(spacing: 10) {
                Text("Sayfa \(model.pageIndex + 1)/\(model.pageCount) · \(PDFQuadRenderer.labels[quad]) (\(quad + 1)/4)")
                    .font(.caption.weight(.semibold).monospacedDigit())
                Button { onClose() } label: { Image(systemName: "xmark.circle.fill").font(.body) }
                    .buttonStyle(.plain)
            }
            .padding(.horizontal, 14).padding(.vertical, 8)
            .background(.regularMaterial, in: Capsule())
            .shadow(color: .black.opacity(0.16), radius: 6, y: 2)
            .padding(.top, 10)
        }
        .overlay(alignment: .bottom) {
            HStack(spacing: 8) {
                Button { step(-1) } label: { Image(systemName: "chevron.left").frame(width: 32, height: 32) }
                    .disabled(quad == 0 && model.pageIndex == 0)
                ForEach(0..<4, id: \.self) { i in
                    Button {
                        quad = i
                        reloadIfNeeded()
                    } label: {
                        Text("\(i + 1)")
                            .font(.caption.weight(i == quad ? .bold : .regular))
                            .frame(width: 28, height: 28)
                            .background(i == quad ? Color.accentColor.opacity(0.22) : Color.clear, in: Circle())
                    }
                    .buttonStyle(.plain)
                }
                Button { step(1) } label: { Image(systemName: "chevron.right").frame(width: 32, height: 32) }
                    .disabled(quad == 3 && model.pageIndex >= model.pageCount - 1)
            }
            .padding(.horizontal, 12).padding(.vertical, 6)
            .background(.regularMaterial, in: Capsule())
            .shadow(color: .black.opacity(0.16), radius: 6, y: 2)
            .padding(.bottom, 16)
        }
        .onAppear { reloadIfNeeded() }
        .onChange(of: model.pageIndex) { _, _ in reloadIfNeeded() }
    }
}

/// Aynı PDF içinde bağımsız sayfa gösteren bölünmüş referans bölmesi (Ek / Tablo / Kaynakça).
struct PDFSplitReferencePane: View {
    @ObservedObject var model: PDFReaderModel
    @EnvironmentObject var settings: ReaderSettings
    @State var refPage: Int
    let onClose: () -> Void
    @State private var pageImage: UIImage?

    private func loadPage() {
        let idx = max(0, min(model.pageCount - 1, refPage))
        if let p = model.pdfView.document?.page(at: idx) {
            pageImage = PDFQuadRenderer.renderPage(p, targetWidth: 1200)
        } else {
            pageImage = nil
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Text("Referans · Sayfa \(refPage + 1)/\(model.pageCount)")
                    .font(.caption.weight(.semibold).monospacedDigit())
                    .lineLimit(1)
                Spacer()
                Button {
                    if refPage > 0 { refPage -= 1 }
                } label: { Image(systemName: "chevron.left") }
                    .disabled(refPage <= 0)
                Button {
                    if refPage < model.pageCount - 1 { refPage += 1 }
                } label: { Image(systemName: "chevron.right") }
                    .disabled(refPage >= model.pageCount - 1)
                Button { onClose() } label: { Image(systemName: "xmark") }
            }
            .padding(.horizontal, 10).padding(.vertical, 6)
            .background(.bar)
            Divider()
            if let img = pageImage {
                ScrollView {
                    Image(uiImage: img)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(maxWidth: .infinity)
                        .modifier(PDFThemeModifier(theme: settings.theme))
                        .padding(6)
                }
                .background(settings.theme.color)
            } else {
                Spacer()
                ProgressView()
                Spacer()
            }
        }
        .onAppear { loadPage() }
        .onChange(of: refPage) { _, _ in loadPage() }
    }
}
