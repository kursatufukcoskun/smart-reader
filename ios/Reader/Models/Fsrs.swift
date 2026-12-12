import Foundation

/// FSRS-4.5 aralıklı tekrar algoritması (Free Spaced Repetition Scheduler); Linux ve Android sürümleriyle birebir aynı.
/// Kart durumu: kararlılık (stability, gün) ve zorluk (difficulty, 1–10). Hatırlanma olasılığı R(t, S) = (1 + F·t/S)^-0.5.
enum Fsrs {
    private static let w: [Double] = [0.4872, 1.4003, 3.7145, 13.8206, 5.1618, 1.2298, 0.8975, 0.031, 1.6474, 0.1367, 1.0461, 2.1072, 0.0793, 0.3246, 1.587, 0.2272, 2.8755]
    private static let decay = -0.5
    private static let factor = 19.0 / 81.0

    /// Hedeflenen hatırlama oranı: aralık, bu orana inene kadar geçen süredir.
    static let defaultRetention = 0.9

    struct Result {
        var stability: Double
        var difficulty: Double
        var intervalDays: Double
        var relearn: Bool
    }

    static func clampD(_ d: Double) -> Double { min(10, max(1, d)) }

    static func retrievability(elapsedDays: Double, stability: Double) -> Double {
        pow(1 + factor * max(0, elapsedDays) / max(stability, 0.01), decay)
    }

    /// Verilen kararlılık için, hedef hatırlama oranına karşılık gelen aralık (gün).
    static func interval(stability: Double, retention: Double = defaultRetention) -> Double {
        max(1, stability / factor * (pow(retention, 1 / decay) - 1))
    }

    static func initialStability(_ grade: Int) -> Double { max(0.1, w[grade - 1]) }
    static func initialDifficulty(_ grade: Int) -> Double { clampD(w[4] - Double(grade - 3) * w[5]) }

    static func nextDifficulty(_ d: Double, grade: Int) -> Double {
        let next = d - w[6] * Double(grade - 3)
        // Ortalamaya dönüş: zorluk, "Biliyorum" için başlangıç değerine doğru çekilir.
        return clampD(w[7] * initialDifficulty(3) + (1 - w[7]) * next)
    }

    static func nextRecallStability(d: Double, s: Double, r: Double, grade: Int) -> Double {
        let hardPenalty = grade == 2 ? w[15] : 1.0
        let easyBonus = grade == 4 ? w[16] : 1.0
        return s * (1 + exp(w[8]) * (11 - d) * pow(s, -w[9]) * (exp((1 - r) * w[10]) - 1) * hardPenalty * easyBonus)
    }

    static func nextForgetStability(d: Double, s: Double, r: Double) -> Double {
        w[11] * pow(d, -w[12]) * (pow(s + 1, w[13]) - 1) * exp((1 - r) * w[14])
    }

    /// Bir tekrar sonrası yeni durum. grade: 1 Bilmiyorum, 2 Zor, 3 Biliyorum, 4 Kolay. Durum nil ise kart ilk kez görülüyor.
    static func review(grade: Int, stability: Double?, difficulty: Double?, elapsedDays: Double,
                       retention: Double = defaultRetention) -> Result {
        guard let stability, let difficulty else {
            let s = initialStability(grade)
            return Result(stability: s, difficulty: initialDifficulty(grade),
                          intervalDays: grade == 1 ? 0 : interval(stability: s, retention: retention), relearn: grade == 1)
        }
        let r = retrievability(elapsedDays: elapsedDays, stability: stability)
        let nd = nextDifficulty(difficulty, grade: grade)
        if grade == 1 {
            let s = min(nextForgetStability(d: difficulty, s: stability, r: r), stability)
            return Result(stability: max(0.1, s), difficulty: nd, intervalDays: 0, relearn: true)
        }
        let s = nextRecallStability(d: difficulty, s: stability, r: r, grade: grade)
        var days = interval(stability: s, retention: retention)
        if grade == 2 { days = max(1, min(days, stability * 1.2)) }
        return Result(stability: s, difficulty: nd, intervalDays: days, relearn: false)
    }

    /// Eski Leitner kutusundan (0–5) başlangıç kararlılığı.
    static func stability(fromBox box: Int) -> Double { [0.4, 1.0, 3.0, 7.0, 16.0, 35.0][min(5, max(0, box))] }

    /// Yeni aralıktan eski istemcilerin göreceği Leitner kutusu (senkron uyumluluğu için).
    static func box(fromInterval days: Double) -> Int {
        switch days {
        case ..<1: return 0
        case ..<3: return 1
        case ..<7: return 2
        case ..<16: return 3
        case ..<35: return 4
        default: return 5
        }
    }

    /// Düğmelerin altında gösterilen aralık metni ("10 dk", "3 g", "2 ay").
    static func intervalText(_ days: Double) -> String {
        if days <= 0 { return "10 dk" }
        if days < 30 { return "\(Int(days.rounded())) g" }
        if days < 365 { return "\(Int((days / 30).rounded())) ay" }
        return String(format: "%.1f yıl", days / 365)
    }
}
