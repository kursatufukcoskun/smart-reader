package com.kursat.reader.epub

import android.graphics.BitmapFactory
import android.net.Uri
import java.io.File
import java.util.concurrent.ConcurrentHashMap

/**
 * Beyaz (ya da saydam) zemin üstüne siyah-beyaz çizilmiş küçük resimleri bulur:
 * kitaplardaki resim formüller. Okuyucu bunları sayfa rengine uydurur.
 */
class InkImages {
    private val cache = ConcurrentHashMap<String, Boolean>()

    /** Bölümdeki formül resimlerinin `src` değerleri (HTML'de yazıldığı gibi). Ana iş parçacığında çağırma. */
    fun find(chapter: File): List<String> {
        val html = runCatching { chapter.readText() }.getOrNull() ?: return emptyList()
        return sources(html).filter { src ->
            val uri = Uri.parse(src)
            val path = uri.path
            if (uri.scheme != null || path == null) return@filter false
            val file = File(chapter.parentFile, path)
            // Okunamayan resim olduğu gibi kalır.
            runCatching { cache.getOrPut(file.path) { check(file) } }.getOrDefault(false)
        }
    }

    private fun check(file: File): Boolean {
        if (file.length() > MAX_FILE_BYTES) return false
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeFile(file.path, bounds)
        if (bounds.outWidth !in 1..MAX_WIDTH || bounds.outHeight !in 1..MAX_HEIGHT) return false
        val bitmap = BitmapFactory.decodeFile(file.path) ?: return false
        val pixels = IntArray(bitmap.width * bitmap.height)
        bitmap.getPixels(pixels, 0, bitmap.width, 0, 0, bitmap.width, bitmap.height)
        bitmap.recycle()
        return isInk(pixels)
    }

    companion object {
        private const val MAX_FILE_BYTES = 200_000L
        private const val MAX_WIDTH = 2000
        private const val MAX_HEIGHT = 400
        private val IMG_SRC = Regex("""<img\b[^>]*?\ssrc\s*=\s*(["'])(.*?)\1""", RegexOption.IGNORE_CASE)

        fun sources(html: String): List<String> =
            IMG_SRC.findAll(html).map { it.groupValues[2].replace("&amp;", "&") }.distinct().toList()

        /** Renksiz ve çoğu beyaz/saydam mı? Pikseller ARGB. Fotoğraflar ve renkli şekiller elenir. */
        fun isInk(argb: IntArray): Boolean {
            var paper = 0
            var ink = 0
            var coloured = 0
            for (p in argb) {
                val a = p ushr 24
                // Saydam pikseller beyaz kâğıt üstünde sayılır.
                fun over(c: Int) = (c * a + 255 * (255 - a)) / 255
                val r = over((p shr 16) and 0xFF)
                val g = over((p shr 8) and 0xFF)
                val b = over(p and 0xFF)
                val hi = maxOf(r, g, b)
                val lo = minOf(r, g, b)
                if (hi - lo > 32) coloured++
                if (lo > 230) paper++
                if (hi < 128) ink++
            }
            return argb.isNotEmpty() && coloured < argb.size * 0.02 && paper > argb.size * 0.5 && ink > 0
        }
    }
}
