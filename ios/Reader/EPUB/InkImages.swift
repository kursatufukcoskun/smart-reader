import Foundation
import ImageIO
import CoreGraphics

/// Beyaz (ya da saydam) zemin üstüne siyah-beyaz çizilmiş küçük resimleri bulur:
/// kitaplardaki resim formüller. Okuyucu bunları sayfa rengine uydurur.
enum InkImages {
    private static let maxFileBytes = 200_000
    private static let maxWidth = 2000
    private static let maxHeight = 400

    /// Bölümdeki formül resimlerinin `src` değerleri (HTML'de yazıldığı gibi).
    static func find(chapter: URL) -> [String] {
        guard let html = try? String(contentsOf: chapter, encoding: .utf8) else { return [] }
        return sources(html).filter { src in
            guard let url = URL(string: src, relativeTo: chapter), url.isFileURL else { return false }
            return check(url.absoluteURL)
        }
    }

    static func sources(_ html: String) -> [String] {
        let pattern = #"<img\b[^>]*?\ssrc\s*=\s*(["'])(.*?)\1"#
        guard let re = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive) else { return [] }
        var seen = Set<String>()
        return re.matches(in: html, range: NSRange(html.startIndex..., in: html)).compactMap { match in
            guard let range = Range(match.range(at: 2), in: html) else { return nil }
            let src = html[range].replacingOccurrences(of: "&amp;", with: "&")
            return seen.insert(src).inserted ? src : nil
        }
    }

    private static func check(_ url: URL) -> Bool {
        guard let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize, size <= maxFileBytes,
              let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil),
              image.width <= maxWidth, image.height <= maxHeight
        else { return false }
        let w = image.width, h = image.height
        var pixels = [UInt8](repeating: 255, count: w * h * 4)
        let drawn = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(data: buffer.baseAddress, width: w, height: h, bitsPerComponent: 8,
                                          bytesPerRow: w * 4, space: CGColorSpaceCreateDeviceRGB(),
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            else { return false }
            // Saydam pikseller beyaz kâğıt üstünde sayılır.
            let rect = CGRect(x: 0, y: 0, width: w, height: h)
            context.setFillColor(red: 1, green: 1, blue: 1, alpha: 1)
            context.fill(rect)
            context.draw(image, in: rect)
            return true
        }
        return drawn && isInk(pixels)
    }

    /// Renksiz ve çoğu beyaz mı? Pikseller RGBA. Fotoğraflar ve renkli şekiller elenir.
    static func isInk(_ rgba: [UInt8]) -> Bool {
        let total = rgba.count / 4
        var paper = 0, ink = 0, coloured = 0
        for i in stride(from: 0, to: total * 4, by: 4) {
            let hi = max(rgba[i], rgba[i + 1], rgba[i + 2])
            let lo = min(rgba[i], rgba[i + 1], rgba[i + 2])
            if hi - lo > 32 { coloured += 1 }
            if lo > 230 { paper += 1 }
            if hi < 128 { ink += 1 }
        }
        return total > 0 && Double(coloured) < Double(total) * 0.02 && Double(paper) > Double(total) * 0.5 && ink > 0
    }
}
