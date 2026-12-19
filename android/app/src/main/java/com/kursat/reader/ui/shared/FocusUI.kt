package com.kursat.reader.ui.shared

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Coffee
import androidx.compose.material.icons.filled.Pause
import androidx.compose.material.icons.filled.Timer
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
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
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.kursat.reader.model.DurationText
import com.kursat.reader.model.FocusController
import com.kursat.reader.model.FocusPhase
import kotlin.math.roundToInt

@Composable
fun FocusMenuButton(
    focus: FocusController,
    tint: Color,
    bookID: String? = null,
    chapterIndex: Int? = null,
    chapterEstimate: String? = null
) {
    val state by focus.state.collectAsState()
    var expanded by remember { mutableStateOf(false) }
    var showCustom by remember { mutableStateOf(false) }
    var customText by remember { mutableStateOf("25") }

    if (showCustom) {
        AlertDialog(
            onDismissRequest = { showCustom = false },
            title = { Text("Odak süresi (dakika)") },
            text = {
                OutlinedTextField(
                    value = customText,
                    onValueChange = { customText = it.filter { c -> c.isDigit() } },
                    singleLine = true,
                    modifier = Modifier.fillMaxWidth()
                )
            },
            confirmButton = {
                TextButton(onClick = {
                    val m = customText.toIntOrNull()
                    if (m != null && m >= 1) focus.startTimed(m, bookID = bookID)
                    showCustom = false
                }) { Text("Başlat") }
            },
            dismissButton = {
                TextButton(onClick = { showCustom = false }) { Text("Vazgeç") }
            }
        )
    }

    Box {
        if (state.isRunning) {
            Surface(
                onClick = { expanded = true },
                shape = RoundedCornerShape(50),
                color = tint.copy(alpha = 0.14f)
            ) {
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    modifier = Modifier.padding(horizontal = 10.dp, vertical = 6.dp)
                ) {
                    Icon(
                        imageVector = when {
                            state.phase == FocusPhase.onBreak -> Icons.Default.Coffee
                            state.paused -> Icons.Default.Pause
                            else -> Icons.Default.Timer
                        },
                        contentDescription = null,
                        tint = tint,
                        modifier = Modifier.size(16.dp)
                    )
                    Spacer(Modifier.width(6.dp))
                    Text(
                        text = state.clock,
                        style = MaterialTheme.typography.labelMedium,
                        fontFamily = FontFamily.Monospace,
                        color = tint
                    )
                }
            }
        } else {
            IconButton(onClick = { expanded = true }) {
                Icon(Icons.Default.Timer, contentDescription = "Odak oturumu", tint = tint)
            }
        }

        DropdownMenu(expanded = expanded, onDismissRequest = { expanded = false }) {
            if (state.isRunning) {
                if (state.phase == FocusPhase.focus) {
                    DropdownMenuItem(
                        text = { Text(if (state.paused) "Devam et" else "Duraklat") },
                        onClick = { expanded = false; focus.pauseResume() }
                    )
                    DropdownMenuItem(
                        text = { Text("Oturumu bitir") },
                        onClick = { expanded = false; focus.stop() }
                    )
                } else {
                    DropdownMenuItem(
                        text = { Text("Molayı atla") },
                        onClick = { expanded = false; focus.skipBreak() }
                    )
                }
            } else {
                if (chapterIndex != null) {
                    DropdownMenuItem(
                        text = { Text(if (chapterEstimate != null) "Bu bölümü bitir (~$chapterEstimate)" else "Bu bölümü bitir") },
                        onClick = { expanded = false; focus.startChapterGoal(1, chapterIndex, bookID = bookID) }
                    )
                    DropdownMenuItem(
                        text = { Text("2 bölüm oku") },
                        onClick = { expanded = false; focus.startChapterGoal(2, chapterIndex, bookID = bookID) }
                    )
                }
                DropdownMenuItem(
                    text = { Text("10 sayfa oku") },
                    onClick = { expanded = false; focus.startPageGoal(10, bookID = bookID) }
                )
                DropdownMenuItem(
                    text = { Text("20 sayfa oku") },
                    onClick = { expanded = false; focus.startPageGoal(20, bookID = bookID) }
                )
                HorizontalDivider()
                listOf(15, 25, 45, 60).forEach { m ->
                    DropdownMenuItem(
                        text = { Text("$m dk odak + 5 dk mola") },
                        onClick = { expanded = false; focus.startTimed(m, bookID = bookID) }
                    )
                }
                DropdownMenuItem(
                    text = { Text("Özel süre…") },
                    onClick = { expanded = false; showCustom = true }
                )
            }
        }
    }
}

@Composable
fun FocusDialogsHost(focus: FocusController) {
    val state by focus.state.collectAsState()
    val finished = state.finished
    if (finished != null) {
        AlertDialog(
            onDismissRequest = { focus.ackFinished() },
            title = { Text("Odak oturumu tamamlandı 🎉") },
            text = {
                Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    if (finished.goalLabel.isNotEmpty()) {
                        Text("Hedef: ${finished.goalLabel}", style = MaterialTheme.typography.labelLarge, color = MaterialTheme.colorScheme.primary)
                    }
                    Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
                        Text("Odak süresi")
                        Text("${finished.minutes} dk", fontWeight = FontWeight.SemiBold)
                    }
                    Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
                        Text("Aktif okuma")
                        Text(DurationText.text(finished.readSeconds), fontWeight = FontWeight.SemiBold)
                    }
                    Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
                        Text("Okunan sayfa")
                        Text("~${finished.pages.roundToInt()}", fontWeight = FontWeight.SemiBold)
                    }
                    Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
                        Text("Vurgu")
                        Text("${finished.highlights}", fontWeight = FontWeight.SemiBold)
                    }
                    if (state.phase == FocusPhase.onBreak) {
                        Text("Mola başladı: ${state.breakMinutes} dk", style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                    }
                }
            },
            confirmButton = {
                TextButton(onClick = { focus.ackFinished() }) { Text("Tamam") }
            },
            dismissButton = if (state.phase == FocusPhase.onBreak) {
                { TextButton(onClick = { focus.skipBreak(); focus.ackFinished() }) { Text("Molayı atla") } }
            } else null
        )
    } else if (state.breakFinished) {
        AlertDialog(
            onDismissRequest = { focus.ackBreak() },
            title = { Text("Mola bitti") },
            text = { Text("Yeni bir odak oturumuna hazır mısın?") },
            confirmButton = {
                TextButton(onClick = { focus.ackBreak(); focus.startTimed(state.focusMinutes, state.breakMinutes) }) {
                    Text("${state.focusMinutes} dk başlat")
                }
            },
            dismissButton = {
                TextButton(onClick = { focus.ackBreak() }) { Text("Şimdilik değil") }
            }
        )
    }
}
