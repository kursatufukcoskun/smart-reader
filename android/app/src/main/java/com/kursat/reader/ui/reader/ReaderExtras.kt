package com.kursat.reader.ui.reader

import com.kursat.reader.ReaderApplication
import com.kursat.reader.ai.BookCardService
import com.kursat.reader.model.Bookmark
import com.kursat.reader.model.KnownWordStore
import com.kursat.reader.model.LanguageDetect
import com.kursat.reader.model.TargetLanguage
import com.kursat.reader.model.ReviewGrade
import com.kursat.reader.model.VocabDraft
import com.kursat.reader.model.VocabEntry
import com.kursat.reader.model.VocabRecall
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch
import org.json.JSONArray

/** Konum çakışması ekranında gösterilen bir okuma konumu. */
data class PosInfo(val where: String, val progress: Double, val whenIso: String?, val snippet: String?, val device: String?)

enum class ConflictChoice { stay, jump, jumpAndBookmark }

data class GlossTap(val word: String, val gloss: String, val paragraph: String)

/**
 * EPUB okuyucuya sonradan eklenen özellikler: konum çakışması, hız okuma (RSVP), dil öğrenme modu ve kitap kartları.
 * Linux sürümündeki `EpubReaderModel` ile aynı davranışları taşır.
 */
class ReaderExtras(private val model: EPUBReaderModel, private val app: ReaderApplication) {
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    val knownWords: KnownWordStore get() = app.knownWords

    // ---- Konum çakışması ----

    private var snippetJob: Job? = null

    /** Konumdaki kısa metni (çakışma ekranı için) birkaç saniyede bir günceller. */
    fun scheduleSnippet() {
        if (snippetJob?.isActive == true) return
        snippetJob = scope.launch {
            delay(4000)
            val t = model.evaluateJsString("window.__llmSnippet()")
            if (!t.isNullOrEmpty()) app.library.setSnippet(model.book.value.id, t)
        }
    }

    fun localPos(): PosInfo {
        val b = model.book.value
        return PosInfo(model.chapterTitle(b.position.coerceIn(0, model.pkg.spine.size - 1)), b.progress, b.progressUpdatedAt, b.snippet, null)
    }

    fun remotePos(): PosInfo? {
        val o = model.remoteOffer.value ?: return null
        return PosInfo(model.chapterTitle(o.position.coerceIn(0, model.pkg.spine.size - 1)), o.progress, o.updatedAt, o.snippet, o.device)
    }

    fun resolve(choice: ConflictChoice) {
        when (choice) {
            ConflictChoice.stay -> model.keepLocalPosition()
            ConflictChoice.jump -> model.acceptRemote()
            ConflictChoice.jumpAndBookmark -> {
                val b = model.book.value
                val chap = model.chapterIndex.value
                app.bookmarks.add(
                    Bookmark(
                        bookID = b.id, bookTitle = b.title, snippet = b.snippet.orEmpty(), chapter = chap,
                        fraction = b.scrollFraction, location = "↩ " + model.chapterTitle(chap)
                    )
                )
                model.acceptRemote()
            }
        }
    }

    // ---- Hız okuma (RSVP) ----

    private val _rsvpOpen = MutableStateFlow(false)
    val rsvpOpen: StateFlow<Boolean> = _rsvpOpen.asStateFlow()

    fun openRsvp() {
        model.speech.stopIfActive()
        _rsvpOpen.value = true
    }

    /** Bölüm metni kelime kelime + okuma konumuna denk gelen başlangıç sırası. */
    suspend fun rsvpWords(): Pair<List<String>, Int> {
        val text = model.evaluateJsString("window.__llmChapterText()").orEmpty()
        val words = text.split(Regex("\\s+")).filter { it.isNotEmpty() }
        val start = (model.book.value.scrollFraction * words.size).toInt().coerceIn(0, maxOf(0, words.size - 1))
        return words to start
    }

    /** Hız okuma bölüm sonuna gelince sonraki bölüme geçer; kitap bittiyse null. */
    suspend fun rsvpNextChapter(): List<String>? {
        if (!model.speechAdvance()) return null
        return rsvpWords().first
    }

    fun rsvpProgress(fraction: Double) = model.reportScrollFraction(fraction)

    fun closeRsvp(fraction: Double) {
        _rsvpOpen.value = false
        val f = fraction.coerceIn(0.0, 1.0)
        model.webView.evaluateJavascript("window.__llmGoFraction($f)", null)
        model.reportScrollFraction(f)
    }

    // ---- Dil öğrenme modu ----

    private var lang: String? = null

    /** Kitabın dili (ilk metin örneğinden tespit edilir; emin olunamazsa İngilizce). */
    fun bookLang(sample: String): String {
        lang?.let { return it }
        val d = LanguageDetect.detect(sample.take(3000)) ?: TargetLanguage.en
        return d.code.also { lang = it }
    }

    private var autoJob: Job? = null

    /** Dil öğrenme modunda, kaydırma durunca ekrandaki yeni paragraflara kendiliğinden ipucu ekler. */
    fun maybeAutoGloss() {
        val s = app.settings.current
        if (!s.learnMode || !s.learnAuto) return
        autoJob?.cancel()
        autoJob = scope.launch {
            delay(1500)
            if (!model.isGlossing.value) model.glossVisible(silent = true)
        }
    }

    val glossTap = MutableStateFlow<GlossTap?>(null)

    fun onGlossTap(word: String, gloss: String, paragraph: String) {
        if (word.isNotBlank()) glossTap.value = GlossTap(word, gloss, paragraph)
    }

    fun dismissGlossTap() { glossTap.value = null }

    private fun unGloss(words: List<String>) {
        val arr = JSONArray().also { a -> words.forEach { a.put(KnownWordStore.normalize(it)) } }
        model.webView.evaluateJavascript("window.__llmUnGloss($arr)", null)
    }

    fun knowGlossWord(t: GlossTap) {
        val l = bookLang(t.paragraph.ifEmpty { t.word })
        knownWords.mark(l, listOf(t.word))
        unGloss(listOf(t.word))
        glossTap.value = null
        model.showToast("“${t.word}” bilinenlere eklendi")
    }

    fun addGlossToVocab(t: GlossTap) {
        val d = VocabDraft.make(t.word, t.paragraph, model.book.value)
        glossTap.value = null
        if (d == null) return
        app.vocab.add(d, "**${t.word}** — ${t.gloss}")
        model.showToast("Kelime defterine eklendi")
    }

    /** Seçili kelimeleri "biliyorum" olarak işaretler ve sayfadaki ipuçlarını kaldırır. */
    fun markSelectionKnown() {
        scope.launch {
            val sel = model.currentSelection() ?: return@launch
            val words = Regex("[\\p{L}'’-]+").findAll(sel.text).map { it.value }.toList()
            if (words.isEmpty() || words.size > 6) {
                model.showToast("Bir kelime ya da kısa bir ifade seç")
                return@launch
            }
            val n = knownWords.mark(bookLang(sel.paragraph), words)
            unGloss(words)
            model.webView.evaluateJavascript("window.getSelection().removeAllRanges()", null)
            model.showToast(if (n > 0) "$n kelime bilinenlere eklendi" else "Zaten biliniyor")
        }
    }

    // ---- Defterdeki kelimeler metinde ----

    private val recall = VocabRecall()
    private var vocabWatch: Job? = null
    private var vocabJob: Job? = null

    /** Altı çizili bir defter kelimesine dokununca gösterilen kayıt. */
    val vocabHit = MutableStateFlow<VocabEntry?>(null)

    fun startVocab() {
        vocabWatch?.cancel()
        vocabWatch = scope.launch { app.vocab.entries.collect { scheduleVocab() } }
    }

    fun stopVocab() {
        vocabWatch?.cancel()
        vocabJob?.cancel()
    }

    fun scheduleVocab() {
        vocabJob?.cancel()
        vocabJob = scope.launch {
            delay(500)
            markVocab()
        }
    }

    /** Yeni bölüm açılınca hemen uygular. */
    fun applyVocab() {
        vocabHit.value = null
        vocabJob?.cancel()
        vocabJob = scope.launch { markVocab() }
    }

    /** Liste değişmediyse betik sayfaya dokunmaz; bu yüzden sık çağrılabilir. */
    private suspend fun markVocab() {
        val entries = app.vocab.entries.value
        if (!app.settings.current.vocabRecall || entries.isEmpty()) {
            model.webView.evaluateJavascript("if (window.__llmVocSet) window.__llmVocSet('en', [])", null)
            return
        }
        val chapter = model.chapterIndex.value
        val sample = model.evaluateJsString("window.__llmChapterText ? window.__llmChapterText().slice(0, 3000) : ''").orEmpty()
        if (chapter != model.chapterIndex.value) return
        val l = LanguageDetect.detect(sample)?.code
        val arr = JSONArray()
        recall.wordsFor(entries, model.book.value.id, l).forEach { (id, w) -> arr.put(JSONArray().put(id).put(w)) }
        model.webView.evaluateJavascript("if (window.__llmVocSet) window.__llmVocSet('${l ?: "en"}', $arr)", null)
    }

    private fun entry(id: String) = app.vocab.entries.value.firstOrNull { it.id.equals(id, ignoreCase = true) }

    fun onVocabTap(id: String) { vocabHit.value = entry(id) }

    fun onVocabSeen(id: String) {
        entry(id)?.let { app.encounters.record(it.id, model.book.value.id, model.chapterIndex.value) }
    }

    /** Okurken verilen cevap, kelime defterindeki gerçek bir tekrar sayılır. */
    fun gradeVocab(e: VocabEntry, remembered: Boolean) {
        val g = if (remembered) ReviewGrade.good else ReviewGrade.again
        val next = app.vocab.previewInterval(e, g)
        app.vocab.review(e.id, g)
        vocabHit.value = null
        model.showToast("“${e.word}” · sonraki tekrar: $next")
    }

    // ---- Kitap kartları ----

    val cardsOpen = MutableStateFlow(false)
    val cardsFocus = MutableStateFlow<String?>(null)

    /** Okunan kısımdan tüm kartları çıkarır/günceller; kullanıcıya gösterilecek sonucu döner. */
    suspend fun updateBookCards(): String = try {
        val ctx = model.buildChatContext(250_000)
        val (a, u) = BookCardService.updateAll(app.bookCards, app.settings, model.book.value, ctx, chapter = model.chapterIndex.value)
        if (a + u == 0) "Yeni kart çıkmadı." else "$a kart eklendi, $u kart güncellendi."
    } catch (e: Exception) {
        e.message ?: "Kartlar güncellenemedi."
    }

    /** Seçili terim için kart oluşturur/günceller ve kart panelinde açar. */
    fun makeCardFromSelection() {
        scope.launch {
            val sel = model.currentSelection() ?: return@launch
            val term = sel.text.take(60)
            model.showToast("“$term” için kart hazırlanıyor…")
            try {
                val ctx = model.buildChatContext(250_000)
                val card = BookCardService.forTerm(app.bookCards, app.settings, model.book.value, term, ctx, chapter = model.chapterIndex.value)
                cardsFocus.value = card.id
                cardsOpen.value = true
                model.webView.evaluateJavascript("window.getSelection().removeAllRanges()", null)
                model.showToast("Kart kaydedildi: ${card.name}")
            } catch (e: Exception) {
                model.showToast(e.message ?: "Kart oluşturulamadı")
            }
        }
    }

    companion object {
        /** BASE_SCRIPT'e ek: dil öğrenme (ipucu kaldırma, ipucuna dokunma). */
        val EXTRA_JS = """
            (function () {
              if (window.__llmExtra) return;
              window.__llmExtra = true;
              function post(m) { if (window.AndroidBridge && window.AndroidBridge.postMessage) window.AndroidBridge.postMessage(JSON.stringify(m)); }
              window.__llmUnGloss = function (words) {
                var set = {};
                words.forEach(function (w) { set[String(w).toLowerCase()] = 1; });
                document.querySelectorAll('ruby.llm-ruby').forEach(function (r) {
                  var t = r.firstChild ? r.firstChild.textContent : '';
                  if (set[t.toLowerCase().replace(/^[^\p{L}\p{N}]+|[^\p{L}\p{N}]+${'$'}/gu, '')]) r.parentNode.replaceChild(document.createTextNode(t), r);
                });
                if (document.body) document.body.normalize();
              };
              document.addEventListener('click', function (e) {
                var rb = e.target && e.target.closest && e.target.closest('ruby.llm-ruby');
                if (!rb) return;
                var blk = rb.closest('p,li,blockquote,dd,div');
                var para = blk ? (blk.innerText || '').replace(/\s+/g, ' ').trim().slice(0, 600) : '';
                post({ type: 'glossTap', word: rb.firstChild ? rb.firstChild.textContent : '', gloss: (rb.querySelector('rt') || {}).textContent || '', paragraph: para });
              }, true);
            })();
        """.trimIndent()
    }
}
