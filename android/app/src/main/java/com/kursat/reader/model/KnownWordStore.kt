package com.kursat.reader.model

import kotlinx.serialization.Serializable
import java.time.Instant

/** Dil öğrenme modunda "bildiğim kelime" (senkronlanır: known-words.json). */
@Serializable
data class KnownWord(
    /** "<dil>:<kelime küçük harf>" */
    val id: String,
    val lang: String,
    val word: String,
    val updatedAt: String = IsoDate.now()
) {
    val stamp: Instant get() = IsoDate.parse(updatedAt)
}

class KnownWordStore : SyncedListStore<KnownWord>(
    "known-words", KnownWord.serializer(), { it.id }, { it.stamp }, { k, s -> k.copy(updatedAt = s) }
) {
    init { load() }

    private var cache: Set<String> = emptySet()
    private var cacheFor: List<KnownWord>? = null

    private val keys: Set<String>
        get() {
            val cur = _items.value
            if (cacheFor !== cur) {
                cache = cur.map { it.id.uppercase() }.toSet()
                cacheFor = cur
            }
            return cache
        }

    fun isKnown(lang: String, word: String): Boolean = keys.contains("$lang:${normalize(word)}".uppercase())

    /** Kelimeleri bilinenlere ekler; eklenen sayıyı döner. */
    fun mark(lang: String, words: Iterable<String>): Int {
        var n = 0
        for (raw in words) {
            val w = normalize(raw)
            if (w.isEmpty() || isKnown(lang, w)) continue
            add(KnownWord(id = "$lang:$w", lang = lang, word = w))
            n++
        }
        return n
    }

    fun unmark(lang: String, word: String) = delete(listOf("$lang:${normalize(word)}"))

    fun countFor(lang: String): Int = _items.value.count { it.lang == lang }

    companion object {
        private val trim = Regex("^[^\\p{L}\\p{N}]+|[^\\p{L}\\p{N}]+$")

        /** Küçük harf, çevresindeki noktalama atılmış. */
        fun normalize(w: String): String = w.lowercase().replace(trim, "")
    }
}
