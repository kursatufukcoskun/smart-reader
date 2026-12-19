package com.kursat.reader.ui.shared

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.FilterChip
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.kursat.reader.ReaderApplication
import com.kursat.reader.ai.AIAssistant
import com.kursat.reader.ai.AIRequest
import com.kursat.reader.ai.Prompts
import com.kursat.reader.ai.ResponseCache
import com.kursat.reader.model.Book
import com.kursat.reader.model.BookMarkdownExporter
import com.kursat.reader.model.DurationText
import com.kursat.reader.model.JournalEntry
import com.kursat.reader.model.LLMTier
import java.time.LocalDate
import java.time.temporal.ChronoUnit

/** Kitap karnesi: okuma süresi, gün/oturum sayısı, vurgu-not-kelime sayıları ve vurgulardan yapay zekâ kapanış özeti. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun BookWrapUpSheet(book: Book, onDismiss: () -> Unit) {
    val app = LocalContext.current.applicationContext as ReaderApplication
    val allEntries by app.tracker.entries.collectAsState()
    val vocabEntries by app.vocab.entries.collectAsState()
    val allJournal by app.journal.items.collectAsState()
    val ai = remember { AIAssistant() }

    val entries = remember(allEntries, book.id) { allEntries.filter { it.bookID.equals(book.id, ignoreCase = true) } }
    val seconds = entries.sumOf { it.seconds }
    val sessions = entries.sumOf { it.sessions }
    val days = entries.map { it.day }.toSet().size
    val span = run {
        val dates = entries.mapNotNull { runCatching { LocalDate.parse(it.day) }.getOrNull() }
        val lo = dates.minOrNull()
        val hi = dates.maxOrNull()
        if (lo == null || hi == null) 0 else (ChronoUnit.DAYS.between(lo, hi) + 1).toInt()
    }
    val marks = remember(book.id) { app.highlights.forBook(book.id).filter { !it.isInsight } }
    val notes = marks.count { it.note.isNotEmpty() }
    val journalEntries = remember(allJournal, book.id) { app.journal.forBook(book.id) }
    val words = vocabEntries.count { it.bookID.equals(book.id, ignoreCase = true) && !it.isCard }
    val cards = vocabEntries.count { it.bookID.equals(book.id, ignoreCase = true) && it.isCard }

    fun summarize() {
        val sb = StringBuilder()
        for (h in marks) {
            sb.append("- \"").append(h.text.replace('\n', ' ')).append('"')
            if (h.note.isNotEmpty()) sb.append(" — not: ").append(h.note)
            sb.append('\n')
        }
        if (journalEntries.isNotEmpty()) {
            sb.append("\nOkurun bölüm sonu günlüğü:\n")
            for (j in journalEntries) {
                sb.append("- ").append(j.chapterTitle)
                if (!j.mood.isNullOrEmpty()) sb.append(" (").append(j.mood).append(")")
                if (j.note.isNotEmpty()) sb.append(": ").append(j.note)
                sb.append('\n')
            }
        }
        val body = sb.toString().take(60_000)
        val cfg = app.settings.current.config(LLMTier.smart)
        ai.start(
            AIRequest(
                title = "Kapanış özeti: ${book.title}",
                system = Prompts.summarySystem,
                user = Prompts.wrapUp(book.title, book.author, body),
                config = cfg,
                maxTokens = 2048,
                cacheKey = ResponseCache.key("wrapup", cfg.cacheID, book.id, body)
            )
        )
    }

    @Composable
    fun Tile(value: String, label: String, modifier: Modifier) {
        Surface(shape = androidx.compose.foundation.shape.RoundedCornerShape(14.dp), tonalElevation = 3.dp, modifier = modifier) {
            Column(
                modifier = Modifier.padding(vertical = 14.dp, horizontal = 8.dp),
                horizontalAlignment = Alignment.CenterHorizontally
            ) {
                Text(value, fontSize = 22.sp, fontWeight = FontWeight.SemiBold)
                Text(label, style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant, textAlign = TextAlign.Center)
            }
        }
    }

    ModalBottomSheet(onDismissRequest = onDismiss) {
        Column(
            modifier = Modifier.fillMaxWidth().verticalScroll(rememberScrollState()).padding(horizontal = 20.dp, vertical = 8.dp),
            verticalArrangement = Arrangement.spacedBy(16.dp),
            horizontalAlignment = Alignment.CenterHorizontally
        ) {
            Text("🎉", fontSize = 44.sp)
            Text("Kitabı tamamladın!", style = MaterialTheme.typography.titleLarge, fontWeight = FontWeight.Bold)
            Text(book.title, style = MaterialTheme.typography.titleMedium, textAlign = TextAlign.Center)
            if (book.author.isNotEmpty()) {
                Text(book.author, style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
            Row(horizontalArrangement = Arrangement.spacedBy(10.dp), modifier = Modifier.fillMaxWidth()) {
                Tile(DurationText.text(seconds), "okuma süresi", Modifier.weight(1f))
                Tile("${if (span > 0) span else days}", if (span > 1) "günde ($days gün okudun)" else "gün", Modifier.weight(1f))
                Tile("$sessions", "oturum", Modifier.weight(1f))
            }
            Row(horizontalArrangement = Arrangement.spacedBy(10.dp), modifier = Modifier.fillMaxWidth()) {
                Tile("${marks.size}", "vurgu ($notes not)", Modifier.weight(1f))
                Tile("$words", "öğrenilen kelime", Modifier.weight(1f))
                Tile("${journalEntries.size}", "bölüm günlüğü", Modifier.weight(1f))
                Tile("$cards", "tekrar kartı", Modifier.weight(1f))
            }
            if (journalEntries.isNotEmpty()) {
                Column(modifier = Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    Text("Okuma günlüğün", style = MaterialTheme.typography.titleSmall, fontWeight = FontWeight.SemiBold)
                    journalEntries.forEach { j ->
                        Surface(
                            shape = androidx.compose.foundation.shape.RoundedCornerShape(12.dp),
                            tonalElevation = 2.dp,
                            modifier = Modifier.fillMaxWidth()
                        ) {
                            Row(
                                modifier = Modifier.padding(12.dp),
                                horizontalArrangement = Arrangement.spacedBy(10.dp),
                                verticalAlignment = Alignment.Top
                            ) {
                                Text(j.mood ?: "✍️", fontSize = 18.sp)
                                Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
                                    Text(j.chapterTitle, style = MaterialTheme.typography.labelLarge, fontWeight = FontWeight.SemiBold)
                                    if (j.note.isNotEmpty()) {
                                        Text(j.note, style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                                    }
                                }
                            }
                        }
                    }
                }
            }
            Button(onClick = { summarize() }, enabled = marks.isNotEmpty() || journalEntries.isNotEmpty(), modifier = Modifier.fillMaxWidth()) {
                Text("Vurgularımdan kapanış özeti oluştur")
            }
            val ctx = LocalContext.current
            androidx.compose.material3.OutlinedButton(
                onClick = {
                    val md = BookMarkdownExporter.export(
                        book = book,
                        totalSeconds = seconds,
                        highlights = app.highlights.forBook(book.id),
                        journal = journalEntries,
                        cards = app.bookCards.forBook(book.id)
                    )
                    val send = android.content.Intent(android.content.Intent.ACTION_SEND).apply {
                        type = "text/markdown"
                        putExtra(android.content.Intent.EXTRA_SUBJECT, "${book.title}.md")
                        putExtra(android.content.Intent.EXTRA_TEXT, md)
                    }
                    ctx.startActivity(android.content.Intent.createChooser(send, "Obsidian / Markdown dışa aktar"))
                },
                modifier = Modifier.fillMaxWidth()
            ) {
                Text("Obsidian / Markdown dışa aktar")
            }
            if (marks.isEmpty() && journalEntries.isEmpty()) {
                Text(
                    "Bu kitaptan henüz vurgu ya da bölüm notu olmadığı için özet oluşturulamıyor.",
                    style = MaterialTheme.typography.bodySmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant
                )
            }
            Column(modifier = Modifier.padding(bottom = 24.dp)) {}
        }
    }
    AIPanelSheet(ai = ai, vocab = app.vocab)
}

/** Bölüm sonu nefes anı: 1-2 cümlelik serbest izlenim ve duygu etiketi. */
@OptIn(ExperimentalLayoutApi::class)
@Composable
fun ChapterJournalDialog(
    bookID: String,
    chapter: Int,
    chapterTitle: String,
    nextEstimate: String? = null,
    onDismiss: () -> Unit
) {
    val app = LocalContext.current.applicationContext as ReaderApplication
    val existing = remember(bookID, chapter) { app.journal.forChapter(bookID, chapter) }
    var mood by remember(existing) { mutableStateOf(existing?.mood) }
    var note by remember(existing) { mutableStateOf(existing?.note.orEmpty()) }

    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text("Bölüm sonu nefes anı") },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                Text(chapterTitle, style = MaterialTheme.typography.titleSmall, fontWeight = FontWeight.SemiBold)
                if (nextEstimate != null) {
                    Text("Sıradaki bölüm ~$nextEstimate", style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                }
                FlowRow(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                    JournalEntry.moods.forEach { (emoji, label) ->
                        FilterChip(
                            selected = mood == emoji,
                            onClick = { mood = if (mood == emoji) null else emoji },
                            label = { Text("$emoji $label") }
                        )
                    }
                }
                OutlinedTextField(
                    value = note,
                    onValueChange = { note = it },
                    placeholder = { Text("Bu bölümde aklında ne kaldı veya ne hissettin?") },
                    minLines = 2,
                    maxLines = 4,
                    modifier = Modifier.fillMaxWidth()
                )
            }
        },
        confirmButton = {
            TextButton(onClick = {
                app.journal.upsert(bookID, chapter, chapterTitle, mood, note)
                app.sync.syncSoon()
                onDismiss()
            }) { Text("Günlüğe kaydet") }
        },
        dismissButton = {
            TextButton(onClick = onDismiss) { Text("Kapat") }
        }
    )
}
