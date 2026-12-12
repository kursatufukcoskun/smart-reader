package com.kursat.reader.model

import kotlin.math.exp
import kotlin.math.max
import kotlin.math.min
import kotlin.math.pow
import kotlin.math.roundToInt

/**
 * FSRS-4.5 aralıklı tekrar algoritması (Free Spaced Repetition Scheduler); Linux sürümüyle birebir aynı.
 * Kart durumu: kararlılık (stability, gün) ve zorluk (difficulty, 1–10). Hatırlanma olasılığı R(t, S) = (1 + F·t/S)^-0.5.
 */
object Fsrs {
    private val w = doubleArrayOf(0.4872, 1.4003, 3.7145, 13.8206, 5.1618, 1.2298, 0.8975, 0.031, 1.6474, 0.1367, 1.0461, 2.1072, 0.0793, 0.3246, 1.587, 0.2272, 2.8755)
    private const val DECAY = -0.5
    private const val FACTOR = 19.0 / 81.0

    /** Hedeflenen hatırlama oranı: aralık, bu orana inene kadar geçen süredir. */
    const val DEFAULT_RETENTION = 0.9

    data class Result(val stability: Double, val difficulty: Double, val intervalDays: Double, val relearn: Boolean)

    fun clampD(d: Double) = d.coerceIn(1.0, 10.0)

    fun retrievability(elapsedDays: Double, stability: Double): Double =
        (1 + FACTOR * max(0.0, elapsedDays) / max(stability, 0.01)).pow(DECAY)

    /** Verilen kararlılık için, hedef hatırlama oranına karşılık gelen aralık (gün). */
    fun interval(stability: Double, retention: Double = DEFAULT_RETENTION): Double =
        max(1.0, stability / FACTOR * (retention.pow(1 / DECAY) - 1))

    fun initialStability(grade: Int) = max(0.1, w[grade - 1])
    fun initialDifficulty(grade: Int) = clampD(w[4] - (grade - 3) * w[5])

    fun nextDifficulty(d: Double, grade: Int): Double {
        val next = d - w[6] * (grade - 3)
        // Ortalamaya dönüş: zorluk, "Biliyorum" için başlangıç değerine doğru çekilir.
        return clampD(w[7] * initialDifficulty(3) + (1 - w[7]) * next)
    }

    fun nextRecallStability(d: Double, s: Double, r: Double, grade: Int): Double {
        val hardPenalty = if (grade == 2) w[15] else 1.0
        val easyBonus = if (grade == 4) w[16] else 1.0
        return s * (1 + exp(w[8]) * (11 - d) * s.pow(-w[9]) * (exp((1 - r) * w[10]) - 1) * hardPenalty * easyBonus)
    }

    fun nextForgetStability(d: Double, s: Double, r: Double): Double =
        w[11] * d.pow(-w[12]) * ((s + 1).pow(w[13]) - 1) * exp((1 - r) * w[14])

    /** Bir tekrar sonrası yeni durum. [grade]: 1 Bilmiyorum, 2 Zor, 3 Biliyorum, 4 Kolay. Durum null ise kart ilk kez görülüyor. */
    fun review(grade: Int, stability: Double?, difficulty: Double?, elapsedDays: Double, retention: Double = DEFAULT_RETENTION): Result {
        if (stability == null || difficulty == null) {
            val s = initialStability(grade)
            return Result(s, initialDifficulty(grade), if (grade == 1) 0.0 else interval(s, retention), grade == 1)
        }
        val r = retrievability(elapsedDays, stability)
        val nd = nextDifficulty(difficulty, grade)
        if (grade == 1) {
            val s = min(nextForgetStability(difficulty, stability, r), stability)
            return Result(max(0.1, s), nd, 0.0, true)
        }
        val s = nextRecallStability(difficulty, stability, r, grade)
        var days = interval(s, retention)
        if (grade == 2) days = max(1.0, min(days, stability * 1.2))
        return Result(s, nd, days, false)
    }

    /** Eski Leitner kutusundan (0–5) başlangıç kararlılığı. */
    fun stabilityFromBox(box: Int): Double = doubleArrayOf(0.4, 1.0, 3.0, 7.0, 16.0, 35.0)[box.coerceIn(0, 5)]

    /** Yeni aralıktan eski istemcilerin göreceği Leitner kutusu (senkron uyumluluğu için). */
    fun boxFromInterval(days: Double): Int = when {
        days < 1 -> 0
        days < 3 -> 1
        days < 7 -> 2
        days < 16 -> 3
        days < 35 -> 4
        else -> 5
    }

    /** Düğmelerin altında gösterilen aralık metni ("10 dk", "3 g", "2 ay"). */
    fun intervalText(days: Double): String = when {
        days <= 0 -> "10 dk"
        days < 30 -> "${days.roundToInt()} g"
        days < 365 -> "${(days / 30).roundToInt()} ay"
        else -> "%.1f yıl".format(days / 365)
    }
}
