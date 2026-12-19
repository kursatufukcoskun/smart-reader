package com.kursat.reader.model

import kotlinx.serialization.Serializable
import java.time.Instant
import java.util.UUID

/** Kitap içi bilgi kartı (kişi, yer, kavram…): okunan yere kadar öğrenilenlerin özeti. Senkronlanır: bookcards.json. */
@Serializable
data class BookCard(
    val id: String = UUID.randomUUID().toString().uppercase(),
    val bookID: String,
    val name: String,
    /** person | place | concept | org | other */
    val kind: String = "other",
    val aliases: List<String>? = null,
    val summary: String = "",
    val firstChapter: Int? = null,
    val firstPage: Int? = null,
    val asOfChapter: Int? = null,
    val asOfPage: Int? = null,
    val createdAt: String = IsoDate.now(),
    val updatedAt: String? = null
) {
    val stamp: Instant get() = IsoDate.parseOrNull(updatedAt) ?: IsoDate.parse(createdAt)

    /** Kartın ilk göründüğü yer verilen konumdan ileride değilse okuyucuya gösterilir (spoiler koruması). */
    fun visibleAt(chapter: Int? = null, page: Int? = null): Boolean = when {
        chapter != null && firstChapter != null -> firstChapter <= chapter
        page != null && firstPage != null -> firstPage <= page
        else -> true
    }

    fun matches(term: String): Boolean {
        val t = norm(term)
        if (t.isEmpty()) return false
        return norm(name) == t || aliases.orEmpty().any { norm(it) == t }
    }

    companion object {
        private val nonWord = Regex("[^\\p{L}\\p{N}]+")
        fun norm(s: String): String = s.lowercase().replace(nonWord, " ").trim()
        val kinds = listOf("person" to "Kişi", "place" to "Yer", "concept" to "Kavram", "org" to "Grup", "other" to "Diğer")
        fun kindTitle(k: String) = kinds.firstOrNull { it.first == k }?.second ?: "Diğer"
    }
}

class BookCardStore : SyncedListStore<BookCard>(
    "bookcards", BookCard.serializer(), { it.id }, { it.stamp }, { c, s -> c.copy(updatedAt = s) }
) {
    init { load() }

    fun forBook(bookID: String): List<BookCard> =
        _items.value.filter { it.bookID.equals(bookID, ignoreCase = true) }.sortedBy { it.name.lowercase() }

    fun visibleFor(bookID: String, chapter: Int? = null, page: Int? = null): List<BookCard> =
        forBook(bookID).filter { it.visibleAt(chapter, page) }

    fun find(bookID: String, term: String): BookCard? = forBook(bookID).firstOrNull { it.matches(term) }

    fun deleteBook(bookID: String) = delete(forBook(bookID).map { it.id })

    /** Aynı adlı/takma adlı kart varsa günceller, yoksa ekler; sonucu döner. */
    fun upsert(incoming: BookCard): BookCard {
        val existing = find(incoming.bookID, incoming.name)
            ?: incoming.aliases.orEmpty().firstNotNullOfOrNull { find(incoming.bookID, it) }
        if (existing == null) {
            add(incoming)
            return incoming
        }
        val aliases = (existing.aliases.orEmpty() + incoming.aliases.orEmpty())
            .filter { BookCard.norm(it).isNotEmpty() && BookCard.norm(it) != BookCard.norm(existing.name) }
            .distinct()
        val merged = existing.copy(
            summary = incoming.summary.ifEmpty { existing.summary },
            kind = if (incoming.kind == "other") existing.kind else incoming.kind,
            aliases = aliases.ifEmpty { null },
            asOfChapter = incoming.asOfChapter,
            asOfPage = incoming.asOfPage
        )
        update(merged)
        return merged
    }

    /** Bu kartın diğer kitaplardaki kartlar, vurgular ve okuma günlüğüyle eşleşmeleri. */
    fun crossBookMatches(
        card: BookCard,
        books: List<Book>,
        highlights: List<Highlight>,
        journal: List<JournalEntry>
    ): List<CrossBookMatch> {
        val titles = books.associate { it.id.uppercase() to it.title }
        val selfKey = card.bookID.uppercase()
        val terms = (listOf(card.name) + card.aliases.orEmpty()).map { BookCard.norm(it) }.filter { it.isNotEmpty() }.toSet()
        val longTerms = terms.filter { it.length >= 3 }
        val out = ArrayList<CrossBookMatch>()

        for (other in _items.value) {
            if (other.bookID.equals(selfKey, ignoreCase = true)) continue
            if (terms.any { other.matches(it) }) {
                out.add(
                    CrossBookMatch(
                        bookTitle = titles[other.bookID.uppercase()] ?: "Diğer kitap",
                        sourceKind = "Kart",
                        snippet = other.summary.ifEmpty { other.name }
                    )
                )
            }
        }
        if (longTerms.isNotEmpty()) {
            fun containsTerm(raw: String): Boolean {
                val n = " ${BookCard.norm(raw)} "
                return longTerms.any { n.contains(" $it ") }
            }
            for (h in highlights) {
                if (out.size >= 8) break
                if (h.bookID.equals(selfKey, ignoreCase = true) || h.isInsight) continue
                if (containsTerm(h.text) || containsTerm(h.note)) {
                    out.add(
                        CrossBookMatch(
                            bookTitle = titles[h.bookID.uppercase()] ?: "Diğer kitap",
                            sourceKind = "Vurgu",
                            snippet = if (h.note.isNotEmpty()) "${h.text} — ${h.note}" else h.text
                        )
                    )
                }
            }
            for (j in journal) {
                if (out.size >= 10) break
                if (j.bookID.equals(selfKey, ignoreCase = true) || j.note.isEmpty()) continue
                if (containsTerm(j.note)) {
                    out.add(
                        CrossBookMatch(
                            bookTitle = titles[j.bookID.uppercase()] ?: "Diğer kitap",
                            sourceKind = "Günlük",
                            snippet = "${j.chapterTitle}: ${j.note}"
                        )
                    )
                }
            }
        }
        return out
    }

    /** En az 2 farklı kitapta ortak geçen kavramlar (kitaplar arası bilgi ağı). */
    fun sharedConcepts(books: List<Book>): List<SharedConcept> {
        val titles = books.associate { it.id.uppercase() to it.title }
        val groups = LinkedHashMap<String, MutableList<BookCard>>()
        for (c in _items.value) {
            val key = BookCard.norm(c.name)
            if (key.isEmpty()) continue
            groups.getOrPut(key) { ArrayList() }.add(c)
        }
        val out = ArrayList<SharedConcept>()
        for (list in groups.values) {
            val byBook = LinkedHashMap<String, BookCard>()
            for (c in list) byBook.putIfAbsent(c.bookID.uppercase(), c)
            if (byBook.size < 2) continue
            val first = byBook.values.first()
            out.add(
                SharedConcept(
                    name = first.name,
                    kind = first.kind,
                    mentions = byBook.map { (id, c) -> (titles[id] ?: "Kitap") to c.summary }
                )
            )
        }
        return out.sortedByDescending { it.mentions.size }
    }
}

data class CrossBookMatch(val bookTitle: String, val sourceKind: String, val snippet: String)
data class SharedConcept(val name: String, val kind: String, val mentions: List<Pair<String, String>>)
