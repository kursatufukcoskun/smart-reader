import Foundation

/// Pakete eklenen yazı tiplerini (Bookerly) WebView'in okuyabileceği klasöre kopyalar.
enum FontInstaller {
    static let dir: URL = {
        let u = Paths.base.appendingPathComponent("Fonts", isDirectory: true)
        try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        return u
    }()

    private static let files: [(file: String, weight: Int, style: String)] = [
        ("BookerlyLCD_Rg", 400, "normal"),
        ("BookerlyLCD_Bd", 700, "normal"),
        ("BookerlyLCD_It", 400, "italic"),
        ("BookerlyLCD_BdIt", 700, "italic"),
    ]

    private static let literataFiles: [(file: String, style: String)] = [
        ("Literata-Regular", "normal"),
        ("Literata-Italic", "italic"),
    ]

    /// Uygulama açılırken bir kez çağrılır.
    static func install() {
        let fm = FileManager.default
        for name in files.map(\.file) + literataFiles.map(\.file) {
            let dest = dir.appendingPathComponent(name + ".ttf")
            if fm.fileExists(atPath: dest.path) { continue }
            let src = Bundle.main.url(forResource: name, withExtension: "ttf")
                ?? Bundle.main.url(forResource: name, withExtension: "ttf", subdirectory: "Fonts")
            if let src { try? fm.copyItem(at: src, to: dest) }
        }
    }

    /// Bookerly dosyaları yoksa boş döner (yazı tipi Georgia'ya düşer).
    static var bookerlyCSS: String {
        let bookerly = files.compactMap { f -> String? in
            let u = dir.appendingPathComponent(f.file + ".ttf")
            guard FileManager.default.fileExists(atPath: u.path) else { return nil }
            return "@font-face { font-family: 'BookerlyReader'; src: url('\(u.absoluteString)'); font-weight: \(f.weight); font-style: \(f.style); }"
        }
        let literata = literataFiles.compactMap { f -> String? in
            let u = dir.appendingPathComponent(f.file + ".ttf")
            guard FileManager.default.fileExists(atPath: u.path) else { return nil }
            return "@font-face { font-family: 'LiterataReader'; src: url('\(u.absoluteString)'); font-weight: 200 900; font-style: \(f.style); }"
        }
        return (bookerly + literata).joined(separator: "\n")
    }
}
