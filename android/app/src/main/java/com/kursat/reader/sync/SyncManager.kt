package com.kursat.reader.sync

import android.content.Context
import android.content.SharedPreferences
import com.kursat.reader.model.*
import kotlinx.coroutines.*
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.serialization.Serializable
import kotlinx.serialization.encodeToString
import kotlinx.serialization.json.Json
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody.Companion.toRequestBody
import okhttp3.RequestBody.Companion.asRequestBody
import com.kursat.reader.epub.ZipWriter
import kotlinx.serialization.json.JsonElement
import java.io.File
import java.io.FileOutputStream
import java.time.Instant
import java.util.UUID
import java.util.concurrent.TimeUnit

@Serializable
data class ItemsFile<T>(
    val version: Int = 1,
    val items: List<T>,
    val deleted: Map<String, String>
)

@Serializable
data class ProgressRecord(
    val position: Int,
    val scrollFraction: Double,
    val progress: Double,
    val updatedAt: String,
    /** Konumu kaydeden cihazın adı ve o konumdaki kısa metin (çakışma ekranında gösterilir). */
    val device: String? = null,
    val snippet: String? = null
)

@Serializable
data class ProgressFile(
    val version: Int = 1,
    val books: Map<String, ProgressRecord>
)

@Serializable
data class LogFile(
    val version: Int = 1,
    val entries: List<ReadingEntry>
)

@Serializable
data class SettingsFile(
    val version: Int = 1,
    val updatedAt: String,
    val theme: String,
    val font: String,
    val fontScale: Double,
    val lineHeight: Double,
    val margin: Double,
    val readingMode: String,
    val columns: String,
    val warmth: Double,
    val edgeTap: Boolean,
    val highlightColor: String
)

object SyncMerge {
    /**
     * SYNC.md & iOS SyncMerge.items birebir karşılığı:
     * Her kayıtta damgası yeni olan kazanır; silme kaydı kayıttan yeniyse kaydı düşürür.
     */
    fun <T> items(
        local: List<T>,
        remote: List<T>,
        localDeleted: Map<String, String>,
        remoteDeleted: Map<String, String>,
        idOf: (T) -> String,
        stampOf: (T) -> Instant
    ): Pair<List<T>, Map<String, String>> {
        val deleted = mutableMapOf<String, Instant>()
        for ((k, v) in localDeleted) {
            deleted[k.uppercase()] = IsoDate.parse(v)
        }
        for ((k, v) in remoteDeleted) {
            val uk = k.uppercase()
            val rv = IsoDate.parse(v)
            val cur = deleted[uk]
            if (cur == null || rv.isAfter(cur)) {
                deleted[uk] = rv
            }
        }

        val map = mutableMapOf<String, T>()
        for (l in local) {
            map[idOf(l).uppercase()] = l
        }
        for (r in remote) {
            val rk = idOf(r).uppercase()
            val l = map[rk]
            if (l != null && !stampOf(r).isAfter(stampOf(l))) continue
            map[rk] = r
        }

        val kept = map.values.filter { item ->
            val d = deleted[idOf(item).uppercase()] ?: return@filter true
            stampOf(item).isAfter(d)
        }.sortedBy { idOf(it).uppercase() }

        val deletedStrings = deleted
            .mapValues { (_, inst) -> Instant.ofEpochSecond(inst.epochSecond).toString() }
            .toSortedMap()

        return kept to deletedStrings
    }
}

sealed class SyncState {
    data object SignedOut : SyncState()
    data object Idle : SyncState()
    data object Syncing : SyncState()
    data class Error(val message: String) : SyncState()
}

class SyncManager(
    private val context: Context,
    private val library: LibraryStore,
    private val highlights: HighlightStore,
    private val vocab: VocabStore,
    private val bookmarks: BookmarkStore,
    private val tracker: ReadingTracker,
    private val settings: ReaderSettings,
    private val knownWords: KnownWordStore,
    private val bookCards: BookCardStore,
    private val journal: JournalStore,
    private val encounters: EncounterStore,
    /** Bu cihazın insan okunur adı (progress.json `device`). */
    private val deviceLabel: String = android.os.Build.MODEL ?: "Android"
) {
    private val prefs: SharedPreferences =
        context.getSharedPreferences("reader_sync", Context.MODE_PRIVATE)
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)

    private companion object {
        /** syncNow içindeki veri dosyası sayısı. */
        const val DATA_STEPS = 11
    }

    private val _state = MutableStateFlow<SyncState>(
        if (GoogleAuth.isSignedIn.value) SyncState.Idle else SyncState.SignedOut
    )
    val state: StateFlow<SyncState> = _state.asStateFlow()

    private val _lastSync = MutableStateFlow<String?>(prefs.getString("lastSync", null))
    val lastSync: StateFlow<String?> = _lastSync.asStateFlow()

    @Volatile private var busy = false
    @Volatile private var transferring = false
    @Volatile private var pendingResync = false

    /** Büyük dosya aktarımı sürerken gösterilen not ("Yükleniyor: …"). */
    private val _transferNote = MutableStateFlow<String?>(null)
    val transferNote: StateFlow<String?> = _transferNote.asStateFlow()

    /** Süren senkronun/aktarımın yüzdesi; iş yoksa null. */
    private val _progress = MutableStateFlow<SyncProgress?>(null)
    val progress: StateFlow<SyncProgress?> = _progress.asStateFlow()

    /** Yalnızca görünen metin değişince yayınla (her veri parçasında arayüzü yeniden çizme). */
    private fun report(p: SyncProgress) {
        if (p.text != _progress.value?.text) _progress.value = p
    }

    /** Ek tur gerekirse (`pendingResync`) yüzde geri gitmez; kitap aktarımı sürüyorsa onun yüzdesi kalır. */
    private fun dataStep(done: Int) {
        if (transferring) return
        val p = SyncProgress.data(done, DATA_STEPS + 1)
        if (p.fraction > (_progress.value?.fraction ?: -1.0)) report(p)
    }

    val json = Json {
        ignoreUnknownKeys = true
        encodeDefaults = true
        explicitNulls = false
    }

    private val bigClient = OkHttpClient.Builder()
        .connectTimeout(30, TimeUnit.SECONDS)
        .readTimeout(10, TimeUnit.MINUTES)
        .writeTimeout(10, TimeUnit.MINUTES)
        .callTimeout(0, TimeUnit.MILLISECONDS)
        .build()

    private val httpClient = OkHttpClient.Builder()
        .connectTimeout(30, TimeUnit.SECONDS)
        .readTimeout(30, TimeUnit.SECONDS)
        .build()

    init {
        settings.onSettingsChanged = {
            syncSoon()
        }
        scope.launch {
            GoogleAuth.isSignedIn.collect { signedIn ->
                if (signedIn && _state.value == SyncState.SignedOut) {
                    _state.value = SyncState.Idle
                } else if (!signedIn) {
                    _state.value = SyncState.SignedOut
                }
            }
        }
    }

    fun signOut() {
        GoogleAuth.signOut()
        _state.value = SyncState.SignedOut
    }

    fun syncSoon() {
        if (!GoogleAuth.isSignedIn.value) return
        scope.launch {
            syncNow()
        }
    }

    suspend fun syncNow() = withContext(Dispatchers.IO) {
        if (!GoogleAuth.isSignedIn.value) return@withContext
        // Bir senkron sürerken yeni istek gelirse (ör. yeni vurgu) bitince bir tur daha yapılır.
        if (busy) {
            pendingResync = true
            return@withContext
        }
        busy = true
        if (!transferring) _progress.value = SyncProgress.data(0, 1)
        _state.value = SyncState.Syncing
        var files: Map<String, String> = emptyMap()
        try {
          do {
            pendingResync = false
            files = listFiles()

            // 1. highlights.json
            run {
                dataStep(1)
                val name = "highlights.json"
                val (remote, raw) = fetch<ItemsFile<Highlight>>(name, files)
                val (items, del) = SyncMerge.items(
                    local = highlights.items.value,
                    remote = remote?.items ?: emptyList(),
                    localDeleted = highlights.deleted,
                    remoteDeleted = remote?.deleted ?: emptyMap(),
                    idOf = { it.id },
                    stampOf = { it.stamp }
                )
                withContext(Dispatchers.Main) {
                    highlights.replaceFromSync(items, del)
                }
                push(ItemsFile(items = items, deleted = del), name, files, raw)
            }

            // 2. vocab.json
            run {
                dataStep(2)
                val name = "vocab.json"
                val (remote, raw) = fetch<ItemsFile<VocabEntry>>(name, files)
                val (items, del) = SyncMerge.items(
                    local = vocab.entries.value,
                    remote = remote?.items ?: emptyList(),
                    localDeleted = vocab.deleted,
                    remoteDeleted = remote?.deleted ?: emptyMap(),
                    idOf = { it.id },
                    stampOf = { it.stamp }
                )
                withContext(Dispatchers.Main) {
                    vocab.replaceFromSync(items, del)
                }
                push(ItemsFile(items = items, deleted = del), name, files, raw)
            }

            // 3. bookmarks.json
            run {
                dataStep(3)
                val name = "bookmarks.json"
                val (remote, raw) = fetch<ItemsFile<Bookmark>>(name, files)
                val (items, del) = SyncMerge.items(
                    local = bookmarks.items.value,
                    remote = remote?.items ?: emptyList(),
                    localDeleted = bookmarks.deleted,
                    remoteDeleted = remote?.deleted ?: emptyMap(),
                    idOf = { it.id },
                    stampOf = { it.stamp }
                )
                withContext(Dispatchers.Main) {
                    bookmarks.replaceFromSync(items, del)
                }
                push(ItemsFile(items = items, deleted = del), name, files, raw)
            }

            // 3a. known-words.json
            run {
                dataStep(4)
                val name = "known-words.json"
                val (remote, raw) = fetch<ItemsFile<KnownWord>>(name, files)
                val (items, del) = SyncMerge.items(
                    local = knownWords.items.value,
                    remote = remote?.items ?: emptyList(),
                    localDeleted = knownWords.deleted,
                    remoteDeleted = remote?.deleted ?: emptyMap(),
                    idOf = { it.id },
                    stampOf = { it.stamp }
                )
                withContext(Dispatchers.Main) { knownWords.replaceFromSync(items, del) }
                push(ItemsFile(items = items, deleted = del), name, files, raw)
            }

            // 3a'. bookcards.json
            run {
                dataStep(5)
                val name = "bookcards.json"
                val (remote, raw) = fetch<ItemsFile<BookCard>>(name, files)
                val (items, del) = SyncMerge.items(
                    local = bookCards.items.value,
                    remote = remote?.items ?: emptyList(),
                    localDeleted = bookCards.deleted,
                    remoteDeleted = remote?.deleted ?: emptyMap(),
                    idOf = { it.id },
                    stampOf = { it.stamp }
                )
                withContext(Dispatchers.Main) { bookCards.replaceFromSync(items, del) }
                push(ItemsFile(items = items, deleted = del), name, files, raw)
            }

            // 3a''. journal.json
            run {
                dataStep(6)
                val name = "journal.json"
                val (remote, raw) = fetch<ItemsFile<JournalEntry>>(name, files)
                val (items, del) = SyncMerge.items(
                    local = journal.items.value,
                    remote = remote?.items ?: emptyList(),
                    localDeleted = journal.deleted,
                    remoteDeleted = remote?.deleted ?: emptyMap(),
                    idOf = { it.id },
                    stampOf = { it.stamp }
                )
                withContext(Dispatchers.Main) { journal.replaceFromSync(items, del) }
                push(ItemsFile(items = items, deleted = del), name, files, raw)
            }

            // 3a'''. encounters.json
            run {
                dataStep(7)
                val name = "encounters.json"
                val (remote, raw) = fetch<ItemsFile<VocabEncounter>>(name, files)
                val (items, del) = SyncMerge.items(
                    local = encounters.items.value,
                    remote = remote?.items ?: emptyList(),
                    localDeleted = encounters.deleted,
                    remoteDeleted = remote?.deleted ?: emptyMap(),
                    idOf = { it.id },
                    stampOf = { it.stamp }
                )
                withContext(Dispatchers.Main) { encounters.replaceFromSync(items, del) }
                push(ItemsFile(items = items, deleted = del), name, files, raw)
            }

            // 3b. library.json
            run {
                dataStep(8)
                val name = "library.json"
                val (remote, raw) = fetch<ItemsFile<LibraryEntry>>(name, files)
                val (items, del) = SyncMerge.items(
                    local = library.books.value.map { it.syncEntry() },
                    remote = remote?.items ?: emptyList(),
                    localDeleted = library.deleted,
                    remoteDeleted = remote?.deleted ?: emptyMap(),
                    idOf = { it.id },
                    stampOf = { IsoDate.parse(it.updatedAt) }
                )
                withContext(Dispatchers.Main) {
                    library.applyRemoteLibrary(items, del)
                }
                push(ItemsFile(items = items, deleted = del), name, files, raw)
            }

            // 4. progress.json
            run {
                dataStep(9)
                val name = "progress.json"
                val (remote, raw) = fetch<ProgressFile>(name, files)
                val merged = (remote?.books ?: emptyMap()).mapKeys { it.key.uppercase() }.toMutableMap()
                for (b in library.books.value) {
                    val key = b.id.uppercase()
                    val localStamp = IsoDate.parseOrNull(b.progressUpdatedAt) ?: Instant.EPOCH
                    val r = merged[key]
                    val remoteStamp = r?.let { IsoDate.parse(it.updatedAt) }
                    if (r != null && remoteStamp != null && remoteStamp.isAfter(localStamp)) {
                        // Bu cihazda hiç okunmadıysa ya da fark önemsizse sessizce uygula; aksi halde yerel konumu
                        // koru ve okuyucuda "Diğer cihazda şurada kaldın" diye sor.
                        withContext(Dispatchers.Main) {
                            if (b.progressUpdatedAt == null || !library.isSignificant(b, r.position, r.scrollFraction)) {
                                library.clearRemoteOffer(b.id)
                                library.applyRemoteProgress(b.id, r.position, r.scrollFraction, r.updatedAt)
                            } else {
                                library.offerRemoteProgress(
                                    b.id,
                                    com.kursat.reader.model.LibraryStore.RemoteProgressOffer(
                                        r.position, r.scrollFraction, r.progress, r.updatedAt, r.device, r.snippet
                                    )
                                )
                            }
                        }
                    } else {
                        withContext(Dispatchers.Main) { library.clearRemoteOffer(b.id) }
                        if (b.progressUpdatedAt != null && !(r != null && remoteStamp == localStamp)) {
                            merged[key] = ProgressRecord(
                                position = b.position,
                                scrollFraction = b.scrollFraction,
                                progress = b.progress,
                                updatedAt = b.progressUpdatedAt,
                                device = deviceLabel,
                                snippet = b.snippet
                            )
                        }
                    }
                }
                push(ProgressFile(books = merged.toSortedMap()), name, files, raw)
            }

            // 5. reading-log.json
            run {
                dataStep(10)
                val name = "reading-log.json"
                val (remote, raw) = fetch<LogFile>(name, files)
                val merged = withContext(Dispatchers.Main) {
                    tracker.mergeRemote(remote?.entries ?: emptyList())
                }
                val sorted = merged.sortedBy { it.id }
                push(LogFile(entries = sorted), name, files, raw)
            }

            // 6. settings.json
            run {
                dataStep(11)
                val name = "settings.json"
                val (remote, raw) = fetch<SettingsFile>(name, files)
                val localStampStr = settings.settingsStamp
                val localStamp = IsoDate.parseOrNull(localStampStr) ?: Instant.EPOCH
                val remoteStamp = remote?.let { IsoDate.parse(it.updatedAt) }
                if (remote != null && remoteStamp != null && remoteStamp.isAfter(localStamp)) {
                    withContext(Dispatchers.Main) {
                        settings.applyFromRemote(remote.updatedAt) { cur ->
                            // Okuma görünümü (tema, yazı, boyut, kolon…) bilerek uygulanmaz: telefon ve iPad ekranları farklı.
                            cur.copy(
                                highlightColor = HighlightColor.entries.firstOrNull { it.name == remote.highlightColor } ?: cur.highlightColor
                            )
                        }
                    }
                } else if (localStamp.isAfter(Instant.EPOCH) && (remoteStamp == null || localStamp.isAfter(remoteStamp))) {
                    val s = settings.current
                    val sf = SettingsFile(
                        updatedAt = localStampStr ?: IsoDate.now(),
                        theme = s.theme.name,
                        font = s.font.rawValue,
                        fontScale = s.fontScale,
                        lineHeight = s.lineHeight,
                        margin = s.margin,
                        readingMode = s.readingMode.name,
                        columns = s.columns.name,
                        warmth = s.warmth,
                        edgeTap = s.edgeTap,
                        highlightColor = s.highlightColor.name
                    )
                    push(sf, name, files, raw)
                }
            }

          } while (pendingResync)

            val now = IsoDate.now()
            _lastSync.value = now
            prefs.edit().putString("lastSync", now).apply()
            if (!transferring) _progress.value = null
            _state.value = SyncState.Idle
        } catch (e: Exception) {
            if (!transferring) _progress.value = null
            _state.value = SyncState.Error(e.message ?: "Senkron hatası")
            busy = false
            return@withContext
        }
        busy = false

        // Büyük dosya aktarımları ayrı çalışır; sürerken vurgu/ilerleme senkronu engellenmez.
        if (transferring) return@withContext
        transferring = true
        try {
            syncBookFiles(files)
        } catch (e: Exception) {
            _state.value = SyncState.Error(e.message ?: "Senkron hatası")
        } finally {
            transferring = false
            _transferNote.value = null
            _progress.value = null
        }
    }

    /** Kitap ve kapak dosyalarını yükler/indirir; her yerden silinenleri Drive'dan kaldırır. */
    private suspend fun syncBookFiles(files: Map<String, String>) {
        // 1) Her yerden silinen kitapların Drive dosyaları
        for (id in library.deleted.keys) {
            for (kind in BookKind.entries) files[Paths.driveBookName(id, kind)]?.let { deleteFile(it) }
            files[Paths.driveCoverName(id)]?.let { deleteFile(it) }
        }
        // 2) Yerel kitaplar ve kapaklar buluta
        val local = library.books.value.filterNot { it.isRemoteOnly }
        val pending = local.count { files[Paths.driveBookName(it.id, it.kind)] == null }
        var sent = 0
        for (b in local) {
            val name = Paths.driveBookName(b.id, b.kind)
            if (files[name] == null) {
                val index = sent++
                report(SyncProgress.books(index, pending, 0.0))
                var tmp: File? = null
                try {
                    val (file, mime) = when (b.kind) {
                        BookKind.epub -> {
                            _transferNote.value = "Yükleniyor: ${b.title}"
                            val t = File(context.cacheDir, "up-${UUID.randomUUID()}")
                            tmp = t
                            ZipWriter.zipDirectory(Paths.epubRoot(b), t)
                            t to "application/epub+zip"
                        }
                        BookKind.pdf -> Paths.file(b) to "application/pdf"
                    }
                    if (file.exists()) {
                        _transferNote.value = "Yükleniyor: ${b.title}"
                        uploadFile(name, null, file, mime) { report(SyncProgress.books(index, pending, it)) }
                    }
                } finally {
                    tmp?.delete()
                }
            }
            val cover = Paths.cover(b)
            if (files[Paths.driveCoverName(b.id)] == null && cover != null && cover.exists()) {
                uploadFile(Paths.driveCoverName(b.id), null, cover, "image/jpeg")
            }
        }
        // 3) Bulutta olup kapağı henüz inmemiş kitaplar
        for (b in library.books.value.filter { it.coverFile == null }) {
            val fid = files[Paths.driveCoverName(b.id)] ?: continue
            val local = "${b.id}-cover.jpg"
            downloadToFile(fid, File(Paths.base, local))
            withContext(Dispatchers.Main) { library.setCover(b.id, local) }
        }
    }

    /** Bulutta duran kitabı bu cihaza indirir (kitaba dokununca çağrılır). */
    suspend fun downloadBook(id: String, onProgress: ((Double) -> Unit)? = null) = withContext(Dispatchers.IO) {
        val b = library.book(id) ?: return@withContext
        if (!b.isRemoteOnly) return@withContext
        if (!GoogleAuth.isSignedIn.value) throw Exception("Google oturumu kapalı. Ayarlar'dan yeniden bağlanın.")
        val files = listFiles()
        val fid = files[Paths.driveBookName(b.id, b.kind)]
            ?: throw Exception("Kitap dosyası Drive'da bulunamadı. Diğer cihazın yüklemesini bekleyin.")
        val tmp = File(context.cacheDir, "dl-${UUID.randomUUID()}")
        try {
            downloadToFile(fid, tmp, onProgress)
            library.installDownloaded(b.id, tmp)
        } finally {
            if (tmp.exists() && b.kind == BookKind.epub) tmp.delete()
        }
    }

    private suspend fun deleteFile(id: String) {
        val token = GoogleAuth.validAccessToken()
        val req = Request.Builder()
            .url("https://www.googleapis.com/drive/v3/files/$id")
            .header("Authorization", "Bearer $token")
            .delete()
            .build()
        httpClient.newCall(req).execute().use { resp ->
            if (!resp.isSuccessful && resp.code != 404) throw Exception("Drive HTTP ${resp.code}")
        }
    }

    private suspend fun downloadToFile(id: String, dest: File, onProgress: ((Double) -> Unit)? = null) {
        val token = GoogleAuth.validAccessToken()
        val req = Request.Builder()
            .url("https://www.googleapis.com/drive/v3/files/$id?alt=media")
            .header("Authorization", "Bearer $token")
            .get()
            .build()
        bigClient.newCall(req).execute().use { resp ->
            if (!resp.isSuccessful) throw Exception("Drive HTTP ${resp.code}")
            val body = resp.body ?: throw Exception("Boş yanıt")
            val total = body.contentLength()
            body.byteStream().use { input ->
                FileOutputStream(dest).use { out ->
                    if (onProgress == null || total <= 0) input.copyTo(out) else copyCounted(input, out, total, onProgress)
                }
            }
        }
    }

    private fun copyCounted(input: java.io.InputStream, out: java.io.OutputStream, total: Long, onProgress: (Double) -> Unit) {
        val buf = ByteArray(64 * 1024)
        var done = 0L
        while (true) {
            val n = input.read(buf)
            if (n < 0) break
            out.write(buf, 0, n)
            done += n
            onProgress(done.toDouble() / total)
        }
    }

    /** Diskten akıtılan ve gönderilen oranı bildiren istek gövdesi. */
    private fun countedBody(file: File, mime: String, onProgress: (Double) -> Unit) = object : okhttp3.RequestBody() {
        override fun contentType() = mime.toMediaType()
        override fun contentLength() = file.length()
        override fun writeTo(sink: okio.BufferedSink) {
            file.inputStream().use { copyCounted(it, sink.outputStream(), maxOf(1L, file.length()), onProgress) }
        }
    }

    /** Devam ettirilebilir (resumable) yükleme; dosya diskten akıtılır. */
    private suspend fun uploadFile(name: String, existingID: String?, file: File, mime: String, onProgress: ((Double) -> Unit)? = null) {
        val token = GoogleAuth.validAccessToken()
        val startReq = if (existingID != null) {
            Request.Builder()
                .url("https://www.googleapis.com/upload/drive/v3/files/$existingID?uploadType=resumable")
                .patch("{}".toRequestBody("application/json; charset=UTF-8".toMediaType()))
        } else {
            val meta = """{"name":"$name","parents":["appDataFolder"]}"""
            Request.Builder()
                .url("https://www.googleapis.com/upload/drive/v3/files?uploadType=resumable")
                .post(meta.toRequestBody("application/json; charset=UTF-8".toMediaType()))
        }.header("Authorization", "Bearer $token")
            .header("X-Upload-Content-Type", mime)
            .build()
        val location = httpClient.newCall(startReq).execute().use { resp ->
            if (!resp.isSuccessful) throw Exception("Drive HTTP ${resp.code}")
            resp.header("Location") ?: throw Exception("Yükleme adresi alınamadı")
        }
        val put = Request.Builder()
            .url(location)
            .put(if (onProgress == null) file.asRequestBody(mime.toMediaType()) else countedBody(file, mime, onProgress))
            .build()
        bigClient.newCall(put).execute().use { resp ->
            if (!resp.isSuccessful) throw Exception("Drive HTTP ${resp.code}")
        }
    }

    private suspend inline fun <reified T> fetch(
        name: String,
        files: Map<String, String>
    ): Pair<T?, String?> {
        val id = files[name] ?: return null to null
        val raw = download(id)
        val parsed = runCatching { json.decodeFromString<T>(raw) }.getOrNull()
        return parsed to raw
    }

    private suspend inline fun <reified T> push(
        value: T,
        name: String,
        files: Map<String, String>,
        remoteRaw: String?
    ) {
        val payload = json.encodeToString(value)
        if (payload == remoteRaw) return
        if (remoteRaw != null) {
            val same = runCatching {
                json.parseToJsonElement(payload) == json.parseToJsonElement(remoteRaw)
            }.getOrDefault(false)
            if (same) return
        }
        upload(name, files[name], payload)
    }

    @Serializable
    private data class FileList(val files: List<DriveFile> = emptyList(), val nextPageToken: String? = null)

    @Serializable
    private data class DriveFile(val id: String, val name: String)

    private suspend fun listFiles(): Map<String, String> {
        val out = mutableMapOf<String, String>()
        var pageToken: String? = null
        do {
            val token = GoogleAuth.validAccessToken()
            val url = "https://www.googleapis.com/drive/v3/files?spaces=appDataFolder" +
                "&fields=nextPageToken,files(id,name)&orderBy=modifiedTime%20desc&pageSize=1000" +
                (pageToken?.let { "&pageToken=" + java.net.URLEncoder.encode(it, "UTF-8") } ?: "")
            val req = Request.Builder()
                .url(url)
                .header("Authorization", "Bearer $token")
                .get()
                .build()
            httpClient.newCall(req).execute().use { resp ->
                if (!resp.isSuccessful) throw Exception("Drive HTTP ${resp.code}")
                val list = json.decodeFromString<FileList>(resp.body?.string().orEmpty())
                for (f in list.files) {
                    if (!out.containsKey(f.name)) out[f.name] = f.id
                }
                pageToken = list.nextPageToken
            }
        } while (pageToken != null)
        return out
    }

    private suspend fun download(id: String): String {
        val token = GoogleAuth.validAccessToken()
        val url = "https://www.googleapis.com/drive/v3/files/$id?alt=media"
        val req = Request.Builder()
            .url(url)
            .header("Authorization", "Bearer $token")
            .get()
            .build()
        httpClient.newCall(req).execute().use { resp ->
            if (!resp.isSuccessful) throw Exception("Drive HTTP ${resp.code}")
            return resp.body?.string().orEmpty()
        }
    }

    private suspend fun upload(name: String, existingID: String?, payload: String) {
        val token = GoogleAuth.validAccessToken()
        if (existingID != null) {
            val url = "https://www.googleapis.com/upload/drive/v3/files/$existingID?uploadType=media"
            val req = Request.Builder()
                .url(url)
                .header("Authorization", "Bearer $token")
                .patch(payload.toRequestBody("application/json; charset=utf-8".toMediaType()))
                .build()
            httpClient.newCall(req).execute().use { resp ->
                if (!resp.isSuccessful) throw Exception("Drive HTTP ${resp.code}")
            }
        } else {
            val boundary = "sync-${UUID.randomUUID()}"
            val meta = """{"name":"$name","parents":["appDataFolder"]}"""
            val bodyStr = buildString {
                append("--$boundary\r\n")
                append("Content-Type: application/json; charset=UTF-8\r\n\r\n")
                append("$meta\r\n")
                append("--$boundary\r\n")
                append("Content-Type: application/json\r\n\r\n")
                append(payload)
                append("\r\n--$boundary--")
            }
            val url = "https://www.googleapis.com/upload/drive/v3/files?uploadType=multipart"
            val req = Request.Builder()
                .url(url)
                .header("Authorization", "Bearer $token")
                .post(bodyStr.toRequestBody("multipart/related; boundary=$boundary".toMediaType()))
                .build()
            httpClient.newCall(req).execute().use { resp ->
                if (!resp.isSuccessful) throw Exception("Drive HTTP ${resp.code}")
            }
        }
    }
}
