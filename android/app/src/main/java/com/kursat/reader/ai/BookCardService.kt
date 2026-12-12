package com.kursat.reader.ai

import com.kursat.reader.model.Book
import com.kursat.reader.model.BookCard
import com.kursat.reader.model.BookCardStore
import com.kursat.reader.model.LLMTier
import com.kursat.reader.model.ReaderSettings
import org.json.JSONObject

/** Okunan metinden kitap kartları üretir / günceller. Spoiler koruması için bağlam yalnızca okunan kısımdır. */
object BookCardService {
    private const val MAX_CONTEXT = 120_000

    private fun tail(s: String) = if (s.length > MAX_CONTEXT) s.takeLast(MAX_CONTEXT) else s

    fun parse(out: String): List<JSONObject> {
        val a = out.indexOf('{')
        val b = out.lastIndexOf('}')
        if (a < 0 || b <= a) throw LLMException.Http(0, "Kartlar okunamadı, tekrar dene.")
        return try {
            val arr = JSONObject(out.substring(a, b + 1)).optJSONArray("cards") ?: return emptyList()
            (0 until arr.length()).mapNotNull { arr.optJSONObject(it) }.filter { it.optString("name").trim().isNotEmpty() }
        } catch (_: Exception) {
            throw LLMException.Http(0, "Kartlar okunamadı, tekrar dene.")
        }
    }

    private fun toCard(book: Book, c: JSONObject, chapter: Int?, page: Int?): BookCard {
        val aliases = c.optJSONArray("aliases")?.let { arr -> (0 until arr.length()).map { arr.optString(it).trim() }.filter { it.isNotEmpty() } }.orEmpty()
        return BookCard(
            bookID = book.id,
            name = c.optString("name").trim(),
            kind = c.optString("kind", "other").let { k -> if (BookCard.kinds.any { it.first == k }) k else "other" },
            aliases = aliases.ifEmpty { null },
            summary = c.optString("summary").trim().take(600),
            firstChapter = chapter, firstPage = page, asOfChapter = chapter, asOfPage = page
        )
    }

    private fun existing(store: BookCardStore, b: Book): String =
        store.forBook(b.id).take(40).joinToString("\n") { c ->
            "- ${c.name}${if (c.aliases.isNullOrEmpty()) "" else " (${c.aliases.joinToString(", ")})"}: ${c.summary}"
        }

    /** Okunan kısımdan kartları çıkarır ve ekler/günceller. (eklenen, güncellenen) döner. */
    suspend fun updateAll(
        store: BookCardStore, settings: ReaderSettings, book: Book, ctx: BookContext, chapter: Int? = null, page: Int? = null
    ): Pair<Int, Int> {
        if (ctx.text.isEmpty()) throw LLMException.Http(0, "Okunan kısımdan metin çıkarılamadı.")
        val cfg = settings.current.config(LLMTier.smart)
        val out = LLMClient.complete(cfg, "You output only valid JSON, with no commentary.", Prompts.bookCards(book.title, tail(ctx.text), existing(store, book)), 4000)
        var added = 0
        var updated = 0
        for (c in parse(out)) {
            val had = store.find(book.id, c.optString("name")) != null
            store.upsert(toCard(book, c, chapter, page))
            if (had) updated++ else added++
        }
        return added to updated
    }

    /** Seçili terim için tek kart; kartı döner. */
    suspend fun forTerm(
        store: BookCardStore, settings: ReaderSettings, book: Book, term: String, ctx: BookContext, chapter: Int? = null, page: Int? = null
    ): BookCard {
        if (ctx.text.isEmpty()) throw LLMException.Http(0, "Okunan kısımdan metin çıkarılamadı.")
        val ex = store.find(book.id, term)
        val cfg = settings.current.config(LLMTier.fast)
        val out = LLMClient.complete(
            cfg, "You output only valid JSON, with no commentary.",
            Prompts.bookCardFor(term, book.title, tail(ctx.text), ex?.let { "${it.name}: ${it.summary}" }.orEmpty()), 800
        )
        val first = parse(out).firstOrNull() ?: throw LLMException.Http(0, "Bu terim için kart çıkarılamadı.")
        if (ex != null) first.put("name", ex.name)
        return store.upsert(toCard(book, first, chapter, page))
    }
}
