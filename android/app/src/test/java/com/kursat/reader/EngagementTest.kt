package com.kursat.reader

import com.kursat.reader.model.CheckpointCounter
import com.kursat.reader.model.EngagementMonitor
import com.kursat.reader.model.StopAdvice
import com.kursat.reader.model.StruggleKind
import com.kursat.reader.model.planStop
import org.junit.Assert.*
import org.junit.Test

/** Linux `engagement_test.dart` ile aynı senaryolar. */
class EngagementTest {
    private fun at(s: Int): Long = 1_000_000L + s * 1000L

    @Test
    fun normalReadingNoSignal() {
        val m = EngagementMonitor()
        for (i in 0..40) assertNull(m.record(at(i * 15), 1000 + i * 50.0, 200.0))
    }

    @Test
    fun skimmingDetected() {
        val m = EngagementMonitor()
        var got: StruggleKind? = null
        var i = 0
        while (i <= 5 && got == null) {
            got = m.record(at(i * 15), i * 300.0, 200.0)
            i++
        }
        assertEquals(StruggleKind.skimming, got)
    }

    @Test
    fun threeBacksAreRereading() {
        val m = EngagementMonitor()
        val pos = listOf(1000.0, 1060.0, 1000.0, 1060.0, 1000.0, 1060.0)
        pos.forEachIndexed { i, p -> assertNull(m.record(at(i * 10), p, 200.0)) }
        assertEquals(StruggleKind.rereading, m.record(at(60), 1000.0, 200.0))
    }

    @Test
    fun bigJumpBackIsNotRereading() {
        val m = EngagementMonitor()
        for (i in 0 until 4) {
            m.record(at(i * 20), 5000.0, 200.0)
            assertNull(m.record(at(i * 20 + 10), 1000.0, 200.0))
        }
    }

    @Test
    fun slowProgress() {
        val m = EngagementMonitor()
        var got: StruggleKind? = null
        var i = 0
        while (i <= 12 && got == null) {
            got = m.record(at(i * 15), 1000 + i * 5.0, 200.0)
            i++
        }
        assertEquals(StruggleKind.slow, got)
    }

    @Test
    fun idleResetsWindow() {
        val m = EngagementMonitor()
        assertNull(m.record(at(0), 1000.0, 200.0))
        assertNull(m.record(at(600), 1005.0, 200.0))
        assertNull(m.record(at(615), 1050.0, 200.0))
    }

    @Test
    fun cooldownAndSessionLimit() {
        val m = EngagementMonitor()
        var fired = 0
        var t = 0
        var pos = 0.0
        repeat(240) {
            t += 15
            pos += 300
            if (m.record(at(t), pos, 200.0) != null) fired++
        }
        assertEquals(EngagementMonitor.MAX_PER_SESSION, fired)
    }

    @Test
    fun checkpointCounter() {
        val c = CheckpointCounter(1000)
        assertFalse(c.record(0.0))
        assertFalse(c.record(600.0))
        c.jumped(5000.0)
        assertFalse(c.record(5300.0))
        assertTrue(c.record(5500.0))
        assertEquals(0.0, c.accumulated, 0.0)
        val off = CheckpointCounter(0)
        off.record(0.0)
        assertFalse(off.record(1000.0))
    }

    @Test
    fun planStopCases() {
        assertEquals(StopAdvice.withinTime, planStop(60.0, 600.0, 120).advice)
        val ext = planStop(null, 300.0, 100)
        assertEquals(StopAdvice.extend, ext.advice)
        assertTrue(ext.isChapterEnd)
        assertEquals(4, ext.extendMinutes)
        val ch = planStop(400.0, 200.0, 60)
        assertTrue(ch.isChapterEnd)
        assertEquals(200.0, ch.seconds, 0.0)
        assertEquals(StopAdvice.far, planStop(null, 3000.0, 120).advice)
    }
}
