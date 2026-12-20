package com.kursat.reader.ui.reader

import com.kursat.reader.ReaderApplication
import com.kursat.reader.ai.AIRequest
import com.kursat.reader.ai.LLMClient
import com.kursat.reader.ai.Prompts
import com.kursat.reader.ai.ResponseCache
import com.kursat.reader.model.CheckpointCounter
import com.kursat.reader.model.EngagementMonitor
import com.kursat.reader.model.FocusGoalKind
import com.kursat.reader.model.FocusPhase
import com.kursat.reader.model.FocusState
import com.kursat.reader.model.LLMTier
import com.kursat.reader.model.StopAdvice
import com.kursat.reader.model.StopHint
import com.kursat.reader.model.StruggleKind
import com.kursat.reader.model.planStop
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import org.json.JSONArray
import org.json.JSONObject

/** Okurken araya giren tek soruluk hatırlama kartı. */
data class CheckpointQuiz(
    val passage: String,
    val loading: Boolean = true,
    val revealed: Boolean = false,
    val question: String? = null,
    val answer: String? = null
)

/**
 * Sıkılmadan okuma: zorlanma önerisi, bölüm başı yönlendirici sorular, okurken ara soru ve odak süresi biterken iyi bırakma yeri.
 * Linux `EpubReaderModel` içindeki aynı adlı bölümün karşılığı.
 */
class ReaderEngagement(private val model: EPUBReaderModel, private val app: ReaderApplication) {
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    private val monitor = EngagementMonitor()
    private val counter = CheckpointCounter(app.settings.current.checkpointWords)
    private var tickJob: Job? = null
    private var focusJob: Job? = null
    private var struggleJob: Job? = null
    private var preJob: Job? = null

    private val _struggle = MutableStateFlow<StruggleKind?>(null)
    val struggle: StateFlow<StruggleKind?> = _struggle.asStateFlow()

    private val _preChapterOffer = MutableStateFlow<Int?>(null)
    val preChapterOffer: StateFlow<Int?> = _preChapterOffer.asStateFlow()
    private val preOffered = mutableSetOf<Int>()

    private val _checkpoint = MutableStateFlow<CheckpointQuiz?>(null)
    val checkpoint: StateFlow<CheckpointQuiz?> = _checkpoint.asStateFlow()

    private val _stopHint = MutableStateFlow<StopHint?>(null)
    val stopHint: StateFlow<StopHint?> = _stopHint.asStateFlow()
    private var stopHintRun = -1

    fun start() {
        tickJob?.cancel()
        tickJob = scope.launch {
            while (isActive) {
                delay(15_000)
                if (!model.isRestored || model.book.value.chapterWords == null) continue
                if (!app.tracker.isActive || busy) continue
                recordEngagement(model.book.value.wordPosition)
            }
        }
        focusJob?.cancel()
        focusJob = scope.launch { app.focus.state.collect { onFocus(it) } }
    }

    fun stop() {
        tickJob?.cancel()
        focusJob?.cancel()
        struggleJob?.cancel()
        preJob?.cancel()
    }

    fun release() {
        stop()
        scope.cancel()
    }

    /** Okur başka bir şeyle meşgulken (sesli okuma, hız okuma, pacer, yapay zekâ paneli) izleme yapılmaz. */
    private val busy: Boolean
        get() = model.speech.isActive || model.extras.rsvpOpen.value || model.pacerOpen.value ||
            model.ai.isPresented.value || model.study.value != null || model.hasSelection.value

    /** Konum değişti (kelime cinsinden). [jumped]: bölüm değişimi/atlama. */
    fun onPosition(pos: Double, jumped: Boolean) {
        counter.every = app.settings.current.checkpointWords
        if (jumped) {
            monitor.jumped()
            counter.jumped(pos)
            return
        }
        if (busy) {
            counter.jumped(pos)
            return
        }
        recordEngagement(pos)
        if (counter.record(pos) && app.settings.current.checkpointWords > 0 && _checkpoint.value == null) askCheckpoint()
    }

    private fun recordEngagement(pos: Double) {
        if (!app.settings.current.struggleHints || _struggle.value != null) return
        val k = monitor.record(System.currentTimeMillis(), pos, app.tracker.wordsPerMinute) ?: return
        _struggle.value = k
        struggleJob?.cancel()
        struggleJob = scope.launch {
            delay(30_000)
            _struggle.value = null
        }
    }

    fun struggleText(k: StruggleKind): String = when (k) {
        StruggleKind.skimming -> "Hızlı geçiyorsun, göz gezdiriyor gibisin."
        StruggleKind.rereading -> "Bu kısma birkaç kez döndün, zor gibi."
        StruggleKind.slow -> "Bu kısım ağır gidiyor gibi."
    }

    fun dismissStruggle() {
        _struggle.value = null
        struggleJob?.cancel()
        monitor.acknowledged(System.currentTimeMillis())
    }

    /** Ekrandaki paragrafları sade bir dille yeniden anlatır. */
    fun simplifyVisible() {
        dismissStruggle()
        scope.launch {
            val raw = model.evaluateJsString("window.__llmVisibleParagraphs()").orEmpty()
            val text = runCatching {
                val arr = JSONArray(raw)
                (0 until arr.length()).joinToString("\n\n") { arr.getJSONObject(it).optString("text") }
            }.getOrDefault("")
            if (text.isBlank()) {
                model.showAlert("Ekranda sadeleştirilecek metin bulunamadı.")
                return@launch
            }
            val cfg = app.settings.current.config(LLMTier.fast)
            model.ai.start(
                AIRequest(
                    title = "Sade anlatım",
                    system = Prompts.assistantSystem,
                    user = Prompts.simplify(text.take(12_000), model.book.value.title),
                    config = cfg,
                    maxTokens = 2048,
                    cacheKey = ResponseCache.key("simplify", cfg.cacheID, text)
                )
            )
        }
    }

    fun struggleSummarize() {
        dismissStruggle()
        model.summarizeChapter()
    }

    fun struggleListen() {
        dismissStruggle()
        if (!model.speech.isActive) model.toggleSpeech()
    }

    // ---- Bölüm başı sorular ----

    /** Bölüm yüklenip konum geri yüklendiğinde çağrılır. [startFraction]: bölümün açıldığı kaydırma oranı. */
    fun onChapterShown(startFraction: Double) {
        val cw = model.book.value.chapterWords ?: return
        val idx = model.chapterIndex.value
        if (!app.settings.current.preChapterQuestions || idx >= cw.size) return
        if (startFraction > 0.02 || cw[idx] < 600 || !preOffered.add(idx)) return
        _preChapterOffer.value = idx
        preJob?.cancel()
        preJob = scope.launch {
            delay(25_000)
            _preChapterOffer.value = null
        }
    }

    fun dismissPreChapter() {
        _preChapterOffer.value = null
        preJob?.cancel()
    }

    fun showPreChapter() {
        dismissPreChapter()
        scope.launch {
            val text = model.evaluateJsString("window.__llmChapterText()").orEmpty()
            if (text.trim().length < 300) {
                model.showAlert("Bu bölümde soru hazırlamak için yeterli metin yok.")
                return@launch
            }
            val idx = model.chapterIndex.value
            val cfg = app.settings.current.config(LLMTier.fast)
            model.ai.start(
                AIRequest(
                    title = "Bu bölüme başlarken",
                    system = Prompts.assistantSystem,
                    user = Prompts.preChapter(text.take(60_000), model.chapterTitle(idx), model.book.value.title),
                    config = cfg,
                    maxTokens = 1024,
                    cacheKey = ResponseCache.key("prech", cfg.cacheID, model.book.value.id, idx.toString())
                )
            )
        }
    }

    // ---- Ara soru ----

    private fun askCheckpoint() {
        scope.launch {
            val upto = model.evaluateJsString("window.__llmTextUpToViewport()").orEmpty()
            val maxChars = (counter.every * 7).coerceIn(2000, 12_000)
            val passage = if (upto.length > maxChars) upto.takeLast(maxChars) else upto
            if (passage.trim().length < 400) return@launch
            val q = CheckpointQuiz(passage)
            _checkpoint.value = q
            try {
                val out = LLMClient.complete(
                    app.settings.current.config(LLMTier.fast),
                    system = Prompts.assistantSystem,
                    user = Prompts.checkpoint(passage, model.book.value.title),
                    maxTokens = 400
                )
                val card = Prompts.parseFlashcard(out) ?: error("Soru üretilemedi")
                if (_checkpoint.value?.passage === passage) {
                    _checkpoint.value = q.copy(loading = false, question = card.first, answer = card.second)
                }
            } catch (e: Exception) {
                // Sessizce vazgeç: ara soru okumayı bölmemeli.
                if (_checkpoint.value?.passage === passage) _checkpoint.value = null
            }
        }
    }

    fun revealCheckpoint() {
        _checkpoint.value = _checkpoint.value?.copy(revealed = true)
    }

    fun dismissCheckpoint() {
        _checkpoint.value = null
    }

    fun addCheckpointCard() {
        val q = _checkpoint.value ?: return
        val question = q.question ?: return
        val answer = q.answer ?: return
        val quote = if (q.passage.length > 300) "…" + q.passage.takeLast(300) else q.passage
        val b = model.book.value
        val ok = app.vocab.addCard(question, answer, quote, b.id, b.title)
        _checkpoint.value = null
        model.showToast(if (ok) "Tekrar kartı eklendi" else "Bu kart zaten ekli")
    }

    // ---- İyi bırakma yeri ----

    private fun onFocus(f: FocusState) {
        if (_stopHint.value != null && f.phase != FocusPhase.focus) _stopHint.value = null
        if (!app.settings.current.stopHints || !model.isRestored) return
        if (f.phase != FocusPhase.focus || f.paused || f.goalKind != FocusGoalKind.timed) return
        if (!app.tracker.currentBook.equals(model.book.value.id, ignoreCase = true)) return
        val left = f.remainingSec
        if (left > 120 || left <= 5 || stopHintRun == f.runId) return
        stopHintRun = f.runId
        scope.launch { computeStopHint(left) }
    }

    private suspend fun computeStopHint(remaining: Int) {
        if (model.book.value.chapterWords == null) return
        val s = model.evaluateJsString("window.__llmNextBreak ? window.__llmNextBreak() : null")
        val breakWords = runCatching { JSONObject(s ?: "").optDouble("words").takeIf { !it.isNaN() } }.getOrNull()
        val t = app.tracker
        _stopHint.value = planStop(
            breakSeconds = breakWords?.let { t.secondsToRead(it) },
            chapterSeconds = t.secondsToRead(model.chapterWordsLeft),
            remainingSeconds = remaining
        )
    }

    fun stopHintText(h: StopHint): String {
        val where = if (h.isChapterEnd) "Bölüm sonuna" else "Sonraki sahne arasına"
        val d = durationText(h.seconds)
        return when (h.advice) {
            StopAdvice.withinTime -> "Odak süresi bitiyor · $where ~$d: orada bırakmak iyi olur."
            StopAdvice.extend -> "Odak süresi bitiyor · $where ~$d var."
            StopAdvice.far -> "Odak süresi bitiyor · doğal bir ara yakında değil (~$d)."
        }
    }

    private fun durationText(seconds: Double): String {
        val m = Math.round(seconds / 60.0).toInt()
        return if (seconds < 30) "<1 dk" else if (m < 60) "${maxOf(m, 1)} dk" else "${m / 60} sa ${m % 60} dk"
    }

    fun extendFocusToBreak() {
        val h = _stopHint.value ?: return
        _stopHint.value = null
        app.focus.extend(h.extendMinutes)
    }

    fun stopHintBookmark() {
        _stopHint.value = null
        model.toggleBookmark()
    }

    fun dismissStopHint() {
        _stopHint.value = null
    }

    companion object {
        /** BASE_SCRIPT'e ek: iyi bırakma yeri için sonraki sahne arası/başlığa kadar kelime sayısı. */
        val ENGAGE_JS = """
            (function () {
              if (window.__llmNextBreak) return;
              var BLOCKS = 'p,li,blockquote,h1,h2,h3,h4,h5,h6,dd,dt,figcaption';
              function plain(el) {
                if (!el.querySelector('rt')) return el.innerText || el.textContent || '';
                var c = el.cloneNode(true);
                c.querySelectorAll('rt').forEach(function (r) { r.remove(); });
                return c.textContent || '';
              }
              function isSceneBreak(el) {
                if (el.tagName === 'HR') return true;
                if (/^H[1-6]${'$'}/.test(el.tagName)) return true;
                var cls = (el.className && typeof el.className === 'string') ? el.className : '';
                if (/(scene|space-?break|section-?break|ornament|asterism|separator|dinkus)/i.test(cls)) return true;
                var t = (el.textContent || '').replace(/\s+/g, '');
                return t.length > 0 && t.length <= 12 && /^[*•·⁂§#~◆◇❧☙✦✧—–\-_=.oO0]+${'$'}/.test(t) && /[*•·⁂§#~◆◇❧☙✦✧]/.test(t);
              }
              window.__llmNextBreak = function () {
                var paged = !!document.getElementById('llm-paged');
                var mid = (paged ? window.innerWidth : window.innerHeight) * 0.5;
                var words = 0, seen = false;
                var els = document.querySelectorAll(BLOCKS + ',hr,div');
                for (var i = 0; i < els.length; i++) {
                  var el = els[i];
                  if (el.closest('.llm-tr')) continue;
                  var brk = isSceneBreak(el);
                  if (el.tagName === 'DIV' && !brk) continue;
                  if (!brk && el.querySelector(BLOCKS)) continue;
                  var r = el.getBoundingClientRect();
                  if (r.height === 0 && el.tagName !== 'HR') continue;
                  if ((paged ? r.right : r.bottom) <= mid) continue;
                  if (brk) {
                    if (seen) return JSON.stringify({ words: words });
                    continue;
                  }
                  seen = true;
                  var t = plain(el).trim();
                  if (t) words += t.split(/\s+/).length;
                  if (words > 8000) return 'null';
                }
                return 'null';
              };
            })();
        """.trimIndent()
    }
}
