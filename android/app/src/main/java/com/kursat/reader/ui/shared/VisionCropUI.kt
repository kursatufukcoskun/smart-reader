package com.kursat.reader.ui.shared

import android.graphics.Bitmap
import android.graphics.Canvas
import android.util.Base64
import android.view.View
import androidx.compose.foundation.Canvas as ComposeCanvas
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectDragGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.dp
import java.io.ByteArrayOutputStream
import kotlin.math.abs
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt

/** PDF üzerinde parmakla dikdörtgen seçerek şekil/formül yakalar. */
@Composable
fun VisionCropOverlay(
    rootView: View,
    rootOffset: Offset,
    onCancel: () -> Unit,
    onCaptured: (Bitmap, String) -> Unit
) {
    var start by remember { mutableStateOf<Offset?>(null) }
    var current by remember { mutableStateOf<Offset?>(null) }

    Box(
        modifier = Modifier
            .fillMaxSize()
            .background(Color.Black.copy(alpha = 0.22f))
            .pointerInput(rootView, rootOffset) {
                detectDragGestures(
                    onDragStart = { pos ->
                        start = pos
                        current = pos
                    },
                    onDrag = { change, _ ->
                        change.consume()
                        current = change.position
                    },
                    onDragCancel = {
                        start = null
                        current = null
                    },
                    onDragEnd = {
                        val s = start
                        val e = current
                        start = null
                        current = null
                        if (s == null || e == null) {
                            onCancel()
                            return@detectDragGestures
                        }
                        val left = min(s.x, e.x)
                        val top = min(s.y, e.y)
                        val w = abs(e.x - s.x).roundToInt()
                        val h = abs(e.y - s.y).roundToInt()
                        if (w < 32 || h < 32) {
                            onCancel()
                            return@detectDragGestures
                        }
                        runCatching {
                            val bmp = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
                            val c = Canvas(bmp)
                            c.translate(-(rootOffset.x + left), -(rootOffset.y + top))
                            rootView.draw(c)
                            val out = ByteArrayOutputStream()
                            bmp.compress(Bitmap.CompressFormat.PNG, 95, out)
                            val b64 = Base64.encodeToString(out.toByteArray(), Base64.NO_WRAP)
                            onCaptured(bmp, b64)
                        }.onFailure { onCancel() }
                    }
                )
            }
    ) {
        val s = start
        val e = current
        if (s != null && e != null) {
            ComposeCanvas(modifier = Modifier.fillMaxSize()) {
                val left = min(s.x, e.x)
                val top = min(s.y, e.y)
                val sz = Size(abs(e.x - s.x), abs(e.y - s.y))
                drawRect(color = Color(0x28FF6D00), topLeft = Offset(left, top), size = sz)
                drawRect(color = Color(0xFFFF6D00), topLeft = Offset(left, top), size = sz, style = Stroke(width = 5f))
            }
        }
        Surface(
            shape = RoundedCornerShape(50),
            color = Color.Black.copy(alpha = 0.82f),
            modifier = Modifier
                .align(Alignment.TopCenter)
                .padding(top = 18.dp)
        ) {
            Row(
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(10.dp),
                modifier = Modifier.padding(horizontal = 14.dp, vertical = 8.dp)
            ) {
                Text("Diyagram veya formülün etrafını sürükle", color = Color.White, style = MaterialTheme.typography.labelMedium)
                Text(
                    "Vazgeç",
                    color = Color(0xFFFFAB40),
                    style = MaterialTheme.typography.labelMedium,
                    fontWeight = FontWeight.SemiBold,
                    modifier = Modifier.clickable { onCancel() }
                )
            }
        }
    }
}

@Composable
fun VisionActionDialog(
    bitmap: Bitmap,
    onPin: () -> Unit,
    onAnalyze: (mode: String, custom: String) -> Unit,
    onDismiss: () -> Unit
) {
    var custom by remember { mutableStateOf("") }
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text("Seçili şekil / formül") },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                Image(
                    bitmap = bitmap.asImageBitmap(),
                    contentDescription = null,
                    contentScale = ContentScale.Fit,
                    modifier = Modifier
                        .fillMaxWidth()
                        .heightIn(max = 220.dp)
                        .clip(RoundedCornerShape(8.dp))
                )
                OutlinedTextField(
                    value = custom,
                    onValueChange = { custom = it },
                    placeholder = { Text("İsteğe bağlı özel soru…") },
                    singleLine = true,
                    modifier = Modifier.fillMaxWidth()
                )
                Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
                    TextButton(onClick = onPin) { Text("📌 Sabitle") }
                    TextButton(onClick = { onAnalyze("formula", "") }) { Text("Formülü çöz") }
                }
            }
        },
        confirmButton = {
            TextButton(onClick = {
                val q = custom.trim()
                onAnalyze(if (q.isNotEmpty()) "custom" else "diagram", q)
            }) {
                Text(if (custom.isNotBlank()) "Soruyu sor" else "Diyagramı anlat")
            }
        },
        dismissButton = {
            TextButton(onClick = onDismiss) { Text("Kapat") }
        }
    )
}

/** PDF üzerinde sürüklenebilir, katlanabilir sabit referans kartı. */
@Composable
fun PinnedBitmapCard(
    bitmap: Bitmap,
    onDismiss: () -> Unit,
    modifier: Modifier = Modifier
) {
    var collapsed by remember { mutableStateOf(false) }
    var offX by remember { mutableFloatStateOf(24f) }
    var offY by remember { mutableFloatStateOf(80f) }

    Surface(
        shape = RoundedCornerShape(12.dp),
        color = Color(0xF018181C),
        shadowElevation = 10.dp,
        modifier = modifier
            .offset { IntOffset(offX.roundToInt(), offY.roundToInt()) }
            .width(if (collapsed) 160.dp else 280.dp)
            .pointerInput(Unit) {
                detectDragGestures { change, dragAmount ->
                    change.consume()
                    offX = max(8f, offX + dragAmount.x)
                    offY = max(8f, offY + dragAmount.y)
                }
            }
    ) {
        Column {
            Row(
                verticalAlignment = Alignment.CenterVertically,
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 10.dp, vertical = 6.dp)
            ) {
                Text("📌 Sabit şekil", color = Color.White, style = MaterialTheme.typography.labelMedium, fontWeight = FontWeight.SemiBold, modifier = Modifier.weight(1f))
                Text(
                    if (collapsed) "+" else "−",
                    color = Color.White,
                    modifier = Modifier
                        .clickable { collapsed = !collapsed }
                        .padding(horizontal = 8.dp, vertical = 2.dp)
                )
                Text(
                    "✕",
                    color = Color.White,
                    modifier = Modifier
                        .clickable { onDismiss() }
                        .padding(horizontal = 6.dp, vertical = 2.dp)
                )
            }
            if (!collapsed) {
                Image(
                    bitmap = bitmap.asImageBitmap(),
                    contentDescription = null,
                    contentScale = ContentScale.Fit,
                    modifier = Modifier
                        .fillMaxWidth()
                        .heightIn(max = 220.dp)
                        .padding(start = 8.dp, end = 8.dp, bottom = 8.dp)
                        .clip(RoundedCornerShape(8.dp))
                )
            }
        }
    }
}
