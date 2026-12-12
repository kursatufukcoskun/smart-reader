package com.kursat.reader

import com.kursat.reader.ai.Prompts
import com.kursat.reader.model.BookCard
import com.kursat.reader.model.KnownWord
import com.kursat.reader.model.KnownWordStore
import com.kursat.reader.model.LibraryEntry
import com.kursat.reader.model.VocabEntry
import com.kursat.reader.sync.ItemsFile
import com.kursat.reader.sync.ProgressFile
import com.kursat.reader.sync.SyncMerge
import com.kursat.reader.ui.reader.rsvpDelayMs
import kotlinx.serialization.encodeToString
import kotlinx.serialization.json.Json
import org.junit.Assert.*
import org.junit.Test

class NewFeaturesTest {
    private val json = Json { ignoreUnknownKeys = true; encodeDefaults = true; explicitNulls = false }

    @Test
    fun bookCardSpoilerGuardAndMatching() {
        val c = BookCard(bookID = "B", name = "Winston Smith", aliases = listOf("Winston"), firstChapter = 3, summary = "Baş karakter.")
        assertFalse(c.visibleAt(chapter = 2))
        assertTrue(c.visibleAt(chapter = 3))
        assertTrue(c.visibleAt())
        assertTrue(c.matches("winston"))
        assertTrue(c.matches("  WINSTON smith! "))
        assertFalse(c.matches("Julia"))
    }

    @Test
    fun knownWordNormalization() {
        assertEquals("ephemeral", KnownWordStore.normalize("Ephemeral,"))
        assertEquals("fleeting", KnownWordStore.normalize("\"Fleeting\""))
        assertEquals("", KnownWordStore.normalize("—"))
    }

    @Test
    fun promptsIncludeLevelAndKnownWords() {
        assertFalse(Prompts.glossBatch(listOf(1 to "Hello world"), 4).contains("CEFR"))
        val lv = Prompts.glossBatch(listOf(1 to "Hello world"), 4, "B2", listOf("cat", "dog"))
        assertTrue(lv.contains("CEFR B2"))
        assertTrue(lv.contains("cat, dog"))
        assertTrue(Prompts.hardWords("t", "B").contains("orta-ileri (B2)"))
        assertTrue(Prompts.hardWords("t", "B", "C1").contains("C1"))
        assertTrue(Prompts.bookCards("K", "metin", "").contains("SPOILER VERME"))
    }

    @Test
    fun rsvpDelayGrowsWithPunctuationAndLength() {
        val base = rsvpDelayMs("kedi", 300)
        assertEquals(200L, base)
        assertTrue(rsvpDelayMs("kedi,", 300) > base)
        assertTrue(rsvpDelayMs("kedi.", 300) > rsvpDelayMs("kedi,", 300))
        assertTrue(rsvpDelayMs("anlamlandırılamayacak", 300) > base)
    }

    @Test
    fun wireCompatibilityWithLinuxFiles() {
        // Linux'un yazdığı known-words.json / bookcards.json
        val kw = """{"deleted":{"EN:DOG":"2026-03-01T00:00:00Z"},"items":[{"id":"en:cat","lang":"en","updatedAt":"2026-02-01T00:00:00Z","word":"cat"}],"version":1}"""
        val f = json.decodeFromString<ItemsFile<KnownWord>>(kw)
        assertEquals("en:cat", f.items.single().id)
        val bc = """{"deleted":{},"items":[{"aliases":["J."],"asOfChapter":5,"bookID":"B","createdAt":"2026-01-01T00:00:00Z","firstChapter":2,"id":"X","kind":"person","name":"Julia","summary":"s","updatedAt":"2026-01-02T00:00:00Z"}],"version":1}"""
        val c = json.decodeFromString<ItemsFile<BookCard>>(bc).items.single()
        assertEquals(listOf("J."), c.aliases)
        assertEquals(2, c.firstChapter)
        // ilerleme kaydı: device + snippet
        val pr = """{"books":{"A":{"device":"Linux","position":2,"progress":0.4,"scrollFraction":0.3,"snippet":"Bir kitabı okumak","updatedAt":"2026-11-06T09:00:00Z"}},"version":1}"""
        val rec = json.decodeFromString<ProgressFile>(pr).books["A"]!!
        assertEquals("Linux", rec.device)
        assertEquals("Bir kitabı okumak", rec.snippet)
        // eski kayıtlarda alan yok → null
        assertNull(json.decodeFromString<ProgressFile>("""{"books":{"A":{"position":1,"progress":0.1,"scrollFraction":0.0,"updatedAt":"2026-11-06T09:00:00Z"}},"version":1}""").books["A"]!!.device)
        // kitaplık: seri alanları
        val le = json.decodeFromString<ItemsFile<LibraryEntry>>("""{"deleted":{},"items":[{"addedAt":"2026-11-01T09:00:00Z","collections":["Yaz"],"id":"1","kind":"epub","series":"Dune","seriesIndex":2.0,"title":"K","updatedAt":"2026-11-05T09:00:00Z"}],"version":1}""").items.single()
        assertEquals("Dune", le.series)
        assertEquals(2.0, le.seriesIndex!!, 0.0)
        // kelime kartı: FSRS alanları gidiş-dönüş
        val v = VocabEntry(word = "w", gloss = "g", explanation = "e", paragraph = "", bookTitle = "B", stability = 3.7, difficulty = 5.1, lastReview = "2026-01-01T00:00:00Z")
        val back = json.decodeFromString<VocabEntry>(json.encodeToString(v))
        assertEquals(3.7, back.stability!!, 0.0)
        assertEquals("2026-01-01T00:00:00Z", back.lastReview)
        // alan yoksa null (eski istemci kaydı)
        assertNull(json.decodeFromString<VocabEntry>("""{"id":"1","word":"w","gloss":"g","explanation":"e","paragraph":"","bookTitle":"B"}""").stability)
    }

    @Test
    fun knownWordMergeUsesUppercaseIds() {
        val (items, del) = SyncMerge.items(
            local = listOf(KnownWord("en:cat", "en", "cat", "2026-01-01T00:00:00Z")),
            remote = listOf(KnownWord("en:cat", "en", "cat", "2026-02-01T00:00:00Z"), KnownWord("en:dog", "en", "dog", "2026-01-01T00:00:00Z")),
            localDeleted = emptyMap(),
            remoteDeleted = mapOf("en:dog" to "2026-03-01T00:00:00Z"),
            idOf = { it.id },
            stampOf = { it.stamp }
        )
        assertEquals(listOf("cat"), items.map { it.word })
        assertEquals("2026-02-01T00:00:00Z", items.single().updatedAt)
        assertTrue(del.containsKey("EN:DOG"))
    }
}
