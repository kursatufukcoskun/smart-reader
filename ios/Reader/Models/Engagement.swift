import Foundation

/// Okurken sıkılmayı/zorlanmayı fark eden ve ara soru zamanını sayan saf mantık (arayüzden bağımsız, test edilebilir).
/// Linux `engagement.dart` ve Android `Engagement.kt` ile aynı eşikler.
enum StruggleKind {
    /// Okuma hızı alışılmışın çok üstünde: göz gezdiriliyor.
    case skimming
    /// Kısa sürede birkaç kez geri dönüldü: kısım zor.
    case rereading
    /// Etkin olunduğu halde ilerleme çok yavaş.
    case slow
}

struct EngagementMonitor {
    static let idleGap: TimeInterval = 120
    static let window: TimeInterval = 180
    static let skimWindow: TimeInterval = 60
    static let cooldown: TimeInterval = 8 * 60
    static let maxPerSession = 3

    private struct Sample { let t: Date; let pos: Double }

    private var samples: [Sample] = []
    private var backs: [Date] = []
    private var lastFired: Date?
    private var fired = 0

    /// Bölüm değişimi, içindekilerden atlama vb.: örnekler sıfırlanır (geri dönüş sayılmaz).
    mutating func jumped() {
        samples.removeAll()
        backs.removeAll()
    }

    /// Öneri kapatıldı ya da kullanıldı: bekleme süresi yeniden başlar.
    mutating func acknowledged(_ t: Date) { lastFired = t }

    /// Yeni konum örneği. `wpm`: okurun alışılmış hızı. Bir işaret varsa döner (bekleme süresi ve oturum sınırı uygulanır).
    mutating func record(_ t: Date, pos: Double, wpm: Double) -> StruggleKind? {
        if let last = samples.last {
            if t.timeIntervalSince(last.t) >= Self.idleGap {
                jumped()
            } else {
                let d = pos - last.pos
                // Küçük geri adımlar yeniden okumadır; büyük geri sıçramalar atlamadır.
                if d < -15 && d > -600 { backs.append(t) }
                if abs(d) > 3000 { jumped() }
            }
        }
        samples.append(Sample(t: t, pos: pos))
        samples.removeAll { t.timeIntervalSince($0.t) > Self.window }
        backs.removeAll { t.timeIntervalSince($0) > Self.window }

        guard let kind = detect(t, wpm: max(wpm, 80)) else { return nil }
        guard fired < Self.maxPerSession else { return nil }
        if let lf = lastFired, t.timeIntervalSince(lf) < Self.cooldown { return nil }
        lastFired = t
        fired += 1
        samples.removeAll()
        backs.removeAll()
        return kind
    }

    private func detect(_ t: Date, wpm: Double) -> StruggleKind? {
        if backs.count >= 3 { return .rereading }
        guard samples.count >= 2, let first = samples.first, let last = samples.last else { return nil }
        let span = floor(last.t.timeIntervalSince(first.t))

        // Göz gezdirme: son 60 sn içinde alışılmış hızın 2.5 katından fazla ilerleme.
        let recent = samples.filter { t.timeIntervalSince($0.t) <= Self.skimWindow }
        if recent.count >= 2, let rf = recent.first, let rl = recent.last {
            let rs = floor(rl.t.timeIntervalSince(rf.t))
            let rd = rl.pos - rf.pos
            if rs >= 40 && rd >= 400 && rd > 2.5 * wpm * rs / 60 { return .skimming }
        }

        // Yavaş: en az 150 sn etkin, beklenenin %25'inden az ilerleme.
        if span >= 150 {
            let d = last.pos - first.pos
            if d < 0.25 * wpm * span / 60 { return .slow }
        }
        return nil
    }
}

/// Ara soru için okunan kelimeleri sayar; `every` kelimede bir `true` döner.
struct CheckpointCounter {
    var every: Int
    private(set) var accumulated: Double = 0
    private var last: Double?

    init(every: Int) { self.every = every }

    mutating func record(_ pos: Double) -> Bool {
        let l = last
        last = pos
        guard let l, every > 0 else { return false }
        let d = pos - l
        if d > 0 && d <= 1500 { accumulated += d }
        if accumulated >= Double(every) {
            accumulated = 0
            return true
        }
        return false
    }

    mutating func jumped(_ pos: Double) { last = pos }
}

/// İyi bırakma yeri önerisi: odak süresi biterken en yakın doğal ara (sahne arası / başlık / bölüm sonu).
enum StopAdvice {
    /// Ara, kalan süre içinde: orada bırakmak iyi.
    case withinTime
    /// Ara biraz ileride: süreyi uzatmayı öner.
    case extend
    /// Ara uzakta: kaldığın yeri işaretlemeyi öner.
    case far
}

struct StopHint: Equatable {
    let advice: StopAdvice
    let seconds: Double
    let isChapterEnd: Bool
    let extendMinutes: Int
}

/// `breakSeconds`: sonraki sahne arası/başlığa okuma süresi (yoksa nil); `chapterSeconds`: bölüm sonuna süre.
func planStop(breakSeconds: Double?, chapterSeconds: Double, remainingSeconds: Int) -> StopHint {
    let useBreak = breakSeconds.map { $0 < chapterSeconds } ?? false
    let secs = useBreak ? breakSeconds! : chapterSeconds
    if secs <= Double(remainingSeconds + 20) { return StopHint(advice: .withinTime, seconds: secs, isChapterEnd: !useBreak, extendMinutes: 0) }
    let extra = Int(ceil((secs - Double(remainingSeconds)) / 60))
    if extra <= 10 { return StopHint(advice: .extend, seconds: secs, isChapterEnd: !useBreak, extendMinutes: max(extra, 1)) }
    return StopHint(advice: .far, seconds: secs, isChapterEnd: !useBreak, extendMinutes: 0)
}
