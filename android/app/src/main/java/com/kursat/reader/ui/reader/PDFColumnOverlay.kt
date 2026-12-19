package com.kursat.reader.ui.reader

import android.graphics.Bitmap
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.KeyboardArrowLeft
import androidx.compose.material.icons.automirrored.filled.KeyboardArrowRight
import androidx.compose.material.icons.filled.Close
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.ColorFilter
import androidx.compose.ui.graphics.ColorMatrix
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.kursat.reader.model.ReaderTheme
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

private val quadLabels = listOf("Sol Üst", "Sol Alt", "Sağ Üst", "Sağ Alt")

private fun pdfThemeColorFilter(theme: ReaderTheme): ColorFilter? = when {
    theme.isDark -> ColorFilter.colorMatrix(
        ColorMatrix(
            floatArrayOf(
                -1f, 0f, 0f, 0f, 255f,
                0f, -1f, 0f, 0f, 255f,
                0f, 0f, -1f, 0f, 255f,
                0f, 0f, 0f, 1f, 0f
            )
        )
    )
    theme == ReaderTheme.sepia || theme == ReaderTheme.cream -> ColorFilter.colorMatrix(
        ColorMatrix(
            floatArrayOf(
                0.96f, 0f, 0f, 0f, 0f,
                0f, 0.92f, 0f, 0f, 0f,
                0f, 0f, 0.84f, 0f, 0f,
                0f, 0f, 0f, 1f, 0f
            )
        )
    )
    else -> null
}

private fun cropQuadrant(full: Bitmap, quad: Int): Bitmap {
    val w = full.width
    val h = full.height
    val x0 = if (quad < 2) 0 else (w * 0.485f).toInt().coerceIn(0, (w - 2).coerceAtLeast(0))
    val cw = if (quad < 2) (w * 0.515f).toInt().coerceIn(1, w) else (w - x0).coerceAtLeast(1)
    val y0 = if (quad % 2 == 0) 0 else (h * 0.45f).toInt().coerceIn(0, (h - 2).coerceAtLeast(0))
    val ch = if (quad % 2 == 0) (h * 0.55f).toInt().coerceIn(1, h) else (h - y0).coerceAtLeast(1)
    return Bitmap.createBitmap(full, x0, y0, cw, ch)
}

/** arXiv / 2 sütunlu akademik makale okuma modu: Sol Üst → Sol Alt → Sağ Üst → Sağ Alt (~%10 örtüşmeli). */
@Composable
fun PDFAcademicColumnOverlay(
    model: PDFReaderModel,
    pageIndex: Int,
    theme: ReaderTheme,
    onGoPage: (Int) -> Unit,
    onClose: () -> Unit
) {
    var quad by remember { mutableIntStateOf(0) }
    var fullPage by remember { mutableStateOf<Pair<Int, Bitmap>?>(null) }
    var cropped by remember { mutableStateOf<Bitmap?>(null) }
    var loading by remember { mutableStateOf(true) }

    LaunchedEffect(pageIndex) {
        if (fullPage?.first != pageIndex) {
            loading = true
            val bmp = model.renderPage(pageIndex, targetWidthPx = 2200)
            fullPage = bmp?.let { pageIndex to it }
            loading = false
        }
    }

    LaunchedEffect(fullPage, quad) {
        val bmp = fullPage?.second
        cropped = if (bmp != null) {
            withContext(Dispatchers.Default) { runCatching { cropQuadrant(bmp, quad) }.getOrNull() }
        } else null
    }

    fun step(delta: Int) {
        val next = quad + delta
        when {
            next in 0..3 -> quad = next
            next > 3 && pageIndex < model.pageCount - 1 -> {
                quad = 0
                onGoPage(pageIndex + 1)
            }
            next < 0 && pageIndex > 0 -> {
                quad = 3
                onGoPage(pageIndex - 1)
            }
        }
    }

    Box(
        modifier = Modifier
            .fillMaxSize()
            .background(theme.color)
            .pointerInput(pageIndex, quad) {
                detectTapGestures { pos ->
                    val frac = pos.x / size.width.coerceAtLeast(1)
                    if (frac < 0.28f) step(-1) else if (frac > 0.72f) step(1)
                }
            }
    ) {
        if (loading || cropped == null) {
            CircularProgressIndicator(modifier = Modifier.align(Alignment.Center))
        } else {
            Column(
                modifier = Modifier
                    .fillMaxSize()
                    .verticalScroll(rememberScrollState())
                    .padding(top = 64.dp, bottom = 84.dp, start = 4.dp, end = 4.dp),
                horizontalAlignment = Alignment.CenterHorizontally
            ) {
                Image(
                    bitmap = cropped!!.asImageBitmap(),
                    contentDescription = "Sütun görünümü",
                    contentScale = ContentScale.FillWidth,
                    colorFilter = pdfThemeColorFilter(theme),
                    modifier = Modifier.fillMaxWidth()
                )
            }
        }

        // Üst bilgi çubuğu
        Surface(
            shape = RoundedCornerShape(99.dp),
            tonalElevation = 6.dp,
            shadowElevation = 6.dp,
            modifier = Modifier
                .align(Alignment.TopCenter)
                .padding(top = 12.dp, start = 12.dp, end = 12.dp)
        ) {
            Row(
                modifier = Modifier.padding(horizontal = 12.dp, vertical = 4.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(8.dp)
            ) {
                Text(
                    "Sayfa ${pageIndex + 1}/${model.pageCount} · ${quadLabels[quad]} (${quad + 1}/4)",
                    style = MaterialTheme.typography.labelLarge,
                    fontWeight = FontWeight.SemiBold
                )
                IconButton(onClick = onClose) {
                    Icon(Icons.Default.Close, contentDescription = "Sütun modundan çık")
                }
            }
        }

        // Alt gezinme çubuğu
        Surface(
            shape = RoundedCornerShape(99.dp),
            tonalElevation = 6.dp,
            shadowElevation = 6.dp,
            modifier = Modifier
                .align(Alignment.BottomCenter)
                .padding(bottom = 16.dp)
        ) {
            Row(
                modifier = Modifier.padding(horizontal = 8.dp, vertical = 2.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(4.dp)
            ) {
                IconButton(
                    enabled = quad > 0 || pageIndex > 0,
                    onClick = { step(-1) }
                ) {
                    Icon(Icons.AutoMirrored.Filled.KeyboardArrowLeft, contentDescription = "Önceki sütun")
                }
                for (i in 0..3) {
                    val active = i == quad
                    Text(
                        "${i + 1}",
                        style = MaterialTheme.typography.labelLarge,
                        fontWeight = if (active) FontWeight.Bold else FontWeight.Normal,
                        color = if (active) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.onSurfaceVariant,
                        modifier = Modifier
                            .background(
                                if (active) MaterialTheme.colorScheme.primaryContainer else androidx.compose.ui.graphics.Color.Transparent,
                                RoundedCornerShape(99.dp)
                            )
                            .clickable { quad = i }
                            .padding(horizontal = 10.dp, vertical = 6.dp)
                    )
                }
                IconButton(
                    enabled = quad < 3 || pageIndex < model.pageCount - 1,
                    onClick = { step(1) }
                ) {
                    Icon(Icons.AutoMirrored.Filled.KeyboardArrowRight, contentDescription = "Sonraki sütun")
                }
            }
        }
    }
}

/** Aynı PDF içinde bağımsız sayfa gösteren bölünmüş referans bölmesi (Ek / Tablo / Kaynakça). */
@Composable
fun PDFSplitReferencePane(
    model: PDFReaderModel,
    initialPage: Int,
    theme: ReaderTheme,
    onClose: () -> Unit,
    modifier: Modifier = Modifier
) {
    var refPage by remember { mutableIntStateOf(initialPage.coerceIn(0, (model.pageCount - 1).coerceAtLeast(0))) }
    var bmp by remember { mutableStateOf<Bitmap?>(null) }

    LaunchedEffect(refPage) {
        bmp = model.renderPage(refPage, targetWidthPx = 1400)
    }

    Surface(
        tonalElevation = 2.dp,
        color = theme.color,
        modifier = modifier
    ) {
        Column(modifier = Modifier.fillMaxSize()) {
            Surface(tonalElevation = 4.dp, modifier = Modifier.fillMaxWidth()) {
                Row(
                    modifier = Modifier.fillMaxWidth().padding(horizontal = 8.dp, vertical = 2.dp),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Text(
                        "Referans · Sayfa ${refPage + 1}/${model.pageCount}",
                        style = MaterialTheme.typography.labelLarge,
                        fontWeight = FontWeight.SemiBold,
                        modifier = Modifier.weight(1f).padding(start = 4.dp)
                    )
                    IconButton(enabled = refPage > 0, onClick = { refPage -= 1 }) {
                        Icon(Icons.AutoMirrored.Filled.KeyboardArrowLeft, contentDescription = "Önceki referans sayfa")
                    }
                    IconButton(enabled = refPage < model.pageCount - 1, onClick = { refPage += 1 }) {
                        Icon(Icons.AutoMirrored.Filled.KeyboardArrowRight, contentDescription = "Sonraki referans sayfa")
                    }
                    IconButton(onClick = onClose) {
                        Icon(Icons.Default.Close, contentDescription = "Referans bölmesini kapat")
                    }
                }
            }
            Box(modifier = Modifier.weight(1f).fillMaxWidth()) {
                val image = bmp
                if (image == null) {
                    CircularProgressIndicator(modifier = Modifier.align(Alignment.Center))
                } else {
                    Column(
                        modifier = Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(6.dp),
                        horizontalAlignment = Alignment.CenterHorizontally
                    ) {
                        Image(
                            bitmap = image.asImageBitmap(),
                            contentDescription = "Referans sayfa",
                            contentScale = ContentScale.FillWidth,
                            colorFilter = pdfThemeColorFilter(theme),
                            modifier = Modifier.fillMaxWidth()
                        )
                    }
                }
            }
        }
    }
}
