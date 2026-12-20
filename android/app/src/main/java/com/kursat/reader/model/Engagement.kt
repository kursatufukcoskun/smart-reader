package com.kursat.reader.model

import kotlin.math.ceil
import kotlin.math.max

/**
 * Okurken sıkılmayı/zorlanmayı fark eden ve ara soru zamanını sayan saf mantık (arayüzden bağımsız, test edilebilir).
 * Linux `engagement.dart` ve iOS `Engagement.swift` ile aynı eşikler. Zamanlar milisaniye.
 */
enum class StruggleKind {
    /** Okuma hızı alışılmışın çok üstünde: göz gezdiriliyor. */
    skimming,
    /** Kısa sürede birkaç kez geri dönüldü: kısım zor. */
    rereading,
    /** Etkin olunduğu halde ilerleme çok yavaş. */
    slow
}

class EngagementMonitor {
    companion object {
        const val IDLE_GAP_MS = 120_000L
        const val WINDOW_MS = 180_000L
        const val SKIM_WINDOW_MS = 60_000L
        const val COOLDOWN_MS = 8 * 60_000L
        const val MAX_PER_SESSION = 3
    }

    private data class Sample(val t: Long, val pos: Double)

    private val samples = ArrayList<Sample>()
    private val backs = ArrayList<Long>()
    private var lastFired: Long? = null
    private var fired = 0

    /** Bölüm değişimi, içindekilerden atlama vb.: örnekler sıfırlanır (geri dönüş sayılmaz). */
    fun jumped() {
        samples.clear()
        backs.clear()
    }

    /** Öneri kapatıldı ya da kullanıldı: bekleme süresi yeniden başlar. */
    fun acknowledged(t: Long) {
        lastFired = t
    }

    /** Yeni konum örneği. [wpm]: okurun alışılmış hızı. Bir işaret varsa döner (bekleme süresi ve oturum sınırı uygulanır). */
    fun record(t: Long, pos: Double, wpm: Double): StruggleKind? {
        samples.lastOrNull()?.let { last ->
            if (t - last.t >= IDLE_GAP_MS) {
                jumped()
            } else {
                val d = pos - last.pos
                // Küçük geri adımlar yeniden okumadır; büyük geri sıçramalar atlamadır.
                if (d < -15 && d > -600) backs.add(t)
                if (kotlin.math.abs(d) > 3000) jumped()
            }
        }
        samples.add(Sample(t, pos))
        samples.removeAll { t - it.t > WINDOW_MS }
        backs.removeAll { t - it > WINDOW_MS }

        val kind = detect(t, max(wpm, 80.0)) ?: return null
        if (fired >= MAX_PER_SESSION) return null
        val lf = lastFired
        if (lf != null && t - lf < COOLDOWN_MS) return null
        lastFired = t
        fired++
        samples.clear()
        backs.clear()
        return kind
    }

    private fun detect(t: Long, wpm: Double): StruggleKind? {
        if (backs.size >= 3) return StruggleKind.rereading
        if (samples.size < 2) return null
        val first = samples.first()
        val last = samples.last()
        val span = (last.t - first.t) / 1000

        // Göz gezdirme: son 60 sn içinde alışılmış hızın 2.5 katından fazla ilerleme.
        val recent = samples.filter { t - it.t <= SKIM_WINDOW_MS }
        if (recent.size >= 2) {
            val rs = (recent.last().t - recent.first().t) / 1000
            val rd = recent.last().pos - recent.first().pos
            if (rs >= 40 && rd >= 400 && rd > 2.5 * wpm * rs / 60.0) return StruggleKind.skimming
        }

        // Yavaş: en az 150 sn etkin, beklenenin %25'inden az ilerleme.
        if (span >= 150) {
            val d = last.pos - first.pos
            if (d < 0.25 * wpm * span / 60.0) return StruggleKind.slow
        }
        return null
    }
}

/** Ara soru için okunan kelimeleri sayar; [every] kelimede bir `true` döner. */
class CheckpointCounter(var every: Int) {
    var accumulated: Double = 0.0
        private set
    private var last: Double? = null

    fun record(pos: Double): Boolean {
        val l = last
        last = pos
        if (l == null || every <= 0) return false
        val d = pos - l
        if (d > 0 && d <= 1500) accumulated += d
        if (accumulated >= every) {
            accumulated = 0.0
            return true
        }
        return false
    }

    fun jumped(pos: Double) {
        last = pos
    }
}

/** İyi bırakma yeri önerisi: odak süresi biterken en yakın doğal ara (sahne arası / başlık / bölüm sonu). */
enum class StopAdvice {
    /** Ara, kalan süre içinde: orada bırakmak iyi. */
    withinTime,
    /** Ara biraz ileride: süreyi uzatmayı öner. */
    extend,
    /** Ara uzakta: kaldığın yeri işaretlemeyi öner. */
    far
}

data class StopHint(val advice: StopAdvice, val seconds: Double, val isChapterEnd: Boolean, val extendMinutes: Int)

/** [breakSeconds]: sonraki sahne arası/başlığa okuma süresi (yoksa null); [chapterSeconds]: bölüm sonuna süre. */
fun planStop(breakSeconds: Double?, chapterSeconds: Double, remainingSeconds: Int): StopHint {
    val useBreak = breakSeconds != null && breakSeconds < chapterSeconds
    val secs = if (useBreak) breakSeconds!! else chapterSeconds
    if (secs <= remainingSeconds + 20) return StopHint(StopAdvice.withinTime, secs, !useBreak, 0)
    val extra = ceil((secs - remainingSeconds) / 60.0).toInt()
    if (extra <= 10) return StopHint(StopAdvice.extend, secs, !useBreak, max(extra, 1))
    return StopHint(StopAdvice.far, secs, !useBreak, 0)
}
