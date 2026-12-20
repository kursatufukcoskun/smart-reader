package com.kursat.reader.model

import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import kotlinx.serialization.Serializable
import kotlinx.serialization.encodeToString
import kotlinx.serialization.json.Json
import java.io.File
import kotlin.math.floor
import kotlin.math.roundToInt

enum class FocusPhase { idle, focus, onBreak }
enum class FocusGoalKind { timed, chapters, pages }

@Serializable
data class FocusSession(
    val start: String,
    val end: String,
    val minutes: Int,
    val bookID: String? = null,
    val readSeconds: Double = 0.0,
    val words: Int = 0,
    val highlights: Int = 0,
    val goalLabel: String = ""
) {
    val pages: Double get() = words / Book.WORDS_PER_PAGE
}

data class FocusState(
    val phase: FocusPhase = FocusPhase.idle,
    val goalKind: FocusGoalKind = FocusGoalKind.timed,
    val goalTarget: Int = 25,
    val paused: Boolean = false,
    val focusMinutes: Int = 25,
    val breakMinutes: Int = 5,
    val remainingSec: Int = 0,
    val elapsedSec: Int = 0,
    val chaptersDone: Int = 0,
    val pagesRead: Double = 0.0,
    val finished: FocusSession? = null,
    val breakFinished: Boolean = false,
    /** Her yeni oturumda artar (arayüz "bu oturum için gösterildi" takibi için). */
    val runId: Int = 0
) {
    val isRunning: Boolean get() = phase != FocusPhase.idle

    private fun fmt(sec: Int): String {
        val s = sec.coerceAtLeast(0)
        return String.format("%02d:%02d", s / 60, s % 60)
    }

    val clock: String
        get() {
            if (phase == FocusPhase.onBreak || goalKind == FocusGoalKind.timed) return fmt(remainingSec)
            return when (goalKind) {
                FocusGoalKind.chapters -> if (goalTarget == 1) "Bölüm sonu · ${fmt(elapsedSec)}" else "$chaptersDone/$goalTarget bölüm · ${fmt(elapsedSec)}"
                FocusGoalKind.pages -> "${floor(pagesRead).toInt()}/$goalTarget s · ${fmt(elapsedSec)}"
                FocusGoalKind.timed -> fmt(remainingSec)
            }
        }
}

/**
 * Odak modu: Pomodoro (dakika) veya kitap ritimli hedef (bölüm sonu / N bölüm / N sayfa).
 * Oturumlar yerelde saklanır (senkronlanmaz).
 */
class FocusController(
    private val tracker: ReadingTracker,
    private val highlights: HighlightStore
) {
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)
    private val json = Json { ignoreUnknownKeys = true; encodeDefaults = true }
    private val file: File get() = File(Paths.base, "focus-sessions.json")

    private val _state = MutableStateFlow(FocusState())
    val state: StateFlow<FocusState> = _state.asStateFlow()

    private val _sessions = MutableStateFlow(loadSessions())
    val sessions: StateFlow<List<FocusSession>> = _sessions.asStateFlow()

    private var timerJob: Job? = null
    private var startedAt: String = ""
    private var secAtStart: Double = 0.0
    private var wordsAtStart: Int = 0
    private var hlAtStart: Int = 0
    private var startChapter: Int = 0
    private var activeBookID: String? = null

    private fun totalReadSeconds(): Double = tracker.entriesFor(null).sumOf { it.seconds }
    private fun totalReadWords(): Int = tracker.entriesFor(null).sumOf { it.words }

    private fun loadSessions(): List<FocusSession> {
        if (!file.exists()) return emptyList()
        return runCatching { json.decodeFromString<List<FocusSession>>(file.readText()) }.getOrDefault(emptyList())
    }

    private fun saveSessions(list: List<FocusSession>) {
        _sessions.value = list
        runCatching { file.writeText(json.encodeToString(list)) }
    }

    private fun beginRun(kind: FocusGoalKind, target: Int, focusMin: Int, breakMin: Int, bookID: String?, curChapter: Int = 0) {
        timerJob?.cancel()
        startedAt = IsoDate.now()
        secAtStart = totalReadSeconds()
        wordsAtStart = totalReadWords()
        hlAtStart = highlights.items.value.size
        startChapter = curChapter
        activeBookID = bookID
        _state.value = FocusState(
            phase = FocusPhase.focus,
            goalKind = kind,
            goalTarget = target,
            paused = false,
            focusMinutes = focusMin,
            breakMinutes = breakMin,
            remainingSec = if (kind == FocusGoalKind.timed) focusMin * 60 else 0,
            elapsedSec = 0,
            chaptersDone = 0,
            pagesRead = 0.0,
            runId = _state.value.runId + 1
        )
        timerJob = scope.launch {
            while (isActive) {
                delay(1000)
                tick()
            }
        }
    }

    fun startTimed(minutes: Int, breakMin: Int = 5, bookID: String? = null) {
        val m = minutes.coerceIn(1, 240)
        beginRun(FocusGoalKind.timed, m, m, breakMin, bookID)
    }

    fun startChapterGoal(chapters: Int, currentChapter: Int, breakMin: Int = 5, bookID: String? = null) {
        val c = chapters.coerceIn(1, 20)
        beginRun(FocusGoalKind.chapters, c, _state.value.focusMinutes, breakMin, bookID, curChapter = currentChapter)
    }

    fun startPageGoal(pages: Int, breakMin: Int = 5, bookID: String? = null) {
        val p = pages.coerceIn(1, 200)
        beginRun(FocusGoalKind.pages, p, _state.value.focusMinutes, breakMin, bookID)
    }

    fun onReadingProgress(bookID: String, chapterIndex: Int, atChapterEnd: Boolean) {
        val cur = _state.value
        if (cur.phase != FocusPhase.focus || cur.paused || cur.goalKind != FocusGoalKind.chapters) return
        if (activeBookID != null && !activeBookID.equals(bookID, ignoreCase = true)) return
        val passed = (chapterIndex - startChapter) + if (atChapterEnd) 1 else 0
        if (passed > cur.chaptersDone) {
            _state.value = cur.copy(chaptersDone = passed)
            if (passed >= cur.goalTarget && cur.elapsedSec >= 20) {
                completeFocus()
            }
        }
    }

    private fun tick() {
        val cur = _state.value
        if (cur.paused || cur.phase == FocusPhase.idle) return
        if (cur.phase == FocusPhase.onBreak) {
            val nextRem = cur.remainingSec - 1
            if (nextRem <= 0) {
                completeBreak()
            } else {
                _state.value = cur.copy(remainingSec = nextRem)
            }
            return
        }
        val nextElapsed = cur.elapsedSec + 1
        val pagesNow = ((totalReadWords() - wordsAtStart) / Book.WORDS_PER_PAGE).coerceAtLeast(0.0)
        if (cur.goalKind == FocusGoalKind.timed) {
            val nextRem = cur.remainingSec - 1
            _state.value = cur.copy(elapsedSec = nextElapsed, remainingSec = nextRem, pagesRead = pagesNow)
            if (nextRem <= 0) completeFocus()
        } else {
            _state.value = cur.copy(elapsedSec = nextElapsed, pagesRead = pagesNow)
            if (cur.goalKind == FocusGoalKind.pages && pagesNow >= cur.goalTarget && nextElapsed >= 15) {
                completeFocus()
            }
        }
    }

    fun pauseResume() {
        val cur = _state.value
        if (!cur.isRunning) return
        _state.value = cur.copy(paused = !cur.paused)
    }

    fun stop(save: Boolean = true) {
        val cur = _state.value
        if (cur.phase == FocusPhase.focus && save && cur.elapsedSec >= 60) {
            completeFocus(earlySec = cur.elapsedSec)
            return
        }
        timerJob?.cancel()
        _state.value = cur.copy(phase = FocusPhase.idle, paused = false, remainingSec = 0, elapsedSec = 0)
    }

    fun skipBreak() = completeBreak()

    /** Süreli odak oturumunu uzatır (iyi bir bırakma yerine varmak için). */
    fun extend(minutes: Int) {
        val cur = _state.value
        if (cur.phase != FocusPhase.focus || cur.goalKind != FocusGoalKind.timed || minutes <= 0) return
        _state.value = cur.copy(focusMinutes = cur.focusMinutes + minutes, remainingSec = cur.remainingSec + minutes * 60)
    }

    fun ackFinished() {
        _state.value = _state.value.copy(finished = null)
    }

    fun ackBreak() {
        _state.value = _state.value.copy(breakFinished = false)
    }

    private fun goalLabel(cur: FocusState): String = when (cur.goalKind) {
        FocusGoalKind.timed -> "${cur.focusMinutes} dk"
        FocusGoalKind.chapters -> if (cur.goalTarget == 1) "Bölüm sonu" else "${cur.goalTarget} bölüm"
        FocusGoalKind.pages -> "${cur.goalTarget} sayfa"
    }

    private fun completeFocus(earlySec: Int? = null) {
        val cur = _state.value
        val durSec = earlySec ?: if (cur.goalKind == FocusGoalKind.timed) cur.focusMinutes * 60 else cur.elapsedSec
        val mins = (durSec / 60.0).roundToInt().coerceAtLeast(1)
        val session = FocusSession(
            start = startedAt.ifEmpty { IsoDate.now() },
            end = IsoDate.now(),
            minutes = mins,
            bookID = activeBookID,
            readSeconds = (totalReadSeconds() - secAtStart).coerceAtLeast(0.0),
            words = (totalReadWords() - wordsAtStart).coerceAtLeast(0),
            highlights = (highlights.items.value.size - hlAtStart).coerceAtLeast(0),
            goalLabel = goalLabel(cur)
        )
        saveSessions(_sessions.value + session)
        if (earlySec != null || cur.breakMinutes <= 0) {
            timerJob?.cancel()
            _state.value = cur.copy(phase = FocusPhase.idle, paused = false, finished = session)
        } else {
            _state.value = cur.copy(
                phase = FocusPhase.onBreak,
                paused = false,
                remainingSec = cur.breakMinutes * 60,
                finished = session
            )
        }
    }

    private fun completeBreak() {
        timerJob?.cancel()
        _state.value = _state.value.copy(phase = FocusPhase.idle, paused = false, breakFinished = true)
    }
}
