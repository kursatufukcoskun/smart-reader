package com.kursat.reader.ai

import com.kursat.reader.model.Paths
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import org.json.JSONObject
import java.io.File
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

data class AiUsageSummary(
    val requests: Int = 0,
    val inputTokens: Int = 0,
    val outputTokens: Int = 0,
    val cacheReadTokens: Int = 0,
    val costUsd: Double = 0.0
) {
    val totalTokens: Int get() = inputTokens + outputTokens

    operator fun plus(o: AiUsageSummary) = AiUsageSummary(
        requests = requests + o.requests,
        inputTokens = inputTokens + o.inputTokens,
        outputTokens = outputTokens + o.outputTokens,
        cacheReadTokens = cacheReadTokens + o.cacheReadTokens,
        costUsd = costUsd + o.costUsd
    )
}

data class AiModelUsage(val key: String, val summary: AiUsageSummary)

/**
 * LLM API çağrılarının token ve tahmini USD maliyetini `ai-usage.json` dosyasında tutar.
 */
object AiUsageStore {
    private val file: File get() = File(Paths.base, "ai-usage.json")
    private val dayFmt = SimpleDateFormat("yyyy-MM-dd", Locale.US)
    private val monthFmt = SimpleDateFormat("yyyy-MM", Locale.US)

    private var loaded = false
    private val days = mutableMapOf<String, MutableMap<String, MutableMap<String, Double>>>()

    private val _revision = MutableStateFlow(0)
    val revision: StateFlow<Int> = _revision.asStateFlow()

    @Synchronized
    private fun ensureLoaded() {
        if (loaded) return
        loaded = true
        try {
            if (!file.exists()) return
            val root = JSONObject(file.readText())
            val dKeys = root.keys()
            while (dKeys.hasNext()) {
                val dk = dKeys.next()
                val modelsObj = root.optJSONObject(dk) ?: continue
                val mMap = mutableMapOf<String, MutableMap<String, Double>>()
                val mKeys = modelsObj.keys()
                while (mKeys.hasNext()) {
                    val mk = mKeys.next()
                    val s = modelsObj.optJSONObject(mk) ?: continue
                    mMap[mk] = mutableMapOf(
                        "req" to s.optDouble("req", 0.0),
                        "in" to s.optDouble("in", 0.0),
                        "out" to s.optDouble("out", 0.0),
                        "cache" to s.optDouble("cache", 0.0),
                        "usd" to s.optDouble("usd", 0.0)
                    )
                }
                if (mMap.isNotEmpty()) days[dk] = mMap
            }
        } catch (_: Exception) {
        }
    }

    @Synchronized
    private fun saveLocked() {
        try {
            val root = JSONObject()
            for ((dk, models) in days) {
                val mObj = JSONObject()
                for ((mk, stats) in models) {
                    val sObj = JSONObject()
                    for ((k, v) in stats) sObj.put(k, v)
                    mObj.put(mk, sObj)
                }
                root.put(dk, mObj)
            }
            file.parentFile?.mkdirs()
            file.writeText(root.toString())
        } catch (_: Exception) {
        }
    }

    fun pricePerMillion(model: String): Pair<Double, Double> {
        val m = model.lowercase(Locale.US)
        return when {
            "haiku" in m -> 0.80 to 4.00
            "sonnet" in m -> 3.00 to 15.00
            "opus" in m -> 15.00 to 75.00
            "fable" in m -> 3.00 to 15.00
            "flash-lite" in m -> 0.10 to 0.40
            "flash" in m -> 0.30 to 2.50
            "gemini" in m && "pro" in m -> 1.25 to 10.00
            else -> 1.00 to 4.00
        }
    }

    fun estimateUsd(model: String, inputTokens: Int, outputTokens: Int, cacheReadTokens: Int = 0): Double {
        val (inPrice, outPrice) = pricePerMillion(model)
        val cachePrice = inPrice * 0.1
        return (inputTokens * inPrice + cacheReadTokens * cachePrice + outputTokens * outPrice) / 1_000_000.0
    }

    fun record(provider: String, model: String, inputTokens: Int, outputTokens: Int, cacheReadTokens: Int = 0) {
        if (inputTokens <= 0 && outputTokens <= 0 && cacheReadTokens <= 0) return
        val day = dayFmt.format(Date())
        val modelKey = "$provider:$model"
        val usd = estimateUsd(model, inputTokens, outputTokens, cacheReadTokens)
        synchronized(this) {
            ensureLoaded()
            val dayMap = days.getOrPut(day) { mutableMapOf() }
            val cur = dayMap.getOrPut(modelKey) {
                mutableMapOf("req" to 0.0, "in" to 0.0, "out" to 0.0, "cache" to 0.0, "usd" to 0.0)
            }
            cur["req"] = (cur["req"] ?: 0.0) + 1.0
            cur["in"] = (cur["in"] ?: 0.0) + inputTokens
            cur["out"] = (cur["out"] ?: 0.0) + outputTokens
            cur["cache"] = (cur["cache"] ?: 0.0) + cacheReadTokens
            cur["usd"] = (cur["usd"] ?: 0.0) + usd
            saveLocked()
        }
        _revision.value += 1
    }

    private fun sumEntry(s: Map<String, Double>) = AiUsageSummary(
        requests = (s["req"] ?: 0.0).toInt(),
        inputTokens = (s["in"] ?: 0.0).toInt(),
        outputTokens = (s["out"] ?: 0.0).toInt(),
        cacheReadTokens = (s["cache"] ?: 0.0).toInt(),
        costUsd = s["usd"] ?: 0.0
    )

    @Synchronized
    fun todaySummary(): AiUsageSummary {
        ensureLoaded()
        val dayMap = days[dayFmt.format(Date())] ?: return AiUsageSummary()
        return dayMap.values.fold(AiUsageSummary()) { acc, s -> acc + sumEntry(s) }
    }

    @Synchronized
    fun monthSummary(): AiUsageSummary {
        ensureLoaded()
        val prefix = monthFmt.format(Date())
        var acc = AiUsageSummary()
        for ((d, models) in days) {
            if (!d.startsWith(prefix)) continue
            for (s in models.values) acc += sumEntry(s)
        }
        return acc
    }

    @Synchronized
    fun totalSummary(): AiUsageSummary {
        ensureLoaded()
        var acc = AiUsageSummary()
        for (models in days.values) {
            for (s in models.values) acc += sumEntry(s)
        }
        return acc
    }

    @Synchronized
    fun modelBreakdownThisMonth(): List<AiModelUsage> {
        ensureLoaded()
        val prefix = monthFmt.format(Date())
        val agg = mutableMapOf<String, AiUsageSummary>()
        for ((d, models) in days) {
            if (!d.startsWith(prefix)) continue
            for ((k, s) in models) agg[k] = (agg[k] ?: AiUsageSummary()) + sumEntry(s)
        }
        return agg.entries.map { AiModelUsage(it.key, it.value) }.sortedByDescending { it.summary.costUsd }
    }

    fun reset() {
        synchronized(this) {
            loaded = true
            days.clear()
            saveLocked()
        }
        _revision.value += 1
    }

    fun formatTokens(n: Int): String = when {
        n >= 1_000_000 -> String.format(Locale.US, "%.2fM", n / 1_000_000.0)
        n >= 1_000 -> String.format(Locale.US, "%.1fK", n / 1_000.0)
        else -> "$n"
    }

    fun formatUsd(usd: Double): String = when {
        usd == 0.0 -> "$0.00"
        usd < 0.01 -> String.format(Locale.US, "$%.4f", usd)
        else -> String.format(Locale.US, "$%.2f", usd)
    }
}
