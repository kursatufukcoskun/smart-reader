import Foundation

/// Senkronun ilerlemesi. Önce küçük veri dosyaları (vurgu, kelime, konum…), sonra kitap dosyaları aktarılır;
/// yüzde her aşama için ayrı hesaplanır.
struct SyncProgress: Equatable {
    var label: String
    /// 0...1
    var fraction: Double

    var percent: Int { Int(min(1, max(0, fraction)) * 100) }
    var text: String { "\(label) %\(percent)" }

    /// Veri aşaması: `done` / `total` dosya. Bitene kadar %100 gösterilmez.
    static func data(_ done: Int, of total: Int) -> SyncProgress {
        SyncProgress(label: "Senkronlanıyor", fraction: total <= 0 ? 0 : min(0.99, max(0, Double(done) / Double(total))))
    }

    /// Kitap aşaması: `index` (0'dan) sıradaki dosya, `part` o dosyanın aktarılan oranı.
    static func books(_ index: Int, of total: Int, part: Double) -> SyncProgress {
        let n = max(1, total)
        return SyncProgress(label: "Kitaplar yükleniyor (\(min(n, max(1, index + 1)))/\(n))",
                            fraction: min(1, max(0, (Double(index) + min(1, max(0, part))) / Double(n))))
    }
}

/// URLSession aktarımının oranını (0...1) bildirir; görev başına bir tane kullanılır.
final class TransferProgress: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
    private let onChange: @MainActor (Double) -> Void
    private var observation: NSKeyValueObservation?

    init(_ onChange: @escaping @MainActor (Double) -> Void) { self.onChange = onChange }

    func urlSession(_ session: URLSession, didCreateTask task: URLSessionTask) {
        guard task is URLSessionDownloadTask else { return }
        observation = task.progress.observe(\.fractionCompleted) { [onChange] p, _ in
            let f = p.fractionCompleted
            Task { @MainActor in onChange(f) }
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didSendBodyData bytesSent: Int64,
                    totalBytesSent: Int64, totalBytesExpectedToSend: Int64) {
        guard totalBytesExpectedToSend > 0 else { return }
        let f = Double(totalBytesSent) / Double(totalBytesExpectedToSend)
        Task { @MainActor [onChange] in onChange(f) }
    }
}
