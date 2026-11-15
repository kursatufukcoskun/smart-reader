package com.kursat.reader.ui.shared

import android.content.Context
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.remember
import androidx.compose.ui.platform.LocalContext
import com.kursat.reader.ReaderApplication
import com.kursat.reader.ai.AIAssistant
import com.kursat.reader.ai.AIRequest
import com.kursat.reader.ai.Prompts
import com.kursat.reader.ai.ResponseCache
import com.kursat.reader.epub.EPUBPackage
import com.kursat.reader.model.Book
import com.kursat.reader.model.BookKind
import com.kursat.reader.model.HTMLText
import com.kursat.reader.model.LLMTier
import com.kursat.reader.model.Paths
import com.tom_roush.pdfbox.android.PDFBoxResourceLoader
import com.tom_roush.pdfbox.pdmodel.PDDocument
import com.tom_roush.pdfbox.text.PDFTextStripper
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

/** Kitaplıkta "Bu kitap ne hakkında?" için kitabın örnek metnini (içindekiler + başlangıç + son kısım) hazırlar. */
object BookPreview {
    private const val HEAD_CHARS = 30_000
    private const val TAIL_CHARS = 6_000

    /** Kitabı okuyucuda açmadan diskteki dosyasından örnek metin üretir. Metin yoksa null. */
    suspend fun sample(context: Context, book: Book): String? = withContext(Dispatchers.IO) {
        val s = try {
            if (book.kind == BookKind.epub) epubSample(book) else pdfSample(context, book)
        } catch (_: Exception) { "" }
        if (s.trim().length >= 200) s else null
    }

    private fun epubSample(book: Book): String {
        val pkg = EPUBPackage.load(Paths.epubRoot(book))
        val sb = StringBuilder()
        val toc = pkg.toc.map { it.title }.filter { it.isNotEmpty() }
        if (toc.isNotEmpty()) sb.append("İÇİNDEKİLER:\n").append(toc.take(80).joinToString("\n") { "- $it" }).append("\n\n")
        val head = StringBuilder()
        var used = -1
        for ((i, item) in pkg.spine.withIndex()) {
            val t = HTMLText.extract(item.file)
            if (t.isEmpty()) continue
            head.append(t).append("\n\n")
            used = i
            if (head.length >= HEAD_CHARS) break
        }
        sb.append(head.toString().take(HEAD_CHARS))
        if (used < pkg.spine.size - 1) {
            val t = HTMLText.extract(pkg.spine.last().file)
            if (t.isNotEmpty()) sb.append("\n\n[… kitabın son bölümünden …]\n").append(t.takeLast(TAIL_CHARS))
        }
        return sb.toString()
    }

    private fun pdfSample(context: Context, book: Book): String {
        if (!PDFBoxResourceLoader.isReady()) PDFBoxResourceLoader.init(context.applicationContext)
        PDDocument.load(Paths.file(book)).use { doc ->
            if (doc.isEncrypted) return ""
            val n = doc.numberOfPages
            fun pages(from: Int, to: Int): String = PDFTextStripper().apply { startPage = from; endPage = to }.getText(doc)
            val head = StringBuilder()
            var p = 1
            while (p <= n && head.length < HEAD_CHARS) { head.append(pages(p, minOf(p + 4, n))).append("\n\n"); p += 5 }
            val out = StringBuilder(head.toString().take(HEAD_CHARS))
            if (p <= n) {
                val tail = pages(maxOf(p, n - 4), n)
                if (tail.isNotBlank()) out.append("\n\n[… kitabın son sayfalarından …]\n").append(tail.takeLast(TAIL_CHARS))
            }
            return out.toString()
        }
    }
}

/** "Bu kitap ne hakkında?" paneli: örnek metni hazırlar, yapay zekâ ön bilgi özetini akıtır. */
@Composable
fun BookPreviewHost(book: Book, onDone: () -> Unit) {
    val app = LocalContext.current.applicationContext as ReaderApplication
    val ai = remember(book.id) { AIAssistant() }
    val shown by ai.isPresented.collectAsState()

    LaunchedEffect(book.id) {
        val sample = BookPreview.sample(app, book)
        if (sample == null) {
            ai.showError(book.title, "Kitaptan metin çıkarılamadı (taranmış PDF olabilir).")
            return@LaunchedEffect
        }
        val cfg = app.settings.current.config(LLMTier.smart)
        ai.start(
            AIRequest(
                title = "Ne hakkında: ${book.title}",
                system = Prompts.summarySystem,
                user = Prompts.bookPreview(book.title, book.author, sample),
                config = cfg,
                maxTokens = 1500,
                cacheKey = ResponseCache.key("preview", cfg.cacheID, book.id, Prompts.lang)
            )
        )
    }
    // Panel kapanınca (başladıktan sonra) durumu temizle
    var wasShown = remember(book.id) { booleanArrayOf(false) }
    LaunchedEffect(shown) {
        if (shown) wasShown[0] = true else if (wasShown[0]) onDone()
    }
    AIPanelSheet(ai = ai, vocab = app.vocab)
}
