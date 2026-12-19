package com.kursat.reader.model

import java.time.LocalDate

/** Obsidian / Logseq uyumlu zengin Markdown bilgi tabanı dışa aktarıcısı. */
object BookMarkdownExporter {
    private fun yamlEsc(s: String): String = s.replace("\"", "\\\"").replace("\n", " ").trim()

    private fun wikiLink(text: String, cardNames: List<String>): String {
        if (cardNames.isEmpty() || text.isEmpty()) return text
        var out = text
        val sorted = cardNames.filter { it.trim().length >= 3 }.sortedByDescending { it.length }
        for (name in sorted) {
            val esc = Regex.escape(name.trim())
            val re = Regex("(?<!\\[\\[)\\b($esc)\\b(?!\\]\\])", RegexOption.IGNORE_CASE)
            re.find(out)?.let { m -> out = out.replaceRange(m.range, "[[${m.groupValues[1]}]]") }
        }
        return out
    }

    fun export(
        book: Book,
        totalSeconds: Double,
        highlights: List<Highlight>,
        journal: List<JournalEntry>,
        cards: List<BookCard>
    ): String {
        val dateStr = LocalDate.now().toString()
        val tags = (listOf("smart-reader") + book.tags.orEmpty())
            .map { it.trim().replace(' ', '-') }
            .filter { it.isNotEmpty() }
            .distinct()
        val cardNames = cards.map { it.name }
        val marks = highlights.filter { !it.isInsight }
        val insights = highlights.filter { it.isInsight }

        val sb = StringBuilder()
        sb.appendLine("---")
        sb.appendLine("title: \"${yamlEsc(book.title)}\"")
        sb.appendLine("author: \"${yamlEsc(book.author)}\"")
        sb.appendLine("tags: [${tags.joinToString(", ")}]")
        if (!book.series.isNullOrEmpty()) {
            sb.appendLine("series: \"${yamlEsc(book.series)}\"")
        }
        sb.appendLine("progress: ${(book.progress * 100).toInt()}%")
        sb.appendLine("reading_minutes: ${(totalSeconds / 60).toInt()}")
        sb.appendLine("exported_at: $dateStr")
        sb.appendLine("---")
        sb.appendLine()
        sb.appendLine("# ${book.title}")
        val meta = buildList {
            if (book.author.isNotEmpty()) add("Yazar: ${book.author}")
            add("Okuma süresi: ${DurationText.text(totalSeconds)}")
            add("Vurgu: ${marks.size}")
            if (cards.isNotEmpty()) add("Kavram kartı: ${cards.size}")
        }.joinToString(" · ")
        sb.appendLine("> $meta")
        sb.appendLine()

        if (cards.isNotEmpty()) {
            sb.appendLine("## Kavram Kartları")
            for (c in cards) {
                val aliases = c.aliases.orEmpty()
                val aliasText = if (aliases.isEmpty()) "" else " · diğer adlar: ${aliases.joinToString(", ")}"
                sb.appendLine("- **[[${c.name}]]** *(${BookCard.kindTitle(c.kind)}$aliasText)*: ${wikiLink(c.summary, cardNames.filter { it != c.name })}")
            }
            sb.appendLine()
        }

        if (journal.isNotEmpty() || marks.isNotEmpty()) {
            sb.appendLine("## Bölüm Notları & Vurgular")
            val chapters = (journal.map { it.chapter } + marks.mapNotNull { it.chapter }).distinct().sorted()
            val ungrouped = marks.filter { it.chapter == null }

            for (ch in chapters) {
                val jList = journal.filter { it.chapter == ch }
                val hList = marks.filter { it.chapter == ch }
                val heading = jList.firstOrNull()?.chapterTitle?.ifEmpty { null }
                    ?: hList.firstOrNull()?.location?.ifEmpty { null }
                    ?: "Bölüm ${ch + 1}"
                sb.appendLine()
                sb.appendLine("### $heading")
                for (j in jList) {
                    val mood = if (!j.mood.isNullOrEmpty()) " (${j.mood})" else ""
                    sb.appendLine("> ✍️ **Okuma günlüğü$mood:** ${wikiLink(j.note, cardNames)}")
                }
                for (h in hList) {
                    sb.appendLine("- \"${wikiLink(h.text.replace('\n', ' ').trim(), cardNames)}\"")
                    if (h.note.isNotEmpty()) sb.appendLine("  - Not: ${wikiLink(h.note.trim(), cardNames)}")
                }
            }

            if (ungrouped.isNotEmpty()) {
                sb.appendLine()
                sb.appendLine("### Sayfa Vurguları")
                for (h in ungrouped) {
                    val loc = if (h.location.isEmpty()) "" else " *(${h.location})*"
                    sb.appendLine("- \"${wikiLink(h.text.replace('\n', ' ').trim(), cardNames)}\"$loc")
                    if (h.note.isNotEmpty()) sb.appendLine("  - Not: ${wikiLink(h.note.trim(), cardNames)}")
                }
            }
            sb.appendLine()
        }

        if (insights.isNotEmpty()) {
            sb.appendLine("## Yapay Zekâ İçgörüleri")
            for (h in insights) {
                sb.appendLine("- ${wikiLink(h.text.trim(), cardNames)}")
            }
            sb.appendLine()
        }

        return sb.toString()
    }
}
