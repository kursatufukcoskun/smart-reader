package com.kursat.reader

import com.kursat.reader.model.VocabEncounter
import com.kursat.reader.model.VocabEntry
import com.kursat.reader.model.VocabRecall
import com.kursat.reader.model.addChapter
import com.kursat.reader.model.encounterSummary
import com.kursat.reader.sync.ItemsFile
import com.kursat.reader.sync.SyncProgress
import kotlinx.serialization.json.Json
import org.junit.Assert.*
import org.junit.Test

/** Linux `vocab_recall_test.dart` ile aynı senaryolar. */
class VocabRecallTest {
    private val en = "She was not afraid of the storm and the wind that had come with it."
    private val de = "Der Mann und die Frau sind nicht mit dem Zug nach Berlin gefahren."

    private fun entry(word: String, book: String = "B1", paragraph: String = "", box: Int = 0, dueAt: String = "2020-01-01T00:00:00Z", kind: String? = null) =
        VocabEntry(id = word, word = word, gloss = "", explanation = "", paragraph = paragraph, bookID = book, bookTitle = book, box = box, dueAt = dueAt, kind = kind)

    @Test
    fun wordsForFiltersCardsMasteredAndOtherLanguages() {
        val list = listOf(
            entry("unwavering", "B2", en),
            entry("Zug", "B2", de),
            entry("Reise", paragraph = de),
            entry("soru", kind = "card"),
            entry("mastered", box = 5, dueAt = "2099-01-01T00:00:00Z"),
            entry("forgotten", box = 5),
            entry("kısa", "B2")
        )
        val r = VocabRecall()
        assertEquals(listOf("unwavering", "Reise", "forgotten", "kısa"), r.wordsFor(list, "b1", "en").map { it.second })
        assertTrue(r.wordsFor(list, "b1", null).any { it.second == "Zug" })
    }

    @Test
    fun encountersCountChaptersPerBook() {
        assertNull(addChapter(listOf(3), 3))
        assertEquals(listOf(1, 3), addChapter(listOf(3), 1))
        val a = VocabEncounter("V|B1", "V", "B1", listOf(3))
        assertNull(encounterSummary(listOf(a), "v"))
        val two = a.copy(chapters = listOf(1, 3))
        assertEquals("2 bölümde karşına çıktı", encounterSummary(listOf(two), "v"))
        assertEquals("2 kitapta, 3 bölümde karşına çıktı", encounterSummary(listOf(two, VocabEncounter("V|B2", "V", "B2", listOf(0))), "v"))
    }

    @Test
    fun readsEncountersWrittenByOtherPlatforms() {
        val raw = """{"deleted":{},"items":[{"bookID":"B1","chapters":[1,3],"id":"V|B1","updatedAt":"2026-12-27T10:00:00Z","vocabID":"V"}],"version":1}"""
        val f = Json { ignoreUnknownKeys = true }.decodeFromString<ItemsFile<VocabEncounter>>(raw)
        assertEquals(listOf(1, 3), f.items.single().chapters)
    }

    @Test
    fun syncPercentages() {
        assertEquals("Senkronlanıyor %50", SyncProgress.data(6, 12).text)
        assertEquals(99, SyncProgress.data(12, 12).percent)
        assertEquals("Kitaplar yükleniyor (2/4) %37", SyncProgress.books(1, 4, 0.5).text)
        assertEquals(100, SyncProgress.books(3, 4, 1.0).percent)
        assertEquals(0, SyncProgress.books(0, 0, 0.0).percent)
    }
}
