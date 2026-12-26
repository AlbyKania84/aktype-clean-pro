package id.abukania.aktype_clean_pro

import androidx.annotation.Keep
import kotlin.system.exitProcess

/** Pintu masuk untuk Shizuku. Berjalan dengan identitas shell, bukan di proses aplikasi. */
@Keep
class ShellCleaner : IShellCleaner.Stub() {
    private val work = ShellWork()

    override fun destroy() {
        exitProcess(0)
    }

    override fun identify() = work.identify()
    override fun trimCaches() = work.trimCaches()
    override fun deleteOrphan(path: String) = work.deleteOrphan(path)
    override fun allowAutoConnect() = work.allowAutoConnect()
    override fun removeApp(user: Int, packageName: String) = work.removeApp(user, packageName)
    override fun restoreApp(user: Int, packageName: String) = work.restoreApp(user, packageName)

    override fun listOrphans(knownPackages: Array<String>): Array<String> =
        work.listOrphans(knownPackages.toList()).toTypedArray()

    override fun listCacheFolders(packages: Array<String>): Array<String> =
        work.listCacheFolders(packages.toList()).toTypedArray()
}

/** Sisi aplikasi dari layanan Shizuku. */
class ShizukuOperations(private val service: IShellCleaner) : ShellOperations {
    override fun identify(): String = service.identify()
    override fun trimCaches(): String = service.trimCaches()
    override fun deleteOrphan(path: String): String = service.deleteOrphan(path)
    override fun allowAutoConnect(): String = service.allowAutoConnect()
    override fun removeApp(user: Int, packageName: String): String = service.removeApp(user, packageName)
    override fun restoreApp(user: Int, packageName: String): String = service.restoreApp(user, packageName)

    override fun listOrphans(knownPackages: List<String>) =
        service.listOrphans(knownPackages.toTypedArray()).toList()

    override fun listCacheFolders(packages: List<String>) =
        service.listCacheFolders(packages.toTypedArray()).toList()
}
