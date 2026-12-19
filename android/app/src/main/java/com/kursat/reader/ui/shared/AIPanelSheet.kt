package com.kursat.reader.ui.shared

import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import androidx.compose.foundation.background
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.Send
import androidx.compose.material.icons.filled.AddCircle
import androidx.compose.material.icons.filled.CheckCircle
import androidx.compose.material.icons.filled.ContentCopy
import androidx.compose.material.icons.filled.Warning
import androidx.compose.material3.AssistChip
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.kursat.reader.ai.AIAssistant
import com.kursat.reader.model.VocabStore

private val QUICK_FOLLOW_UPS = listOf(
    "Daha basit anlat",
    "Başka örnekle göster",
    "Kodla göster"
)

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun AIPanelSheet(
    ai: AIAssistant,
    vocab: VocabStore
) {
    val isPresented by ai.isPresented.collectAsState()
    if (!isPresented) return

    val title by ai.title.collectAsState()
    val text by ai.text.collectAsState()
    val followUps by ai.followUps.collectAsState()
    val isStreaming by ai.isStreaming.collectAsState()
    val error by ai.error.collectAsState()
    val vocabDraft by ai.vocabDraft.collectAsState()
    val vocabEntries by vocab.entries.collectAsState()
    val context = LocalContext.current

    var input by remember { mutableStateOf("") }
    val scrollState = rememberScrollState()

    LaunchedEffect(followUps.size) {
        if (followUps.isNotEmpty()) {
            scrollState.animateScrollTo(scrollState.maxValue)
        }
    }

    fun sendFollowUp(q: String? = null) {
        val raw = q ?: input
        val trimmed = raw.trim()
        if (trimmed.isEmpty() || isStreaming) return
        if (q == null) input = ""
        ai.askFollowUp(trimmed)
    }

    fun copyAllText(): String {
        if (followUps.isEmpty()) return text
        return buildString {
            append(text)
            followUps.filter { it.text.isNotEmpty() }.forEach { m ->
                append("\n\n---\n\n")
                append(if (m.isUser) "Soru: " else "Yanıt: ")
                append(m.text)
            }
        }
    }

    ModalBottomSheet(onDismissRequest = { ai.dismiss() }) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .heightIn(min = 300.dp, max = 680.dp)
                .imePadding()
                .padding(bottom = 16.dp)
        ) {
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 20.dp, vertical = 8.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.SpaceBetween
            ) {
                TextButton(onClick = { ai.dismiss() }) { Text("Kapat") }
                Text(
                    text = title,
                    style = MaterialTheme.typography.titleMedium,
                    fontWeight = FontWeight.SemiBold,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.weight(1f).padding(horizontal = 8.dp)
                )
                Row(verticalAlignment = Alignment.CenterVertically) {
                    if (isStreaming) {
                        CircularProgressIndicator(modifier = Modifier.size(18.dp), strokeWidth = 2.dp)
                        Spacer(Modifier.width(8.dp))
                    }
                    IconButton(
                        onClick = {
                            val cb = context.getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager
                            cb.setPrimaryClip(ClipData.newPlainText("AI", copyAllText()))
                        },
                        enabled = text.isNotEmpty()
                    ) {
                        Icon(Icons.Default.ContentCopy, contentDescription = "Kopyala")
                    }
                }
            }
            HorizontalDivider()

            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .weight(1f, fill = false)
                    .verticalScroll(scrollState)
                    .padding(20.dp),
                verticalArrangement = Arrangement.spacedBy(14.dp)
            ) {
                if (followUps.isEmpty()) {
                    error?.let { err ->
                        Row(
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(8.dp)
                        ) {
                            Icon(Icons.Default.Warning, contentDescription = null, tint = MaterialTheme.colorScheme.error)
                            Text(err, color = MaterialTheme.colorScheme.error)
                        }
                        Button(onClick = { ai.retry() }) {
                            Text("Tekrar dene")
                        }
                    }
                }

                if (text.isEmpty() && isStreaming && error == null) {
                    Row(
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(10.dp)
                    ) {
                        CircularProgressIndicator(modifier = Modifier.size(20.dp), strokeWidth = 2.dp)
                        Text("Yapay zekâ düşünüyor…", color = MaterialTheme.colorScheme.onSurfaceVariant)
                    }
                }

                if (text.isNotEmpty()) {
                    RichMarkdownText(
                        text = text,
                        fontSize = 17.sp,
                        lineHeight = 25.sp
                    )
                }

                val draft = vocabDraft
                if (draft != null && !isStreaming && text.isNotEmpty() && error == null) {
                    val saved = vocabEntries.any {
                        it.bookID?.equals(draft.bookID, ignoreCase = true) == true &&
                            it.word.equals(draft.word, ignoreCase = true)
                    }
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Button(
                            onClick = { vocab.add(draft, explanation = text) },
                            colors = if (saved) {
                                ButtonDefaults.buttonColors(containerColor = Color(0xFF34C759))
                            } else ButtonDefaults.buttonColors()
                        ) {
                            Icon(
                                imageVector = if (saved) Icons.Default.CheckCircle else Icons.Default.AddCircle,
                                contentDescription = null,
                                modifier = Modifier.size(18.dp)
                            )
                            Spacer(Modifier.width(8.dp))
                            Text(if (saved) "Defterde (güncelle)" else "Deftere ekle")
                        }
                        PronounceButton(draft.word, draft.paragraph)
                    }
                }

                if (followUps.isNotEmpty()) {
                    HorizontalDivider(modifier = Modifier.padding(vertical = 4.dp))
                    followUps.forEach { msg ->
                        if (msg.isUser) {
                            Row(
                                modifier = Modifier.fillMaxWidth(),
                                horizontalArrangement = Arrangement.End
                            ) {
                                Box(
                                    modifier = Modifier
                                        .padding(start = 36.dp)
                                        .clip(RoundedCornerShape(14.dp))
                                        .background(MaterialTheme.colorScheme.primaryContainer)
                                        .padding(horizontal = 13.dp, vertical = 9.dp)
                                ) {
                                    Text(
                                        text = msg.text,
                                        color = MaterialTheme.colorScheme.onPrimaryContainer,
                                        fontSize = 15.sp
                                    )
                                }
                            }
                        } else {
                            Box(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .clip(RoundedCornerShape(12.dp))
                                    .background(MaterialTheme.colorScheme.surfaceVariant.copy(alpha = 0.5f))
                                    .padding(12.dp)
                            ) {
                                if (msg.text.isEmpty() && isStreaming) {
                                    Row(
                                        verticalAlignment = Alignment.CenterVertically,
                                        horizontalArrangement = Arrangement.spacedBy(8.dp)
                                    ) {
                                        CircularProgressIndicator(modifier = Modifier.size(16.dp), strokeWidth = 2.dp)
                                        Text("Yanıtlanıyor…", color = MaterialTheme.colorScheme.onSurfaceVariant)
                                    }
                                } else {
                                    RichMarkdownText(
                                        text = msg.text,
                                        fontSize = 16.sp,
                                        lineHeight = 24.sp
                                    )
                                }
                            }
                        }
                    }
                    error?.let { err ->
                        Row(
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(8.dp)
                        ) {
                            Icon(Icons.Default.Warning, contentDescription = null, tint = MaterialTheme.colorScheme.error)
                            Text(err, color = MaterialTheme.colorScheme.error)
                        }
                    }
                }
            }

            if (ai.canFollowUp || followUps.isNotEmpty()) {
                HorizontalDivider()
                Column(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(horizontal = 16.dp, vertical = 10.dp),
                    verticalArrangement = Arrangement.spacedBy(8.dp)
                ) {
                    if (followUps.isEmpty() && !isStreaming) {
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .horizontalScroll(rememberScrollState()),
                            horizontalArrangement = Arrangement.spacedBy(8.dp)
                        ) {
                            QUICK_FOLLOW_UPS.forEach { prompt ->
                                AssistChip(
                                    onClick = { sendFollowUp(prompt) },
                                    label = { Text(prompt, fontSize = 12.sp) }
                                )
                            }
                        }
                    }

                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(8.dp)
                    ) {
                        OutlinedTextField(
                            value = input,
                            onValueChange = { input = it },
                            placeholder = { Text("Takip sorusu sor…") },
                            modifier = Modifier.weight(1f),
                            maxLines = 3,
                            shape = RoundedCornerShape(20.dp),
                            keyboardOptions = KeyboardOptions(imeAction = ImeAction.Send),
                            keyboardActions = KeyboardActions(onSend = { sendFollowUp() })
                        )
                        IconButton(
                            onClick = { sendFollowUp() },
                            enabled = input.isNotBlank() && !isStreaming
                        ) {
                            Icon(
                                Icons.AutoMirrored.Filled.Send,
                                contentDescription = "Gönder",
                                tint = if (input.isNotBlank() && !isStreaming)
                                    MaterialTheme.colorScheme.primary
                                else
                                    MaterialTheme.colorScheme.onSurfaceVariant.copy(alpha = 0.4f)
                            )
                        }
                    }
                }
            }
        }
    }
}

