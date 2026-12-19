package com.kursat.reader.model

import kotlinx.serialization.Serializable
import java.time.Instant
import java.util.UUID

/** Bölüm sonu nefes anı / okuma günlüğü kaydı. Senkronlanır: journal.json. */
@Serializable
data class JournalEntry(
    val id: String = UUID.randomUUID().toString().uppercase(),
    val bookID: String,
    val chapter: Int = 0,
    val chapterTitle: String = "",
    val mood: String? = null,
    val note: String = "",
    val createdAt: String = IsoDate.now(),
    val updatedAt: String? = null
) {
    val stamp: Instant get() = IsoDate.parseOrNull(updatedAt) ?: IsoDate.parse(createdAt)

    companion object {
        val moods: List<Pair<String, String>> = listOf(
            "💡" to "İlham",
            "🔥" to "Heyecan",
            "🤔" to "Düşündürücü",
            "❤️" to "Dokunaklı",
            "😮" to "Şaşırtıcı",
            "🌙" to "Dingin"
        )
    }
}

class JournalStore : SyncedListStore<JournalEntry>(
    "journal", JournalEntry.serializer(), { it.id }, { it.stamp }, { e, s -> e.copy(updatedAt = s) }
) {
    init { load() }

    fun forBook(bookID: String): List<JournalEntry> =
        _items.value
            .filter { it.bookID.equals(bookID, ignoreCase = true) }
            .sortedWith(compareBy<JournalEntry> { it.chapter }.thenBy { it.createdAt })

    fun forChapter(bookID: String, chapter: Int): JournalEntry? =
        _items.value.firstOrNull { it.bookID.equals(bookID, ignoreCase = true) && it.chapter == chapter }

    fun upsert(bookID: String, chapter: Int, chapterTitle: String, mood: String?, note: String) {
        val trimmed = note.trim()
        val existing = forChapter(bookID, chapter)
        if (trimmed.isEmpty() && mood.isNullOrEmpty()) {
            if (existing != null) delete(listOf(existing.id))
            return
        }
        if (existing != null) {
            update(existing.copy(chapterTitle = chapterTitle, mood = mood, note = trimmed))
        } else {
            add(JournalEntry(bookID = bookID, chapter = chapter, chapterTitle = chapterTitle, mood = mood, note = trimmed))
        }
    }

    fun deleteBook(bookID: String) = delete(forBook(bookID).map { it.id })
}
