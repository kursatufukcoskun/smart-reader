package com.kursat.reader

import com.kursat.reader.model.Fsrs
import org.junit.Assert.*
import org.junit.Test

class FsrsTest {
    @Test
    fun firstReviewAndInterval() {
        val again = Fsrs.review(1, null, null, 0.0)
        assertTrue(again.relearn)
        assertEquals(0.0, again.intervalDays, 0.0)
        val good = Fsrs.review(3, null, null, 0.0)
        val easy = Fsrs.review(4, null, null, 0.0)
        assertEquals(3.7145, good.stability, 1e-6)
        assertTrue(easy.stability > good.stability)
        assertTrue(easy.difficulty < good.difficulty)
        assertEquals(good.stability, good.intervalDays, 0.01) // %90 hedefte aralık = kararlılık
    }

    @Test
    fun successfulReviewsGrowIntervals() {
        var s = Fsrs.review(3, null, null, 0.0)
        var prev = s.intervalDays
        repeat(4) {
            s = Fsrs.review(3, s.stability, s.difficulty, s.intervalDays)
            assertTrue(s.intervalDays > prev)
            prev = s.intervalDays
        }
        val hard = Fsrs.review(2, 10.0, 5.0, 10.0)
        val good = Fsrs.review(3, 10.0, 5.0, 10.0)
        val easy = Fsrs.review(4, 10.0, 5.0, 10.0)
        assertTrue(hard.intervalDays < good.intervalDays)
        assertTrue(good.intervalDays < easy.intervalDays)
    }

    @Test
    fun forgettingLowersStability() {
        val r = Fsrs.review(1, 30.0, 5.0, 30.0)
        assertTrue(r.relearn)
        assertTrue(r.stability < 30.0)
        assertEquals(1.0, Fsrs.retrievability(0.0, 5.0), 1e-9)
        assertEquals(0.9, Fsrs.retrievability(5.0, 5.0), 1e-6)
    }

    @Test
    fun leitnerBoxMapping() {
        assertEquals(listOf(0, 1, 2, 3, 4, 5), listOf(0.0, 1.0, 3.0, 7.0, 16.0, 40.0).map { Fsrs.boxFromInterval(it) })
    }
}
