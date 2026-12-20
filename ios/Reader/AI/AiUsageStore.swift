import Foundation

struct AiUsageSummary {
    var requests: Int = 0
    var inputTokens: Int = 0
    var outputTokens: Int = 0
    var cacheReadTokens: Int = 0
    var costUsd: Double = 0

    var totalTokens: Int { inputTokens + outputTokens }

    static func + (lhs: AiUsageSummary, rhs: AiUsageSummary) -> AiUsageSummary {
        AiUsageSummary(
            requests: lhs.requests + rhs.requests,
            inputTokens: lhs.inputTokens + rhs.inputTokens,
            outputTokens: lhs.outputTokens + rhs.outputTokens,
            cacheReadTokens: lhs.cacheReadTokens + rhs.cacheReadTokens,
            costUsd: lhs.costUsd + rhs.costUsd
        )
    }
}

struct AiModelUsage: Identifiable {
    let key: String
    let summary: AiUsageSummary
    var id: String { key }
}

/// LLM API çağrılarının token ve tahmini USD maliyetini `ai-usage.json` dosyasında tutar.
final class AiUsageStore: ObservableObject, @unchecked Sendable {
    static let shared = AiUsageStore()

    @Published private(set) var revision: Int = 0

    private let lock = NSLock()
    private let url = Paths.base.appendingPathComponent("ai-usage.json")
    private var days: [String: [String: [String: Double]]] = [:]

    private init() {
        if let data = try? Data(contentsOf: url),
           let decoded = try? JSONDecoder().decode([String: [String: [String: Double]]].self, from: data) {
            days = decoded
        }
    }

    private func saveLocked() {
        if let data = try? JSONEncoder().encode(days) {
            try? data.write(to: url, options: .atomic)
        }
    }

    private static func dayKey(_ d: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: d)
    }

    private static func monthKey(_ d: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM"
        return f.string(from: d)
    }

    static func pricePerMillion(_ model: String) -> (Double, Double) {
        let m = model.lowercased()
        if m.contains("haiku") { return (0.80, 4.00) }
        if m.contains("sonnet") { return (3.00, 15.00) }
        if m.contains("opus") { return (15.00, 75.00) }
        if m.contains("fable") { return (3.00, 15.00) }
        if m.contains("flash-lite") { return (0.10, 0.40) }
        if m.contains("flash") { return (0.30, 2.50) }
        if m.contains("gemini") && m.contains("pro") { return (1.25, 10.00) }
        return (1.00, 4.00)
    }

    static func estimateUsd(model: String, inputTokens: Int, outputTokens: Int, cacheReadTokens: Int = 0) -> Double {
        let (inPrice, outPrice) = pricePerMillion(model)
        let cachePrice = inPrice * 0.1
        return (Double(inputTokens) * inPrice + Double(cacheReadTokens) * cachePrice + Double(outputTokens) * outPrice) / 1_000_000.0
    }

    func record(provider: String, model: String, inputTokens: Int, outputTokens: Int, cacheReadTokens: Int = 0) {
        guard inputTokens > 0 || outputTokens > 0 || cacheReadTokens > 0 else { return }
        let day = Self.dayKey(Date())
        let modelKey = "\(provider):\(model)"
        let usd = Self.estimateUsd(model: model, inputTokens: inputTokens, outputTokens: outputTokens, cacheReadTokens: cacheReadTokens)

        lock.lock()
        var dayMap = days[day] ?? [:]
        var cur = dayMap[modelKey] ?? ["req": 0, "in": 0, "out": 0, "cache": 0, "usd": 0]
        cur["req", default: 0] += 1
        cur["in", default: 0] += Double(inputTokens)
        cur["out", default: 0] += Double(outputTokens)
        cur["cache", default: 0] += Double(cacheReadTokens)
        cur["usd", default: 0] += usd
        dayMap[modelKey] = cur
        days[day] = dayMap
        saveLocked()
        lock.unlock()

        DispatchQueue.main.async { [weak self] in
            self?.revision += 1
        }
    }

    private func sumEntry(_ s: [String: Double]) -> AiUsageSummary {
        AiUsageSummary(
            requests: Int(s["req"] ?? 0),
            inputTokens: Int(s["in"] ?? 0),
            outputTokens: Int(s["out"] ?? 0),
            cacheReadTokens: Int(s["cache"] ?? 0),
            costUsd: s["usd"] ?? 0
        )
    }

    var todaySummary: AiUsageSummary {
        lock.lock(); defer { lock.unlock() }
        guard let dayMap = days[Self.dayKey(Date())] else { return AiUsageSummary() }
        return dayMap.values.reduce(AiUsageSummary()) { $0 + sumEntry($1) }
    }

    var monthSummary: AiUsageSummary {
        lock.lock(); defer { lock.unlock() }
        let prefix = Self.monthKey(Date())
        var acc = AiUsageSummary()
        for (d, models) in days where d.hasPrefix(prefix) {
            for s in models.values { acc = acc + sumEntry(s) }
        }
        return acc
    }

    var totalSummary: AiUsageSummary {
        lock.lock(); defer { lock.unlock() }
        var acc = AiUsageSummary()
        for models in days.values {
            for s in models.values { acc = acc + sumEntry(s) }
        }
        return acc
    }

    var modelBreakdownThisMonth: [AiModelUsage] {
        lock.lock(); defer { lock.unlock() }
        let prefix = Self.monthKey(Date())
        var agg: [String: AiUsageSummary] = [:]
        for (d, models) in days where d.hasPrefix(prefix) {
            for (k, s) in models {
                agg[k] = (agg[k] ?? AiUsageSummary()) + sumEntry(s)
            }
        }
        return agg.map { AiModelUsage(key: $0.key, summary: $0.value) }.sorted { $0.summary.costUsd > $1.summary.costUsd }
    }

    func reset() {
        lock.lock()
        days = [:]
        saveLocked()
        lock.unlock()
        DispatchQueue.main.async { [weak self] in
            self?.revision += 1
        }
    }

    static func formatTokens(_ n: Int) -> String {
        if n >= 1_000_000 { return String(format: "%.2fM", Double(n) / 1_000_000.0) }
        if n >= 1_000 { return String(format: "%.1fK", Double(n) / 1_000.0) }
        return "\(n)"
    }

    static func formatUsd(_ usd: Double) -> String {
        if usd == 0 { return "$0.00" }
        if usd < 0.01 { return String(format: "$%.4f", usd) }
        return String(format: "$%.2f", usd)
    }
}
