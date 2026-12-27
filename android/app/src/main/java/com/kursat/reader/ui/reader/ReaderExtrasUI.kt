package com.kursat.reader.ui.reader

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.Delete
import androidx.compose.material.icons.filled.Edit
import androidx.compose.material.icons.filled.Pause
import androidx.compose.material.icons.filled.PlayArrow
import androidx.compose.material.icons.filled.Remove
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.Replay
import androidx.compose.material.icons.filled.SkipPrevious
import androidx.compose.material.icons.filled.AutoAwesome
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.Card
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.FilterChip
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Slider
import androidx.compose.material3.Surface
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.kursat.reader.model.BookCard
import com.kursat.reader.model.BookCardStore
import com.kursat.reader.model.IsoDate
import com.kursat.reader.model.ReaderSettings
import com.kursat.reader.model.ReaderTheme
import kotlinx.coroutines.delay
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import java.time.Duration
import java.time.Instant

// ---------------------------------------------------------------------------------------------
// Konum çakışması
// ---------------------------------------------------------------------------------------------

fun relativeTime(iso: String?): String {
    val t = IsoDate.parseOrNull(iso) ?: return ""
    val d = Duration.between(t, Instant.now())
    return when {
        d.toMinutes() < 1 -> "az önce"
        d.toMinutes() < 60 -> "${d.toMinutes()} dk önce"
        d.toHours() < 24 -> "${d.toHours()} saat önce"
        d.toDays() < 30 -> "${d.toDays()} gün önce"
        else -> "${d.toDays() / 30} ay önce"
    }
}

/** Başka cihazda farklı bir konum varsa iki konumu yan yana gösterir; hangisinin korunacağı sorulur. */
@Composable
fun PositionConflictDialog(local: PosInfo, remote: PosInfo, onChoice: (ConflictChoice) -> Unit, onDismiss: () -> Unit) {
    @Composable
    fun PosCard(title: String, info: PosInfo, highlight: Boolean, modifier: Modifier) {
        Surface(
            shape = RoundedCornerShape(12.dp),
            tonalElevation = if (highlight) 6.dp else 1.dp,
            border = androidx.compose.foundation.BorderStroke(if (highlight) 2.dp else 1.dp, if (highlight) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.outlineVariant),
            modifier = modifier
        ) {
            Column(modifier = Modifier.padding(12.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                Text(title, style = MaterialTheme.typography.labelLarge)
                Text(info.where, style = MaterialTheme.typography.titleSmall, maxLines = 2, overflow = TextOverflow.Ellipsis)
                LinearProgressIndicator(progress = { info.progress.toFloat().coerceIn(0f, 1f) }, modifier = Modifier.fillMaxWidth())
                Text(
                    "%${(info.progress * 100).toInt()}" + (if (info.whenIso == null) "" else " · ${relativeTime(info.whenIso)}"),
                    style = MaterialTheme.typography.bodySmall
                )
                if (!info.snippet.isNullOrEmpty()) {
                    Text("“${info.snippet}…”", fontFamily = FontFamily.Serif, fontStyle = FontStyle.Italic, fontSize = 13.sp)
                }
            }
        }
    }
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text("Farklı yerlerde kalmışsın") },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                PosCard("Bu cihaz", local, false, Modifier.fillMaxWidth())
                PosCard(remote.device ?: "Diğer cihaz", remote, true, Modifier.fillMaxWidth())
            }
        },
        confirmButton = {
            Column(horizontalAlignment = Alignment.End) {
                Button(onClick = { onChoice(ConflictChoice.jump) }) { Text("Oraya geç") }
                TextButton(onClick = { onChoice(ConflictChoice.jumpAndBookmark) }) { Text("Oraya geç, buraya yer imi bırak") }
                TextButton(onClick = { onChoice(ConflictChoice.stay) }) { Text("Burada kal") }
            }
        }
    )
}

// ---------------------------------------------------------------------------------------------
// Hız okuma (RSVP)
// ---------------------------------------------------------------------------------------------

private fun orp(w: String): Int {
    val n = w.codePointCount(0, w.length)
    return when {
        n <= 1 -> 0
        n <= 5 -> 1
        n <= 9 -> 2
        n <= 13 -> 3
        else -> 4
    }
}

private val sentenceEnd = Regex("[.!?…][\"”’)]?$")
private val clauseEnd = Regex("[,;:—–][\"”’)]?$")

/** Bir kelimenin ekranda kalma süresi (ms): uzun kelime ve noktalamada bekler. */
fun rsvpDelayMs(word: String, wpm: Int): Long {
    var f = 1.0
    val len = word.codePointCount(0, word.length)
    if (len > 8) f += 0.25
    if (len > 12) f += 0.25
    if (sentenceEnd.containsMatchIn(word)) f += 1.2 else if (clauseEnd.containsMatchIn(word)) f += 0.5
    return (60_000.0 / wpm * f).toLong()
}

/** Hız okuma (RSVP): kelimeler tek tek, sabit bir "odak harfi" (ORP) etrafında gösterilir. */
@Composable
fun RsvpOverlay(
    settings: ReaderSettings,
    loadWords: suspend () -> Pair<List<String>, Int>,
    nextChapter: suspend () -> List<String>?,
    onProgress: (Double) -> Unit,
    onClose: (Double) -> Unit
) {
    val state by settings.state.collectAsState()
    val theme = state.theme
    val wpm = state.rsvpWpm
    var words by remember { mutableStateOf<List<String>>(emptyList()) }
    var i by remember { mutableIntStateOf(0) }
    var playing by remember { mutableStateOf(false) }
    var loading by remember { mutableStateOf(true) }
    var finished by remember { mutableStateOf(false) }
    val scope = rememberCoroutineScope()

    LaunchedEffect(Unit) {
        val (w, start) = loadWords()
        words = w
        i = start
        loading = false
    }

    fun persist() { if (words.isNotEmpty()) onProgress(i.toDouble() / words.size) }

    LaunchedEffect(playing, words) {
        var sinceSave = 0
        while (playing && isActive) {
            if (words.isEmpty()) break
            delay(rsvpDelayMs(words[i.coerceIn(0, words.lastIndex)], settings.current.rsvpWpm))
            if (!playing) break
            if (i + 1 >= words.size) {
                val next = nextChapter()
                if (next.isNullOrEmpty()) {
                    playing = false
                    finished = true
                    persist()
                    break
                }
                words = next
                i = 0
                continue
            }
            i += 1
            if (++sinceSave >= 25) { sinceSave = 0; persist() }
        }
    }

    val fg = theme.textColor
    val word = words.getOrNull(i).orEmpty()
    val cps = word.codePoints().toArray()
    val o = if (cps.isEmpty()) 0 else orp(word).coerceIn(0, cps.size - 1)
    val left = String(cps, 0, o)
    val pivot = if (cps.isEmpty()) "" else String(cps, o, 1)
    val right = if (cps.isEmpty()) "" else String(cps, o + 1, cps.size - o - 1)
    val remainingMin = if (words.isEmpty()) 0.0 else (words.size - i).toDouble() / wpm

    Box(modifier = Modifier.fillMaxSize().background(theme.color).clickable(enabled = false) {}) {
        if (loading) {
            CircularProgressIndicator(modifier = Modifier.align(Alignment.Center))
        } else {
            Column(modifier = Modifier.fillMaxSize().padding(16.dp), horizontalAlignment = Alignment.CenterHorizontally) {
                Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.End) {
                    IconButton(onClick = { playing = false; onClose(if (words.isEmpty()) 0.0 else i.toDouble() / words.size) }) {
                        Icon(Icons.Default.Close, contentDescription = "Hız okumadan çık", tint = fg)
                    }
                }
                Spacer(Modifier.weight(1f))
                Row(modifier = Modifier.fillMaxWidth().height(90.dp), verticalAlignment = Alignment.CenterVertically) {
                    Text(left, color = fg, fontSize = 46.sp, fontFamily = FontFamily.Serif, maxLines = 1, textAlign = TextAlign.End, modifier = Modifier.weight(1f))
                    Text(pivot, color = Color(0xFFFF5252), fontSize = 46.sp, fontFamily = FontFamily.Serif, fontWeight = FontWeight.Bold, maxLines = 1)
                    Text(right, color = fg, fontSize = 46.sp, fontFamily = FontFamily.Serif, maxLines = 1, textAlign = TextAlign.Start, modifier = Modifier.weight(1f))
                }
                Spacer(Modifier.height(20.dp))
                val ctxStart = (i - 12).coerceAtLeast(0)
                val ctxEnd = (i + 14).coerceAtMost(words.size)
                Text(
                    text = words.subList(ctxStart, i.coerceAtMost(words.size)).joinToString(" ") + "  " + word + "  " +
                        words.subList((i + 1).coerceAtMost(words.size), ctxEnd).joinToString(" "),
                    color = fg.copy(alpha = 0.45f),
                    fontSize = 14.sp,
                    textAlign = TextAlign.Center
                )
                if (finished) Text("Kitabın sonu 🎉", color = fg, fontSize = 18.sp, modifier = Modifier.padding(top = 16.dp))
                Spacer(Modifier.weight(1f))
                Slider(
                    value = i.toFloat(),
                    onValueChange = { i = it.toInt() },
                    onValueChangeFinished = { persist() },
                    valueRange = 0f..(words.size - 1).coerceAtLeast(1).toFloat()
                )
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                    IconButton(onClick = {
                        var j = (i - 2).coerceAtLeast(0)
                        while (j > 0 && !sentenceEnd.containsMatchIn(words[j - 1])) j--
                        i = j
                    }) { Icon(Icons.Default.SkipPrevious, contentDescription = "Önceki cümle", tint = fg) }
                    IconButton(onClick = { i = (i - 10).coerceAtLeast(0) }) { Icon(Icons.Default.Replay, contentDescription = "10 kelime geri", tint = fg) }
                    Button(onClick = {
                        if (playing) { playing = false; persist() } else {
                            if (finished) { finished = false; i = 0 }
                            playing = true
                        }
                    }) { Icon(if (playing) Icons.Default.Pause else Icons.Default.PlayArrow, contentDescription = null) }
                    Spacer(Modifier.width(12.dp))
                    IconButton(onClick = { settings.update { it.copy(rsvpWpm = (it.rsvpWpm - 25).coerceAtLeast(100)) } }) {
                        Icon(Icons.Default.Remove, contentDescription = "Yavaşlat", tint = fg)
                    }
                    Text("$wpm klm/dk", color = fg, fontWeight = FontWeight.SemiBold)
                    IconButton(onClick = { settings.update { it.copy(rsvpWpm = (it.rsvpWpm + 25).coerceAtMost(1000)) } }) {
                        Icon(Icons.Default.Add, contentDescription = "Hızlandır", tint = fg)
                    }
                }
                Text(
                    "Bölümde ~${if (remainingMin < 1) "<1" else remainingMin.toInt().toString()} dk kaldı",
                    color = fg.copy(alpha = 0.6f), fontSize = 12.sp
                )
            }
        }
    }
}

// ---------------------------------------------------------------------------------------------
// Dil öğrenme: ipucuna dokununca
// ---------------------------------------------------------------------------------------------

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun GlossTapSheet(tap: GlossTap, onKnow: () -> Unit, onVocab: () -> Unit, onDismiss: () -> Unit) {
    ModalBottomSheet(onDismissRequest = onDismiss) {
        Column(modifier = Modifier.fillMaxWidth().padding(20.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
            Text(tap.word, style = MaterialTheme.typography.headlineSmall, fontWeight = FontWeight.Bold)
            Text(tap.gloss, style = MaterialTheme.typography.titleMedium)
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp), modifier = Modifier.fillMaxWidth()) {
                Button(onClick = onKnow, modifier = Modifier.weight(1f)) { Text("Biliyorum") }
                androidx.compose.material3.OutlinedButton(onClick = onVocab, modifier = Modifier.weight(1f)) { Text("Deftere ekle") }
            }
            Spacer(Modifier.height(16.dp))
        }
    }
}

/** Defterdeki kelimeye okurken rastlanınca: önce hatırlatmayı dener (ilk görülen cümle), sonra anlamı açar. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun VocabRecallSheet(
    entry: com.kursat.reader.model.VocabEntry,
    seen: String?,
    interval: (com.kursat.reader.model.ReviewGrade) -> String,
    onGrade: (Boolean) -> Unit,
    onDismiss: () -> Unit
) {
    var revealed by remember(entry.id) { mutableStateOf(false) }
    ModalBottomSheet(onDismissRequest = onDismiss) {
        Column(modifier = Modifier.fillMaxWidth().padding(20.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(entry.word, style = MaterialTheme.typography.headlineSmall, fontWeight = FontWeight.Bold)
                com.kursat.reader.ui.shared.PronounceButton(entry.word, entry.paragraph)
            }
            if (!revealed) Text("Bu kelime defterinde. Hatırlıyor musun?", style = MaterialTheme.typography.bodyMedium)
            if (entry.snippet.isNotEmpty()) {
                Text(
                    com.kursat.reader.ui.shared.highlightWordInContext(entry.snippet, entry.word),
                    fontFamily = androidx.compose.ui.text.font.FontFamily.Serif
                )
                Text(entry.bookTitle, style = MaterialTheme.typography.labelSmall, maxLines = 1)
            }
            if (!revealed) {
                Button(onClick = { revealed = true }, modifier = Modifier.fillMaxWidth()) { Text("Anlamı göster") }
            } else {
                Column(
                    modifier = Modifier.weight(1f, fill = false)
                        .verticalScroll(androidx.compose.foundation.rememberScrollState())
                ) { Text(com.kursat.reader.ui.shared.parseInlineMarkdown(entry.explanation)) }
                seen?.let { Text(it, style = MaterialTheme.typography.labelSmall) }
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp), modifier = Modifier.fillMaxWidth()) {
                    androidx.compose.material3.OutlinedButton(onClick = { onGrade(false) }, modifier = Modifier.weight(1f)) {
                        Text("Unuttum · ${interval(com.kursat.reader.model.ReviewGrade.again)}")
                    }
                    Button(onClick = { onGrade(true) }, modifier = Modifier.weight(1f)) {
                        Text("Hatırladım · ${interval(com.kursat.reader.model.ReviewGrade.good)}")
                    }
                }
            }
            Spacer(Modifier.height(16.dp))
        }
    }
}

// ---------------------------------------------------------------------------------------------
// Kitap kartları
// ---------------------------------------------------------------------------------------------

/** Kitap kartları listesi: arama, tür süzgeci, spoiler korumalı görünüm, düzenleme/silme. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun BookCardsSheet(
    bookID: String,
    store: BookCardStore,
    chapter: Int? = null,
    page: Int? = null,
    onUpdate: (suspend () -> String)? = null,
    focusId: String? = null,
    onJump: ((Int?, Int?) -> Unit)? = null,
    onDismiss: () -> Unit
) {
    val all by store.items.collectAsState()
    val app = androidx.compose.ui.platform.LocalContext.current.applicationContext as com.kursat.reader.ReaderApplication
    val allBooks by app.library.books.collectAsState()
    val allHighlights by app.highlights.items.collectAsState()
    val allJournal by app.journal.items.collectAsState()
    var q by remember { mutableStateOf("") }
    var kind by remember { mutableStateOf<String?>(null) }
    var showAll by remember { mutableStateOf(false) }
    var showNetwork by remember { mutableStateOf(false) }
    var busy by remember { mutableStateOf(false) }
    var msg by remember { mutableStateOf<String?>(null) }
    var editing by remember { mutableStateOf<BookCard?>(null) }
    var expanded by remember { mutableStateOf(focusId) }
    val scope = rememberCoroutineScope()

    val mine = all.filter { it.bookID.equals(bookID, ignoreCase = true) }.sortedBy { it.name.lowercase() }
    val guard = chapter != null || page != null
    val visible = if (guard && !showAll) mine.filter { it.visibleAt(chapter, page) } else mine
    val hidden = mine.size - visible.size
    val list = visible.filter { c ->
        (kind == null || c.kind == kind) && (q.isBlank() || c.name.contains(q, true) || c.summary.contains(q, true) || c.aliases.orEmpty().any { it.contains(q, true) })
    }

    ModalBottomSheet(onDismissRequest = onDismiss) {
        Column(modifier = Modifier.fillMaxWidth().height(600.dp).padding(horizontal = 16.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text("Kitap kartları (${visible.size})", style = MaterialTheme.typography.titleLarge, fontWeight = FontWeight.Bold, modifier = Modifier.weight(1f))
                TextButton(onClick = { showNetwork = true }) { Text("Ağ") }
                if (onUpdate != null) {
                    TextButton(
                        enabled = !busy,
                        onClick = { scope.launch { busy = true; msg = null; msg = onUpdate(); busy = false } }
                    ) {
                        if (busy) CircularProgressIndicator(modifier = Modifier.size(16.dp), strokeWidth = 2.dp) else Icon(Icons.Default.AutoAwesome, contentDescription = null, modifier = Modifier.size(18.dp))
                        Spacer(Modifier.width(6.dp))
                        Text("Güncelle")
                    }
                }
            }
            OutlinedTextField(value = q, onValueChange = { q = it }, placeholder = { Text("Kart ara") }, singleLine = true, modifier = Modifier.fillMaxWidth())
            androidx.compose.foundation.lazy.LazyRow(horizontalArrangement = Arrangement.spacedBy(6.dp), modifier = Modifier.padding(vertical = 6.dp)) {
                items(BookCard.kinds) { (k, t) ->
                    FilterChip(selected = kind == k, onClick = { kind = if (kind == k) null else k }, label = { Text(t) })
                }
            }
            msg?.let { Text(it, style = MaterialTheme.typography.bodySmall, modifier = Modifier.padding(bottom = 4.dp)) }
            if (guard && hidden > 0) {
                Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.fillMaxWidth()) {
                    Column(modifier = Modifier.weight(1f)) {
                        Text("Henüz okumadığın $hidden kartı göster", style = MaterialTheme.typography.bodyMedium)
                        Text("Spoiler içerebilir", style = MaterialTheme.typography.bodySmall)
                    }
                    Switch(checked = showAll, onCheckedChange = { showAll = it })
                }
            }
            HorizontalDivider()
            if (list.isEmpty()) {
                Box(modifier = Modifier.fillMaxSize().padding(24.dp), contentAlignment = Alignment.Center) {
                    Text(
                        if (mine.isEmpty()) "Henüz kart yok. “Güncelle” ile okuduğun kısımdan kişi, yer ve kavram kartları çıkar; ya da bir kelimeyi seçip “Kart” de." else "Eşleşen kart yok.",
                        textAlign = TextAlign.Center
                    )
                }
            } else {
                LazyColumn(modifier = Modifier.fillMaxSize()) {
                    items(list, key = { it.id }) { c ->
                        val open = expanded == c.id
                        Column(modifier = Modifier.fillMaxWidth().clickable { expanded = if (open) null else c.id }.padding(vertical = 10.dp)) {
                            Row(verticalAlignment = Alignment.CenterVertically) {
                                Text(c.name, fontWeight = FontWeight.SemiBold, modifier = Modifier.weight(1f))
                                Text(BookCard.kindTitle(c.kind), style = MaterialTheme.typography.labelSmall)
                            }
                            Text(c.summary, maxLines = if (open) 20 else 2, overflow = TextOverflow.Ellipsis, style = MaterialTheme.typography.bodyMedium)
                            if (open) {
                                if (!c.aliases.isNullOrEmpty()) Text("Diğer adlar: ${c.aliases.joinToString(", ")}", style = MaterialTheme.typography.bodySmall)
                                val cross = remember(c.id, all, allBooks, allHighlights, allJournal) {
                                    store.crossBookMatches(c, allBooks, allHighlights, allJournal)
                                }
                                if (cross.isNotEmpty()) {
                                    Surface(
                                        shape = RoundedCornerShape(10.dp),
                                        color = MaterialTheme.colorScheme.primaryContainer.copy(alpha = 0.35f),
                                        modifier = Modifier.fillMaxWidth().padding(top = 6.dp)
                                    ) {
                                        Column(modifier = Modifier.padding(10.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                                            Text("Diğer kitaplarından bağlantılar (${cross.size})", style = MaterialTheme.typography.labelMedium, fontWeight = FontWeight.Bold)
                                            cross.forEach { m ->
                                                Text(
                                                    "• ${m.bookTitle} (${m.sourceKind}): ${m.snippet}",
                                                    style = MaterialTheme.typography.bodySmall,
                                                    maxLines = 3,
                                                    overflow = TextOverflow.Ellipsis
                                                )
                                            }
                                        }
                                    }
                                }
                                Row {
                                    if (onJump != null && (c.firstChapter != null || c.firstPage != null)) {
                                        TextButton(onClick = { onJump(c.firstChapter, c.firstPage); onDismiss() }) {
                                            Text(if (c.firstChapter != null) "İlk tanım (Böl. ${c.firstChapter + 1})" else "İlk tanım (S. ${(c.firstPage ?: 0) + 1})")
                                        }
                                    }
                                    TextButton(onClick = { editing = c }) { Icon(Icons.Default.Edit, contentDescription = null, modifier = Modifier.size(16.dp)); Spacer(Modifier.width(4.dp)); Text("Düzenle") }
                                    TextButton(onClick = { store.delete(listOf(c.id)) }) { Icon(Icons.Default.Delete, contentDescription = null, modifier = Modifier.size(16.dp)); Spacer(Modifier.width(4.dp)); Text("Sil") }
                                }
                            }
                        }
                        HorizontalDivider()
                    }
                }
            }
        }
    }

    editing?.let { c ->
        var name by remember(c.id) { mutableStateOf(c.name) }
        var aliases by remember(c.id) { mutableStateOf(c.aliases.orEmpty().joinToString(", ")) }
        var summary by remember(c.id) { mutableStateOf(c.summary) }
        var k by remember(c.id) { mutableStateOf(c.kind) }
        AlertDialog(
            onDismissRequest = { editing = null },
            title = { Text("Kartı düzenle") },
            text = {
                Column(verticalArrangement = Arrangement.spacedBy(8.dp), modifier = Modifier.verticalScroll(rememberScrollState())) {
                    OutlinedTextField(value = name, onValueChange = { name = it }, label = { Text("Ad") }, singleLine = true)
                    OutlinedTextField(value = aliases, onValueChange = { aliases = it }, label = { Text("Diğer adlar (virgülle)") }, singleLine = true)
                    androidx.compose.foundation.lazy.LazyRow(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                        items(BookCard.kinds) { (kk, t) -> FilterChip(selected = k == kk, onClick = { k = kk }, label = { Text(t) }) }
                    }
                    OutlinedTextField(value = summary, onValueChange = { summary = it }, label = { Text("Özet") }, minLines = 3)
                }
            },
            confirmButton = {
                TextButton(onClick = {
                    if (name.isNotBlank()) store.update(c.copy(name = name.trim(), kind = k, summary = summary.trim(), aliases = aliases.split(",").map { it.trim() }.filter { it.isNotEmpty() }.ifEmpty { null }))
                    editing = null
                }) { Text("Kaydet") }
            },
            dismissButton = { TextButton(onClick = { editing = null }) { Text("Vazgeç") } }
        )
    }

    if (showNetwork) {
        val shared = remember(all, allBooks) { store.sharedConcepts(allBooks) }
        AlertDialog(
            onDismissRequest = { showNetwork = false },
            title = { Text("Kitaplar arası bilgi ağı (${shared.size})") },
            text = {
                if (shared.isEmpty()) {
                    Text("Henüz birden fazla kitapta ortak geçen kavram kartı yok. Farklı kitaplarda “Kitap kartları → Güncelle” kullandıkça ortak kavramlar burada otomatik bağlanır.")
                } else {
                    Column(
                        modifier = Modifier.height(380.dp).verticalScroll(rememberScrollState()),
                        verticalArrangement = Arrangement.spacedBy(10.dp)
                    ) {
                        shared.forEach { sc ->
                            Surface(shape = RoundedCornerShape(10.dp), tonalElevation = 2.dp, modifier = Modifier.fillMaxWidth()) {
                                Column(modifier = Modifier.padding(10.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                                    Text("${sc.name} (${sc.mentions.size} kitap)", fontWeight = FontWeight.Bold)
                                    sc.mentions.forEach { (bt, sum) ->
                                        Text("• $bt", style = MaterialTheme.typography.labelMedium, fontWeight = FontWeight.SemiBold)
                                        if (sum.isNotEmpty()) Text(sum, style = MaterialTheme.typography.bodySmall)
                                    }
                                }
                            }
                        }
                    }
                }
            },
            confirmButton = { TextButton(onClick = { showNetwork = false }) { Text("Kapat") } }
        )
    }
}
