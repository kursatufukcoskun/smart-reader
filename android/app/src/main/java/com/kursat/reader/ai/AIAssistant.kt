package com.kursat.reader.ai

import com.kursat.reader.model.LLMConfig
import com.kursat.reader.model.VocabDraft
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch
import java.util.UUID

data class AIRequest(
    val title: String,
    val system: String,
    val user: String,
    val config: LLMConfig,
    val maxTokens: Int = 2048,
    val cacheKey: String? = null,
    val vocab: VocabDraft? = null,
    val imageBase64: String? = null,
    val imageMime: String = "image/png"
)

data class AIFollowUp(
    val id: String = UUID.randomUUID().toString(),
    val isUser: Boolean,
    val text: String
)

class AIAssistant {
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)

    private val _isPresented = MutableStateFlow(false)
    val isPresented: StateFlow<Boolean> = _isPresented.asStateFlow()

    private val _title = MutableStateFlow("")
    val title: StateFlow<String> = _title.asStateFlow()

    private val _text = MutableStateFlow("")
    val text: StateFlow<String> = _text.asStateFlow()

    private val _followUps = MutableStateFlow<List<AIFollowUp>>(emptyList())
    val followUps: StateFlow<List<AIFollowUp>> = _followUps.asStateFlow()

    private val _isStreaming = MutableStateFlow(false)
    val isStreaming: StateFlow<Boolean> = _isStreaming.asStateFlow()

    private val _error = MutableStateFlow<String?>(null)
    val error: StateFlow<String?> = _error.asStateFlow()

    private val _vocabDraft = MutableStateFlow<VocabDraft?>(null)
    val vocabDraft: StateFlow<VocabDraft?> = _vocabDraft.asStateFlow()

    private var job: Job? = null
    private var lastRequest: AIRequest? = null

    val canFollowUp: Boolean get() = lastRequest != null && _text.value.isNotEmpty() && _error.value == null

    fun start(req: AIRequest) {
        job?.cancel()
        lastRequest = req
        _vocabDraft.value = req.vocab
        _title.value = req.title
        _text.value = ""
        _followUps.value = emptyList()
        _error.value = null
        _isPresented.value = true

        val key = req.cacheKey
        if (key != null) {
            val cached = ResponseCache.get(key)
            if (cached != null) {
                _text.value = cached
                _isStreaming.value = false
                return
            }
        }

        _isStreaming.value = true
        job = scope.launch {
            val sb = StringBuilder()
            try {
                LLMClient.stream(req.config, system = req.system, user = req.user, maxTokens = req.maxTokens, imageBase64 = req.imageBase64, imageMime = req.imageMime)
                    .collect { chunk ->
                        sb.append(chunk)
                        _text.value = sb.toString()
                    }
                val finalStr = sb.toString()
                if (key != null && finalStr.isNotEmpty()) {
                    ResponseCache.set(key, finalStr)
                }
            } catch (e: Exception) {
                if (job?.isCancelled != true) {
                    _error.value = e.message ?: "Bilinmeyen hata"
                }
            } finally {
                _isStreaming.value = false
            }
        }
    }

    /** Mevcut açıklama/izleme bağlamında takip sorusu sorar. */
    fun askFollowUp(question: String) {
        val trimmed = question.trim()
        val req = lastRequest ?: return
        if (trimmed.isEmpty() || _isStreaming.value || _text.value.isEmpty()) return

        _error.value = null
        val userMsg = AIFollowUp(isUser = true, text = trimmed)
        val prior = _followUps.value + userMsg
        val turns = ArrayList<ChatTurn>().apply {
            add(ChatTurn(ChatTurn.Role.user, req.user))
            add(ChatTurn(ChatTurn.Role.assistant, _text.value))
            prior.filter { it.text.isNotEmpty() }.forEach {
                add(ChatTurn(if (it.isUser) ChatTurn.Role.user else ChatTurn.Role.assistant, it.text))
            }
        }
        val replyMsg = AIFollowUp(isUser = false, text = "")
        _followUps.value = prior + replyMsg
        val replyId = replyMsg.id

        _isStreaming.value = true
        job = scope.launch {
            val sb = StringBuilder()
            try {
                LLMClient.streamChat(req.config, system = Prompts.technicalSystem, context = "", turns = turns, maxTokens = req.maxTokens)
                    .collect { chunk ->
                        sb.append(chunk)
                        val cur = sb.toString()
                        _followUps.value = _followUps.value.map { if (it.id == replyId) it.copy(text = cur) else it }
                    }
            } catch (e: Exception) {
                if (job?.isCancelled != true) {
                    _error.value = e.message ?: "Bilinmeyen hata"
                    _followUps.value = _followUps.value.filterNot { it.id == replyId && it.text.isEmpty() }
                }
            } finally {
                _isStreaming.value = false
            }
        }
    }

    fun showError(title: String, message: String) {
        job?.cancel()
        lastRequest = null
        _vocabDraft.value = null
        _title.value = title
        _text.value = ""
        _followUps.value = emptyList()
        _error.value = message
        _isStreaming.value = false
        _isPresented.value = true
    }

    fun retry() {
        lastRequest?.let { start(it) }
    }

    fun dismiss() {
        _isPresented.value = false
        cancel()
    }

    fun cancel() {
        job?.cancel()
        job = null
        _isStreaming.value = false
    }
}
