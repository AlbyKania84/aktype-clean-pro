package id.abukania.aktype_clean_pro

/**
 * Menghitung hasil penghapusan untuk layar. Penghapusan tidak pernah menunggu layar: kabarnya
 * dikirim paling sering tiap [GAP_MS], dan tiap kabar memuat keadaan sejak awal.
 */
class DeleteTally(
    private val planId: Long,
    private val shown: Set<String>,
    private val now: () -> Long,
    private val emit: (DeleteProgress) -> Unit,
) {
    private var done = 0L
    private var bytes = 0L
    private var failures = 0L
    private val results = mutableListOf<FileResult>()
    private var lastSent: Long? = null

    fun gone(path: String, size: Long) {
        done++
        bytes += size
        add(path, null)
    }

    fun failed(path: String, reason: String) {
        failures++
        add(path, reason)
    }

    fun flush() {
        lastSent = now()
        emit(DeleteProgress(planId, done, bytes, failures, results.toList()))
    }

    private fun add(path: String, reason: String?) {
        if (path in shown) results += FileResult(path, reason)
        val last = lastSent
        if (last == null || now() - last >= GAP_MS) flush()
    }

    companion object {
        private const val GAP_MS = 60L
        private const val SHOWN = 12

        /** Sampah Android diproses lebih dulu, lalu yang permanen; masing-masing dari yang terbesar. */
        fun <T> order(files: List<T>, size: (T) -> Long, trashed: (T) -> Boolean): List<T> =
            files.sortedWith(compareByDescending<T> { trashed(it) }.thenByDescending { size(it) })

        /** Yang terbesar saja, menurut urutan [ordered]. */
        fun <T> shown(ordered: List<T>, size: (T) -> Long): List<T> {
            val largest = ordered.sortedByDescending(size).take(SHOWN).toSet()
            return ordered.filter { it in largest }
        }
    }
}
