package com.kursat.reader.ui.reader

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.FilledTonalButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.kursat.reader.model.StopAdvice
import com.kursat.reader.model.StruggleKind

/** Sıkılmadan okuma bantları (üstte) ve ara soru kartı (altta). Okuyucunun Box'ı içinde çağrılır. */
@Composable
fun BoxScope.EngagementOverlays(model: EPUBReaderModel, topPadding: Dp, bottomPadding: Dp, hidden: Boolean) {
    val e = model.engagement
    val struggle by e.struggle.collectAsState()
    val pre by e.preChapterOffer.collectAsState()
    val stop by e.stopHint.collectAsState()
    val quiz by e.checkpoint.collectAsState()
    if (hidden) return

    if (struggle != null || pre != null || stop != null) {
        Column(
            modifier = Modifier.align(Alignment.TopCenter).padding(horizontal = 12.dp).padding(top = topPadding),
            verticalArrangement = Arrangement.spacedBy(8.dp),
            horizontalAlignment = Alignment.CenterHorizontally
        ) {
            stop?.let { h ->
                EngagementBar(e.stopHintText(h), onDismiss = { e.dismissStopHint() }) {
                    if (h.advice == StopAdvice.extend) FilledTonalButton(onClick = { e.extendFocusToBreak() }) { Text("${h.extendMinutes} dk uzat") }
                    if (h.advice == StopAdvice.far) FilledTonalButton(onClick = { e.stopHintBookmark() }) { Text("Yer imi bırak") }
                }
            }
            struggle?.let { k ->
                EngagementBar(e.struggleText(k), onDismiss = { e.dismissStruggle() }) {
                    if (k != StruggleKind.skimming) FilledTonalButton(onClick = { e.simplifyVisible() }) { Text("Sadeleştir") }
                    FilledTonalButton(onClick = { e.struggleSummarize() }) { Text("Özetle") }
                    FilledTonalButton(onClick = { e.struggleListen() }) { Text("Dinle") }
                }
            }
            if (pre != null) {
                EngagementBar("Bu bölüme başlarken: aklında tutman için 3 soru", onDismiss = { e.dismissPreChapter() }) {
                    FilledTonalButton(onClick = { e.showPreChapter() }) { Text("Soruları göster") }
                }
            }
        }
    }

    quiz?.let { q ->
        Surface(
            shape = RoundedCornerShape(16.dp),
            tonalElevation = 6.dp,
            shadowElevation = 8.dp,
            modifier = Modifier.align(Alignment.BottomEnd).padding(end = 12.dp, start = 12.dp, bottom = bottomPadding).widthIn(max = 380.dp)
        ) {
            Column(modifier = Modifier.padding(start = 14.dp, end = 6.dp, top = 10.dp, bottom = 6.dp)) {
                if (q.loading) {
                    Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.padding(bottom = 6.dp, end = 8.dp)) {
                        CircularProgressIndicator(modifier = Modifier.size(14.dp), strokeWidth = 2.dp)
                        Spacer(Modifier.width(10.dp))
                        Text("Az önce okuduğun için kısa bir soru…", style = MaterialTheme.typography.bodyMedium)
                    }
                } else {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Text("Hatırlıyor musun?", style = MaterialTheme.typography.labelLarge, modifier = Modifier.weight(1f))
                        TextButton(onClick = { e.dismissCheckpoint() }) { Text("✕", fontSize = 16.sp) }
                    }
                    Text(q.question.orEmpty(), style = MaterialTheme.typography.bodyLarge, modifier = Modifier.padding(end = 8.dp))
                    if (q.revealed) {
                        Text(
                            q.answer.orEmpty(),
                            style = MaterialTheme.typography.bodyMedium,
                            fontStyle = FontStyle.Italic,
                            modifier = Modifier.padding(top = 8.dp, end = 8.dp)
                        )
                    }
                    Row(modifier = Modifier.align(Alignment.End)) {
                        if (!q.revealed) {
                            TextButton(onClick = { e.revealCheckpoint() }) { Text("Cevabı göster") }
                        } else {
                            TextButton(onClick = { e.addCheckpointCard() }) { Text("Tekrar kartı yap") }
                            TextButton(onClick = { e.dismissCheckpoint() }) { Text("Devam", fontWeight = FontWeight.SemiBold) }
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun EngagementBar(text: String, onDismiss: () -> Unit, actions: @Composable () -> Unit) {
    Surface(shape = RoundedCornerShape(16.dp), tonalElevation = 6.dp, shadowElevation = 6.dp, modifier = Modifier.widthIn(max = 560.dp)) {
        Column(modifier = Modifier.padding(start = 16.dp, end = 4.dp, top = 8.dp, bottom = 8.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(text, style = MaterialTheme.typography.bodyMedium, modifier = Modifier.weight(1f))
                TextButton(onClick = onDismiss) { Text("✕", fontSize = 16.sp) }
            }
            // Eylemler solda ve dolgulu: sağ üstteki çarpıyla karışmasın.
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) { actions() }
        }
    }
}
