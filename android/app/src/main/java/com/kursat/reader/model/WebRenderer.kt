package com.kursat.reader.model

import android.annotation.SuppressLint
import android.content.Context
import android.os.Handler
import android.os.Looper
import android.webkit.WebResourceError
import android.webkit.WebResourceRequest
import android.webkit.WebView
import android.webkit.WebViewClient
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeoutOrNull
import org.json.JSONTokener
import kotlin.coroutines.resume

/**
 * Sayfayı gizli bir WebView'de yükleyip JavaScript'in çizdiği son HTML'i döner.
 * Düz indirmede metin bulunamayan (istemci tarafında render edilen) siteler için yedek yoldur.
 */
object WebRenderer {
    @SuppressLint("SetJavaScriptEnabled")
    suspend fun renderedHTML(context: Context, url: String): String? = withContext(Dispatchers.Main) {
        val wv = WebView(context.applicationContext)
        try {
            wv.settings.javaScriptEnabled = true
            wv.settings.domStorageEnabled = true
            val loaded = CompletableDeferred<Boolean>()
            wv.webViewClient = object : WebViewClient() {
                override fun onPageFinished(view: WebView?, u: String?) { loaded.complete(true) }
                override fun onReceivedError(view: WebView?, request: WebResourceRequest?, error: WebResourceError?) {
                    if (request?.isForMainFrame == true) loaded.complete(false)
                }
            }
            wv.loadUrl(url)
            if (withTimeoutOrNull(30_000) { loaded.await() } != true) return@withContext null

            // İçerik yüklenip metin uzunluğu durulana kadar bekle (en fazla ~15 sn)
            var last = -1
            var stable = 0
            for (i in 0 until 30) {
                delay(500)
                val len = eval(wv, "(document.body && document.body.innerText || '').length")?.toIntOrNull() ?: 0
                if (len > 800 && len == last) stable++ else stable = 0
                last = len
                if (stable >= 2) break
            }
            val raw = eval(wv, "document.documentElement.outerHTML") ?: return@withContext null
            // evaluateJavascript sonucu JSON dizgesidir; kaçışları çöz
            (JSONTokener(raw).nextValue() as? String)
        } finally {
            Handler(Looper.getMainLooper()).post { wv.stopLoading(); wv.destroy() }
        }
    }

    private suspend fun eval(wv: WebView, js: String): String? =
        suspendCancellableCoroutine { cont -> wv.evaluateJavascript(js) { cont.resume(it) } }
}
