package id.abukania.aktype_clean_pro

/** Untuk pengganti proses shell di tes yang tidak menyentuh Mode Gaming. */
internal abstract class NoGames : ShellOperations {
    override fun closeApps(user: Int, packages: List<String>) = emptyList<String>()
    override fun setGameMode(user: Int, packageName: String, scale: Int) = ""
    override fun resetGameMode(user: Int, packageName: String, previousConfig: String?, previousMode: Int) = ""
    override fun gameModeState(user: Int, packageName: String) = ""
    override fun setBatterySaver(on: Boolean) = ""
    override fun frameTimes(packageName: String) = emptyList<String>()
    override fun runningApps() = emptyList<String>()
    override fun learnedCapacity() = emptyList<String>()
    override fun networkRules() = emptyList<String>()
    override fun setNetwork(user: Int, packageName: String, uid: Int, mode: Int) = ""
    override fun startStates(user: Int, apps: List<String>) = emptyList<String>()
    override fun setStart(user: Int, packageName: String, uid: Int, maker: Boolean, allowed: Boolean) = ""
    override fun setAppEnabled(user: Int, packageName: String, uid: Int, enabled: Boolean) = ""
    override fun stopApp(user: Int, packageName: String, uid: Int) = ""
    override fun systemLoad() = emptyList<String>()
    override fun standby(user: Int, packageName: String) = 0
    override fun setStandby(user: Int, packageName: String, uid: Int, bucket: Int) = ""
}
