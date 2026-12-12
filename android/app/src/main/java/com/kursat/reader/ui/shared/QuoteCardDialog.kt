package com.kursat.reader.ui.shared

import androidx.compose.foundation.Image
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Button
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.FilterChip
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.kursat.reader.model.ReaderTheme
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

/** Alıntı kartı seçenekleri + canlı önizleme; birden çok vurgu için toplu paylaşım. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun QuoteCardSheet(items: List<QuoteItem>, theme: ReaderTheme, onDismiss: () -> Unit) {
    val context = LocalContext.current
    var o by remember { mutableStateOf(QuoteCardOptions()) }
    var preview by remember { mutableStateOf<android.graphics.Bitmap?>(null) }

    LaunchedEffect(o) {
        preview = withContext(Dispatchers.Default) { QuoteCard.renderItem(items.first(), theme, o) }
    }

    @Composable
    fun <T> Chips(title: String, values: List<T>, cur: T, label: (T) -> String, set: (T) -> Unit) {
        Text(title, style = MaterialTheme.typography.titleSmall, fontWeight = FontWeight.SemiBold)
        LazyRow(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            items(values) { v -> FilterChip(selected = v == cur, onClick = { set(v) }, label = { Text(label(v)) }) }
        }
    }

    ModalBottomSheet(onDismissRequest = onDismiss) {
        Column(
            modifier = Modifier.fillMaxWidth().verticalScroll(rememberScrollState()).padding(horizontal = 20.dp, vertical = 8.dp),
            verticalArrangement = Arrangement.spacedBy(10.dp)
        ) {
            Text(if (items.size > 1) "Alıntı kartları (${items.size})" else "Alıntı kartı", style = MaterialTheme.typography.titleLarge, fontWeight = FontWeight.Bold)
            Box(modifier = Modifier.fillMaxWidth().height(320.dp), contentAlignment = Alignment.Center) {
                val b = preview
                if (b == null) CircularProgressIndicator(modifier = Modifier.size(28.dp))
                else Image(bitmap = b.asImageBitmap(), contentDescription = null, contentScale = ContentScale.Fit, modifier = Modifier.fillMaxSize())
            }
            Chips("Şablon", QuoteTemplate.entries, o.template, { it.title }) { o = o.copy(template = it) }
            Chips("Boyut", QuoteFormat.entries, o.format, { it.title }) { o = o.copy(format = it) }
            Chips("Yazı tipi", QuoteFont.entries, o.font, { it.title }) { o = o.copy(font = it) }
            Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.fillMaxWidth()) {
                Text("Notumu ekle", modifier = Modifier.weight(1f))
                Switch(checked = o.showNote, onCheckedChange = { o = o.copy(showNote = it) })
            }
            Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.fillMaxWidth()) {
                Text("Kitap kapağını ekle", modifier = Modifier.weight(1f))
                Switch(checked = o.showCover, onCheckedChange = { o = o.copy(showCover = it) })
            }
            Row(horizontalArrangement = Arrangement.End, modifier = Modifier.fillMaxWidth().padding(bottom = 16.dp)) {
                TextButton(onClick = onDismiss) { Text("Kapat") }
                Button(onClick = { QuoteCard.share(context, items, theme, o); onDismiss() }) { Text(if (items.size > 1) "Hepsini paylaş" else "Paylaş") }
            }
        }
    }
}
