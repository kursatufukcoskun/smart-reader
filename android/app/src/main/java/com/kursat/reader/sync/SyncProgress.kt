package com.kursat.reader.sync

/**
 * Senkronun ilerlemesi. Önce küçük veri dosyaları (vurgu, kelime, konum…), sonra kitap dosyaları aktarılır;
 * yüzde her aşama için ayrı hesaplanır.
 */
data class SyncProgress(val label: String, /** 0..1 */ val fraction: Double) {
    val percent: Int get() = (fraction.coerceIn(0.0, 1.0) * 100).toInt()
    val text: String get() = "$label %$percent"

    companion object {
        /** Veri aşaması: [done] / [total] dosya. Bitene kadar %100 gösterilmez. */
        fun data(done: Int, total: Int) =
            SyncProgress("Senkronlanıyor", if (total <= 0) 0.0 else (done.toDouble() / total).coerceIn(0.0, 0.99))

        /** Kitap aşaması: [index] (0'dan) sıradaki dosya, [part] o dosyanın aktarılan oranı. */
        fun books(index: Int, total: Int, part: Double): SyncProgress {
            val n = maxOf(1, total)
            return SyncProgress(
                "Kitaplar yükleniyor (${(index + 1).coerceIn(1, n)}/$n)",
                ((index + part.coerceIn(0.0, 1.0)) / n).coerceIn(0.0, 1.0)
            )
        }
    }
}
