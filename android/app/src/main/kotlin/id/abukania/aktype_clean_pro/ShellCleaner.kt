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
    override fun setGameMode(user: Int, packageName: String, scale: Int) = work.setGameMode(user, packageName, scale)
    override fun resetGameMode(user: Int, packageName: String, previousConfig: String?, previousMode: Int) =
        work.resetGameMode(user, packageName, previousConfig, previousMode)
    override fun gameModeState(user: Int, packageName: String) = work.gameModeState(user, packageName)
    override fun setBatterySaver(on: Boolean) = work.setBatterySaver(on)
    override fun frameTimes(packageName: String): Array<String> = work.frameTimes(packageName).toTypedArray()
    override fun runningApps(): Array<String> = work.runningApps().toTypedArray()
    override fun learnedCapacity(): Array<String> = work.learnedCapacity().toTypedArray()
    override fun networkRules(): Array<String> = work.networkRules().toTypedArray()
    override fun setNetwork(user: Int, packageName: String, uid: Int, mode: Int): String =
        work.setNetwork(user, packageName, uid, mode)
    override fun setStart(user: Int, packageName: String, uid: Int, maker: Boolean, allowed: Boolean): String =
        work.setStart(user, packageName, uid, maker, allowed)
    override fun setAppEnabled(user: Int, packageName: String, uid: Int, enabled: Boolean): String =
        work.setAppEnabled(user, packageName, uid, enabled)
    override fun stopApp(user: Int, packageName: String, uid: Int): String = work.stopApp(user, packageName, uid)
    override fun systemLoad(): Array<String> = work.systemLoad().toTypedArray()
    override fun standby(user: Int, packageName: String): Int = work.standby(user, packageName)
    override fun setStandby(user: Int, packageName: String, uid: Int, bucket: Int): String =
        work.setStandby(user, packageName, uid, bucket)
    override fun startStates(user: Int, apps: Array<String>): Array<String> =
        work.startStates(user, apps.toList()).toTypedArray()

    override fun closeApps(user: Int, packages: Array<String>): Array<String> =
        work.closeApps(user, packages.toList()).toTypedArray()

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
    override fun setGameMode(user: Int, packageName: String, scale: Int): String =
        service.setGameMode(user, packageName, scale)
    override fun resetGameMode(user: Int, packageName: String, previousConfig: String?, previousMode: Int): String =
        service.resetGameMode(user, packageName, previousConfig, previousMode)
    override fun gameModeState(user: Int, packageName: String): String = service.gameModeState(user, packageName)
    override fun setBatterySaver(on: Boolean): String = service.setBatterySaver(on)
    override fun frameTimes(packageName: String) = service.frameTimes(packageName).toList()
    override fun runningApps() = service.runningApps().toList()
    override fun learnedCapacity() = service.learnedCapacity().toList()
    override fun networkRules() = service.networkRules().toList()
    override fun setNetwork(user: Int, packageName: String, uid: Int, mode: Int): String =
        service.setNetwork(user, packageName, uid, mode)
    override fun setStart(user: Int, packageName: String, uid: Int, maker: Boolean, allowed: Boolean): String =
        service.setStart(user, packageName, uid, maker, allowed)
    override fun setAppEnabled(user: Int, packageName: String, uid: Int, enabled: Boolean): String =
        service.setAppEnabled(user, packageName, uid, enabled)
    override fun stopApp(user: Int, packageName: String, uid: Int): String = service.stopApp(user, packageName, uid)
    override fun systemLoad() = service.systemLoad().toList()
    override fun standby(user: Int, packageName: String): Int = service.standby(user, packageName)
    override fun setStandby(user: Int, packageName: String, uid: Int, bucket: Int): String =
        service.setStandby(user, packageName, uid, bucket)
    override fun startStates(user: Int, apps: List<String>) = service.startStates(user, apps.toTypedArray()).toList()

    override fun closeApps(user: Int, packages: List<String>) =
        service.closeApps(user, packages.toTypedArray()).toList()

    override fun listOrphans(knownPackages: List<String>) =
        service.listOrphans(knownPackages.toTypedArray()).toList()

    override fun listCacheFolders(packages: List<String>) =
        service.listCacheFolders(packages.toTypedArray()).toList()
}
