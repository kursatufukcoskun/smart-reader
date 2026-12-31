package com.kursat.reader

import com.kursat.reader.epub.InkImages
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class InkImagesTest {
    private val white = 0xFFFFFFFF.toInt()
    private val black = 0xFF000000.toInt()
    private val red = 0xFFC81E1E.toInt()

    private fun px(vararg runs: Pair<Int, Int>) = runs.flatMap { (n, c) -> List(n) { c } }.toIntArray()

    @Test
    fun blackOnWhiteOrClearIsInk() {
        assertTrue(InkImages.isInk(px(80 to white, 20 to black)))
        assertTrue(InkImages.isInk(px(80 to 0, 20 to black)))
    }

    @Test
    fun colouredDarkAndBlankImagesAreLeftAlone() {
        assertFalse(InkImages.isInk(px(70 to white, 20 to black, 10 to red)))
        assertFalse(InkImages.isInk(px(20 to white, 80 to black)))
        assertFalse(InkImages.isInk(px(100 to white)))
    }

    @Test
    fun readsImgSources() {
        assertEquals(listOf("../images/2-8.png"), InkImages.sources("""<img alt="" src="../images/2-8.png" width="17"/>"""))
    }
}
