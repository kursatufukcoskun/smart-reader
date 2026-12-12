package com.kursat.reader.model

import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch
import kotlinx.serialization.Serializable
import kotlinx.serialization.encodeToString
import kotlinx.serialization.json.Json
import java.io.File
import java.time.Instant
import java.util.UUID
import kotlin.math.max
import kotlin.math.min

data class VocabDraft(
    val word: String,
    val paragraph: String,
    val bookID: String,
    val bookTitle: String
) {
    companion object {
        fun make(word: String, paragraph: String, book: Book): VocabDraft? {
            val w = word.trim()
            if (w.isEmpty() || w.split(Regex("\\s+")).size > 6) return null
            return VocabDraft(word = w, paragraph = paragraph, bookID = book.id, bookTitle = book.title)
        }
    }
}

@Serializable
data class VocabEntry(
    val id: String = UUID.randomUUID().toString().uppercase(),
    val word: String,
    val gloss: String,
    val explanation: String,
    val paragraph: String,
    val bookID: String? = null,
    val bookTitle: String,
    val addedAt: String = IsoDate.now(),
    val box: Int = 0,
    val dueAt: String = IsoDate.now(),
    val reviews: Int = 0,
    val updatedAt: String? = null,
    /** null = kelime kartı; "card" = vurgudan üretilen soru/cevap kartı (word = soru, explanation = cevap). */
    val kind: String? = null,
    /** FSRS durumu (isteğe bağlı; eski istemciler yok sayar, `box`/`dueAt` onlar için güncel tutulur). */
    val stability: Double? = null,
    val difficulty: Double? = null,
    val lastReview: String? = null
) {
    val isCard: Boolean get() = kind == "card"
    val stamp: Instant get() = IsoDate.parseOrNull(updatedAt) ?: IsoDate.parse(addedAt)

    val isDue: Boolean get() = IsoDate.parse(dueAt) <= Instant.now()

    val snippet: String
        get() {
            val text = paragraph.replace("\n", " ")
            val idx = text.indexOf(word, ignoreCase = true)
            if (idx < 0) return text.take(220)
            val lo = max(0, idx - 140)
            val hi = min(text.length, idx + word.length + 140)
            var s = text.substring(lo, hi)
            if (lo > 0) s = "…$s"
            if (hi < text.length) s = "${s}…"
            return s
        }
}

enum class ReviewGrade { again, hard, good, easy }

class VocabStore {
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    private val json = Json {
        ignoreUnknownKeys = true
        encodeDefaults = true
    }

    private val _entries = MutableStateFlow<List<VocabEntry>>(emptyList())
    val entries: StateFlow<List<VocabEntry>> = _entries.asStateFlow()

    var deleted: MutableMap<String, String> = mutableMapOf()
        private set

    private var saveJob: Job? = null
    /** Kelime kartı yeterince pekişince (aralık ≥ 16 gün) çağrılır: dil öğrenme modunda "bilinen" sayılır. */
    var onMastered: ((VocabEntry) -> Unit)? = null
    private val file: File get() = File(Paths.base, "vocab.json")
    private val deletedFile: File get() = File(Paths.base, "vocab-deleted.json")

    companion object {
        fun gloss(fromExplanation: String): String {
            val first = fromExplanation.lineSequence().firstOrNull { it.isNotBlank() } ?: fromExplanation
            return first.replace("*", "").trim().take(160)
        }
    }

    init {
        load()
    }

    val dueCount: Int get() = _entries.value.count { it.isDue }

    fun contains(d: VocabDraft): Boolean =
        _entries.value.any {
            it.bookID?.equals(d.bookID, ignoreCase = true) == true &&
                it.word.equals(d.word, ignoreCase = true)
        }

    /** Vurgudan üretilen soru/cevap kartı: kelime defteriyle aynı Leitner kutularında tekrar edilir. */
    /** Aynı kitapta aynı soru zaten kartsa eklemez (false döner). */
    fun addCard(question: String, answer: String, quote: String, bookID: String, bookTitle: String): Boolean {
        val q = question.trim()
        if (_entries.value.any { it.isCard && it.bookID?.equals(bookID, ignoreCase = true) == true && it.word.equals(q, ignoreCase = true) }) return false
        val back = answer + if (quote.isEmpty()) "" else "\n\n> " + quote.replace("\n", " ")
        val e = VocabEntry(
            word = q, gloss = gloss(answer), explanation = back, paragraph = "",
            bookID = bookID, bookTitle = bookTitle, updatedAt = IsoDate.now(), kind = "card"
        )
        _entries.value = listOf(e) + _entries.value
        scheduleSave()
        return true
    }

    fun add(d: VocabDraft, explanation: String) {
        val gloss = gloss(explanation)
        val list = _entries.value.toMutableList()
        val i = list.indexOfFirst {
            it.bookID?.equals(d.bookID, ignoreCase = true) == true &&
                it.word.equals(d.word, ignoreCase = true)
        }
        val now = IsoDate.now()
        if (i >= 0) {
            list[i] = list[i].copy(
                explanation = explanation,
                gloss = gloss,
                paragraph = d.paragraph,
                updatedAt = now
            )
        } else {
            val e = VocabEntry(
                word = d.word,
                gloss = gloss,
                explanation = explanation,
                paragraph = d.paragraph,
                bookID = d.bookID.uppercase(),
                bookTitle = d.bookTitle,
                updatedAt = now
            )
            list.add(0, e)
        }
        _entries.value = list
        scheduleSave()
    }

    fun delete(ids: List<String>) {
        val now = IsoDate.now()
        val upperIds = ids.map { it.uppercase() }.toSet()
        for (id in upperIds) deleted[id] = now
        _entries.value = _entries.value.filterNot { upperIds.contains(it.id.uppercase()) }
        scheduleSave()
    }

    fun deleteBook(bookID: String) {
        delete(_entries.value.filter { it.bookID?.equals(bookID, ignoreCase = true) == true }.map { it.id })
    }

    fun replaceFromSync(entries: List<VocabEntry>, deletedMap: Map<String, String>) {
        _entries.value = entries
        deleted = deletedMap.toMutableMap()
        save()
    }

    private fun gradeNum(g: ReviewGrade) = when (g) { ReviewGrade.again -> 1; ReviewGrade.hard -> 2; ReviewGrade.good -> 3; ReviewGrade.easy -> 4 }

    private fun compute(e: VocabEntry, grade: ReviewGrade, now: Instant): Fsrs.Result {
        // Eski kayıtlar (FSRS durumu yok): kutudan başlangıç kararlılığı türet.
        var s = e.stability
        var d = e.difficulty
        if (s == null && e.reviews > 0) {
            s = Fsrs.stabilityFromBox(e.box)
            d = Fsrs.initialDifficulty(3)
        }
        val last = IsoDate.parseOrNull(e.lastReview)
            ?: IsoDate.parseOrNull(e.dueAt)?.minusSeconds((Fsrs.stabilityFromBox(e.box) * 86_400).toLong())
            ?: now
        val elapsed = (now.epochSecond - last.epochSecond) / 86_400.0
        return Fsrs.review(gradeNum(grade), s, d, elapsed)
    }

    /** Düğmelerin altındaki bir sonraki aralık tahmini. */
    fun previewInterval(e: VocabEntry, grade: ReviewGrade): String = Fsrs.intervalText(compute(e, grade, Instant.now()).intervalDays)

    /** FSRS ile bir sonraki tekrarı hesaplar. `box` ve `dueAt` eski (Leitner) istemciler için de güncel tutulur. */
    fun review(id: String, grade: ReviewGrade) {
        val list = _entries.value.toMutableList()
        val i = list.indexOfFirst { it.id.equals(id, ignoreCase = true) }
        if (i < 0) return
        val e = list[i]
        val now = Instant.now()
        val r = compute(e, grade, now)
        val secs = if (r.intervalDays <= 0) 600L else (r.intervalDays * 86_400).toLong()
        list[i] = e.copy(
            box = Fsrs.boxFromInterval(r.intervalDays),
            dueAt = Instant.ofEpochSecond(now.epochSecond + secs).toString(),
            reviews = e.reviews + 1,
            updatedAt = IsoDate.now(),
            stability = r.stability,
            difficulty = r.difficulty,
            lastReview = IsoDate.now()
        )
        _entries.value = list
        scheduleSave()
        if (!e.isCard && r.intervalDays >= 16) onMastered?.invoke(e)
    }

    fun exportText(): String {
        fun clean(s: String): String =
            s.replace("\t", " ").replace("\r", "").replace("\n", "<br>")
        return _entries.value.joinToString("\n") { e ->
            val front = "<b>${clean(e.word)}</b><br><i>${clean(e.snippet)}</i>"
            val back = clean(e.explanation.replace("**", ""))
            "$front\t$back\t${clean(e.bookTitle)}"
        }
    }

    private fun load() {
        try {
            if (file.exists()) {
                _entries.value = json.decodeFromString<List<VocabEntry>>(file.readText(Charsets.UTF_8))
            }
            if (deletedFile.exists()) {
                deleted = json.decodeFromString<Map<String, String>>(deletedFile.readText(Charsets.UTF_8))
                    .mapKeys { it.key.uppercase() }.toMutableMap()
            }
        } catch (_: Exception) {
        }
    }

    private fun scheduleSave() {
        saveJob?.cancel()
        saveJob = scope.launch {
            delay(400)
            save()
        }
    }

    fun save() {
        try {
            file.writeText(json.encodeToString(_entries.value), Charsets.UTF_8)
            deletedFile.writeText(json.encodeToString(deleted), Charsets.UTF_8)
        } catch (_: Exception) {
        }
    }
}

