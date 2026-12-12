package com.kursat.reader.ui.shared

import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.LinearGradient
import android.graphics.Paint
import android.graphics.Shader
import android.graphics.Typeface
import android.net.Uri
import android.text.Layout
import android.text.StaticLayout
import android.text.TextPaint
import android.text.TextUtils
import androidx.core.content.FileProvider
import com.kursat.reader.model.ReaderTheme
import java.io.File
import java.io.FileOutputStream
import kotlin.math.max

enum class QuoteTemplate(val title: String) {
    classic("Klasik (okuma temam)"), minimal("Minimal"), gradient("Gradyan"), paper("Kâğıt"), night("Gece"), poster("Poster")
}

enum class QuoteFormat(val title: String, val width: Int, val minHeight: Int, val fixed: Boolean) {
    square("Kare 1:1", 1080, 1080, false),
    portrait("Dikey 4:5", 1080, 1350, true),
    story("Hikâye 9:16", 1080, 1920, true),
    landscape("Yatay 1.91:1", 1200, 630, true)
}

enum class QuoteFont(val title: String) { serif("Serif"), sans("Sans"), mono("Mono") }

data class QuoteCardOptions(
    val template: QuoteTemplate = QuoteTemplate.classic,
    val format: QuoteFormat = QuoteFormat.square,
    val font: QuoteFont = QuoteFont.serif,
    val showNote: Boolean = false,
    val showCover: Boolean = false
)

/** Paylaşılacak bir vurgu: metin, kitap, yazar, not ve (varsa) kapak dosyası. */
data class QuoteItem(val text: String, val title: String, val author: String, val note: String, val cover: File?)

/** Vurguyu paylaşmak için alıntı kartı: şablon, boyut, yazı tipi, not ve kapak seçenekleriyle PNG üretir. */
object QuoteCard {
    private class Palette(val bg: Int, val fg: Int, val accent: Int, val bg2: Int? = null)

    private fun palette(t: QuoteTemplate, theme: ReaderTheme): Palette = when (t) {
        QuoteTemplate.classic -> Palette(Color.parseColor(theme.bgHex), Color.parseColor(theme.textHex), Color.parseColor(theme.translationHex))
        QuoteTemplate.minimal -> Palette(Color.WHITE, Color.parseColor("#111111"), Color.parseColor("#111111"))
        QuoteTemplate.gradient -> Palette(Color.parseColor("#4F46E5"), Color.WHITE, Color.parseColor("#FDE68A"), Color.parseColor("#DB2777"))
        QuoteTemplate.paper -> Palette(Color.parseColor("#F3EAD7"), Color.parseColor("#3B2F1E"), Color.parseColor("#8A4B08"))
        QuoteTemplate.night -> Palette(Color.parseColor("#0B0D12"), Color.parseColor("#E8E6E1"), Color.parseColor("#E0B65A"))
        QuoteTemplate.poster -> Palette(Color.parseColor("#FFD60A"), Color.parseColor("#111111"), Color.parseColor("#111111"))
    }

    private fun typeface(f: QuoteFont, bold: Boolean = false): Typeface {
        val base = when (f) { QuoteFont.serif -> Typeface.SERIF; QuoteFont.sans -> Typeface.SANS_SERIF; QuoteFont.mono -> Typeface.MONOSPACE }
        return Typeface.create(base, if (bold) Typeface.BOLD else Typeface.NORMAL)
    }

    private fun layout(text: String, paint: TextPaint, width: Int, maxLines: Int = Int.MAX_VALUE): StaticLayout =
        StaticLayout.Builder.obtain(text, 0, text.length, paint, width)
            .setAlignment(Layout.Alignment.ALIGN_NORMAL)
            .setLineSpacing(0f, 1.25f)
            .setMaxLines(maxLines)
            .setEllipsize(TextUtils.TruncateAt.END)
            .build()

    fun render(
        text: String, title: String, author: String, theme: ReaderTheme,
        options: QuoteCardOptions = QuoteCardOptions(), note: String = "", cover: Bitmap? = null
    ): Bitmap {
        val pal = palette(options.template, theme)
        val f = options.format
        val w = f.width
        val pad = (w * 0.083f).toInt()
        val poster = options.template == QuoteTemplate.poster
        val quote = if (poster) text.uppercase() else text
        val innerW = w - 2 * pad

        val footerH = 150
        val markH = if (options.template == QuoteTemplate.minimal || poster) 0 else 150
        val notePaint = TextPaint(Paint.ANTI_ALIAS_FLAG).apply { color = pal.fg; alpha = 190; textSize = 34f; typeface = Typeface.create(typeface(options.font), Typeface.ITALIC) }
        val noteLayout = if (options.showNote && note.isNotBlank()) layout("✎ ${note.trim()}", notePaint, innerW, 4) else null
        val noteH = if (noteLayout == null) 0 else noteLayout.height + 40

        var size = when { quote.length < 120 -> 68f; quote.length < 260 -> 56f; else -> 46f }
        if (poster) size += 8f
        fun bodyLayout(sz: Float): StaticLayout {
            val p = TextPaint(Paint.ANTI_ALIAS_FLAG).apply { color = pal.fg; textSize = sz; typeface = typeface(options.font, poster) }
            return layout(quote, p, innerW)
        }
        var body = bodyLayout(size)
        val h: Int
        if (f.fixed) {
            h = f.minHeight
            val avail = h - 2 * pad - footerH - markH - noteH
            while (body.height > avail && size > 22f) { size -= 2f; body = bodyLayout(size) }
        } else {
            h = max(f.minHeight, pad + markH + body.height + noteH + 60 + footerH + pad)
        }

        val bmp = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
        val c = Canvas(bmp)
        if (pal.bg2 != null) {
            val p = Paint().apply { shader = LinearGradient(0f, 0f, w.toFloat(), h.toFloat(), pal.bg, pal.bg2, Shader.TileMode.CLAMP) }
            c.drawRect(0f, 0f, w.toFloat(), h.toFloat(), p)
        } else c.drawColor(pal.bg)
        if (options.template == QuoteTemplate.paper) {
            val p = Paint().apply { color = pal.accent; alpha = 115; style = Paint.Style.STROKE; strokeWidth = 3f }
            c.drawRect(28f, 28f, w - 28f, h - 28f, p)
        }

        var y = pad.toFloat()
        if (markH > 0) {
            val mark = TextPaint(Paint.ANTI_ALIAS_FLAG).apply { color = pal.accent; textSize = 220f; typeface = typeface(options.font, true) }
            c.drawText("“", pad.toFloat(), y + 110f, mark)
            y += markH - 40
        }
        if (f.fixed) {
            val avail = h - 2 * pad - footerH - markH - noteH
            y += max(0f, (avail - body.height) / 2f)
        }
        c.save(); c.translate(pad.toFloat(), y); body.draw(c); c.restore()
        y += body.height
        noteLayout?.let { c.save(); c.translate(pad.toFloat(), y + 28f); it.draw(c); c.restore() }

        val footerTop = h - pad - footerH + 30f
        c.drawRect(pad.toFloat(), footerTop, pad + 80f, footerTop + 5f, Paint().apply { color = pal.accent })
        var tx = pad.toFloat()
        if (cover != null) {
            val ch = 110f
            val cw = ch * cover.width / cover.height
            c.drawBitmap(cover, null, android.graphics.RectF(pad.toFloat(), footerTop + 18f, pad + cw, footerTop + 18f + ch), Paint(Paint.FILTER_BITMAP_FLAG))
            tx = pad + cw + 20f
        }
        val textW = (w - pad - tx).toInt()
        val titlePaint = TextPaint(Paint.ANTI_ALIAS_FLAG).apply { color = pal.fg; textSize = 36f; typeface = typeface(options.font, true) }
        val authorPaint = TextPaint(Paint.ANTI_ALIAS_FLAG).apply { color = pal.fg; alpha = 180; textSize = 30f; typeface = typeface(options.font) }
        val tl = StaticLayout.Builder.obtain(title, 0, title.length, titlePaint, textW).setMaxLines(2).setEllipsize(TextUtils.TruncateAt.END).build()
        c.save(); c.translate(tx, footerTop + 12f); tl.draw(c); c.restore()
        if (author.isNotEmpty()) {
            val al = StaticLayout.Builder.obtain(author, 0, author.length, authorPaint, textW).setMaxLines(1).setEllipsize(TextUtils.TruncateAt.END).build()
            c.save(); c.translate(tx, footerTop + 12f + tl.height + 6f); al.draw(c); c.restore()
        }
        return bmp
    }

    fun renderItem(it: QuoteItem, theme: ReaderTheme, o: QuoteCardOptions): Bitmap {
        val cover = if (o.showCover) it.cover?.takeIf { f -> f.exists() }?.let { f -> android.graphics.BitmapFactory.decodeFile(f.absolutePath) } else null
        return render(it.text, it.title, it.author, theme, o, it.note, cover)
    }

    private fun writePng(context: Context, bmp: Bitmap, name: String): Uri {
        val dir = File(context.cacheDir, "quotes").apply { mkdirs() }
        val file = File(dir, name)
        FileOutputStream(file).use { bmp.compress(Bitmap.CompressFormat.PNG, 100, it) }
        return FileProvider.getUriForFile(context, "${context.packageName}.fileprovider", file)
    }

    /** Kartları PNG olarak üretir ve paylaşım menüsünü açar (tek ya da çoklu). */
    fun share(context: Context, items: List<QuoteItem>, theme: ReaderTheme, options: QuoteCardOptions) {
        try {
            val uris = items.mapIndexed { i, it -> writePng(context, renderItem(it, theme, options), "alinti-${System.currentTimeMillis()}-$i.png") }
            val send = if (uris.size == 1) Intent(Intent.ACTION_SEND).apply { putExtra(Intent.EXTRA_STREAM, uris[0]) }
            else Intent(Intent.ACTION_SEND_MULTIPLE).apply { putParcelableArrayListExtra(Intent.EXTRA_STREAM, ArrayList(uris)) }
            send.type = "image/png"
            send.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            context.startActivity(Intent.createChooser(send, "Alıntı kartı").addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        } catch (_: Exception) {
        }
    }

    /** Eski API: varsayılan seçeneklerle doğrudan paylaşır. */
    fun share(context: Context, text: String, title: String, author: String, theme: ReaderTheme) =
        share(context, listOf(QuoteItem(text, title, author, "", null)), theme, QuoteCardOptions())
}
