package com.kursat.reader.model

import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch
import kotlinx.serialization.KSerializer
import kotlinx.serialization.builtins.ListSerializer
import kotlinx.serialization.builtins.MapSerializer
import kotlinx.serialization.builtins.serializer
import kotlinx.serialization.json.Json
import java.io.File
import java.time.Instant

/** Kayıt başına `updatedAt` + silme mezar taşı kuralıyla senkronlanan liste deposu (SYNC.md). */
abstract class SyncedListStore<T : Any>(
    private val name: String,
    private val serializer: KSerializer<T>,
    val idOf: (T) -> String,
    val stampOf: (T) -> Instant,
    private val withStamp: (T, String) -> T
) {
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    private val json = Json { ignoreUnknownKeys = true; encodeDefaults = true; explicitNulls = false }

    protected val _items = MutableStateFlow<List<T>>(emptyList())
    val items: StateFlow<List<T>> = _items.asStateFlow()

    var deleted: MutableMap<String, String> = mutableMapOf()
        private set

    private var saveJob: Job? = null
    private val file: File get() = File(Paths.base, "$name.json")
    private val deletedFile: File get() = File(Paths.base, "$name-deleted.json")

    protected fun load() {
        try {
            if (file.exists()) _items.value = json.decodeFromString(ListSerializer(serializer), file.readText(Charsets.UTF_8))
            if (deletedFile.exists()) {
                deleted = json.decodeFromString(MapSerializer(String.serializer(), String.serializer()), deletedFile.readText(Charsets.UTF_8))
                    .mapKeys { it.key.uppercase() }.toMutableMap()
            }
        } catch (_: Exception) {
        }
    }

    fun add(item: T) {
        _items.value = _items.value + withStamp(item, IsoDate.now())
        scheduleSave()
    }

    fun update(item: T) {
        val list = _items.value.toMutableList()
        val i = list.indexOfFirst { idOf(it).equals(idOf(item), ignoreCase = true) }
        if (i < 0) return
        list[i] = withStamp(item, IsoDate.now())
        _items.value = list
        scheduleSave()
    }

    fun delete(ids: List<String>) {
        val now = IsoDate.now()
        val up = ids.map { it.uppercase() }.toSet()
        for (id in up) deleted[id] = now
        _items.value = _items.value.filterNot { up.contains(idOf(it).uppercase()) }
        scheduleSave()
    }

    fun replaceFromSync(items: List<T>, deletedMap: Map<String, String>) {
        _items.value = items
        deleted = deletedMap.toMutableMap()
        save()
    }

    private fun scheduleSave() {
        saveJob?.cancel()
        saveJob = scope.launch {
            delay(400)
            save()
        }
    }

    fun save() {
        try {
            file.writeText(json.encodeToString(ListSerializer(serializer), _items.value), Charsets.UTF_8)
            deletedFile.writeText(json.encodeToString(MapSerializer(String.serializer(), String.serializer()), deleted), Charsets.UTF_8)
        } catch (_: Exception) {
        }
    }
}
