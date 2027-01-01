package id.abukania.aktype_clean_pro

import android.Manifest
import android.app.NotificationManager
import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.SystemClock
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import java.io.IOException
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.launch
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

class MainActivity : FlutterActivity(), CleanerHostApi {
    @Volatile private var progressSink: CleanerApiPigeonEventSink<WorkProgress>? = null
    private val paths by lazy { Paths.of(applicationContext) }
    private val shizuku get() = paths.shizuku
    private var notificationAnswer: CompletableDeferred<Boolean>? = null
    private val engine by lazy {
        CleanerEngine(applicationContext, paths.access, safety) { progressSink?.success(it) }
    }
    private val safety by lazy { Safety.of(applicationContext) }
    private val trashBin = TrashBin(this) { safety.remover }
    @Volatile private var analyzeSink: CleanerApiPigeonEventSink<AnalyzeProgress>? = null
    @Volatile private var deleteSink: CleanerApiPigeonEventSink<DeleteProgress>? = null
    private val analyzer by lazy {
        StorageAnalyzer(
            applicationContext, volumes, trashBin, safety, { engine.hasUsageAccess }, { engine.hasAllFiles },
            onDeleted = { deleteSink?.success(it) },
        ) { analyzeSink?.success(it) }
    }
    private val duplicates by lazy {
        DuplicateCleaner(analyzer, volumes, trashBin, safety) { analyzeSink?.success(it) }
    }
    private val appManager by lazy {
        AppManager(applicationContext, paths, safety, { engine.hasUsageAccess }) { analyzeSink?.success(it) }
    }
    private val control by lazy { AppControl(applicationContext, paths) { appManager.guard() } }
    @Volatile private var volumeSink: CleanerApiPigeonEventSink<Boolean>? = null
    private val volumes by lazy { Volumes(applicationContext) { volumeSink?.success(true) } }
    private val outside = OutsideOpener(this) { volumes.list() }
    private val device by lazy { DeviceInfo(applicationContext, paths) }
    private val gaming by lazy { Gaming.of(applicationContext) }
    private val charging by lazy { Charging.of(applicationContext) }
    private val preferences by lazy { getSharedPreferences("aktype", Context.MODE_PRIVATE) }

    private val appearance by lazy { Appearance(this) }

    private var terminalSink: CleanerApiPigeonEventSink<TerminalOutput>? = null
    private val terminalStore by lazy { TerminalPreferences(applicationContext) }
    private val terminalScope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)
    private val terminal by lazy {
        Terminal(paths.terminalRoute, terminalStore, terminalScope, refusal = {
            when {
                !gaming.visible -> "Perintah hanya bisa dimulai dari layar Terminal"
                terminalLocked -> "Buka kuncinya dulu"
                else -> null
            }
        }) { terminalSink?.success(it) }
    }
    private val terminalLocked get() = terminalStore.protect && !locks.mayChange

    override suspend fun openTerminal(): TerminalInfo {
        terminal.open()
        return TerminalInfo(
            path = terminal.path,
            root = terminal.root,
            locked = terminalLocked,
            hasPattern = locks.vault.hasPattern,
            protected = terminalStore.protect && locks.vault.hasPattern,
            noticeSeen = terminalStore.noticeSeen,
            textSize = terminalStore.textSize.toLong(),
            xiaomi = locks.isXiaomi,
            history = if (terminalLocked) emptyList() else terminalStore.history,
        )
    }

    override fun closeTerminal() {
        terminal.close()
    }

    override suspend fun checkTerminal(text: String): TerminalCheck = when (val input = TerminalRules.prepare(text)) {
        is TerminalInput.Explained -> TerminalCheck(text, input.reason, emptyList(), null)
        is TerminalInput.Ready -> withContext(Dispatchers.IO) {
            val effects = TerminalRules.effects(
                input.command, terminal.path == ShellPath.ADB, appManager::label, appManager::danger,
            )
            TerminalCheck(input.command, null, effects.risks, effects.danger)
        }
    }

    private val animations = listOf("window_animation_scale", "transition_animation_scale", "animator_duration_scale")

    override suspend fun runTerminal(run: Long, text: String, confirmed: Boolean): TerminalStart {
        val before = TerminalRules.animationToRemember(text, animations.map { Settings.Global.getString(contentResolver, it) })
        return terminal.run(run, text, confirmed).also {
            if (it.problem == null && before != null) terminalStore.animation = before
        }
    }

    override fun terminalAnimation(): List<String> = terminalStore.animation

    override fun stopTerminal() = terminal.stop()

    override fun acceptTerminalNotice() {
        terminalStore.noticeSeen = true
    }

    override fun clearTerminalHistory() {
        if (!terminalLocked) terminalStore.history = emptyList()
    }

    override fun setTerminalTextSize(size: Long) {
        terminalStore.textSize = size.toInt()
    }

    override fun setTerminalProtected(protected: Boolean): String? = when {
        !locks.vault.hasPattern -> "Buat pola dulu di Izin aplikasi, tab Kunci"
        !locks.mayChange -> "Buka kuncinya dulu"
        else -> null.also { terminalStore.protect = protected }
    }

    override fun shareText(text: String) = startActivity(
        Intent.createChooser(Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, text), null),
    )

    override fun terminalOutput(sink: CleanerApiPigeonEventSink<TerminalOutput>): AutoCloseable {
        terminalSink = sink
        return AutoCloseable { if (terminalSink === sink) terminalSink = null }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        appearance.applyTo(this)
    }

    override fun look(): Look = appearance.look

    override fun saveLook(look: Look) {
        appearance.look = look
        appearance.applyTo(this)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        CleanerHostApi.setUp(flutterEngine.dartExecutor.binaryMessenger, this)
        volumes.watch()
        gaming.recoverAtStart()
        LockService.startIfNeeded(this)
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        volumes.stopWatching()
        CleanerHostApi.setUp(flutterEngine.dartExecutor.binaryMessenger, null)
        super.cleanUpFlutterEngine(flutterEngine)
    }

    override suspend fun permissions(): PermissionStatus {
        shizuku.awaitFirstBinder()
        return PermissionStatus(
            usageAccess = engine.hasUsageAccess,
            allFiles = engine.hasAllFiles,
            shizukuInstalled = shizuku.isInstalled,
            shizukuRunning = shizuku.isRunning,
            shizukuGranted = shizuku.isGranted,
            choice = paths.choice,
            shellReady = paths.access.isConfigured,
            adbPaired = paths.memory.paired,
            autoConnect = paths.memory.autoConnect && paths.adbDoor.canToggle,
            wifiConnected = paths.adbDoor.wifiConnected,
            wirelessDebugging = paths.adbDoor.wirelessDebugging,
            rootDetected = paths.root.isDetected,
            rootApproved = paths.root.isConfigured,
            isXiaomi = Build.MANUFACTURER.equals("Xiaomi", ignoreCase = true),
            activePath = paths.access.active,
        )
    }

    override fun appVersion(): String =
        packageManager.getPackageInfo(packageName, 0).let { "${it.versionName} (${it.longVersionCode})" }

    override fun openUsageAccess() =
        openFirst(Intent(Settings.ACTION_USAGE_ACCESS_SETTINGS, ownUri), Intent(Settings.ACTION_USAGE_ACCESS_SETTINGS))

    override fun openAllFilesAccess() = openFirst(
        Intent(Settings.ACTION_MANAGE_APP_ALL_FILES_ACCESS_PERMISSION, ownUri),
        Intent(Settings.ACTION_MANAGE_ALL_FILES_ACCESS_PERMISSION),
    )

    override fun openShizuku() {
        packageManager.getLaunchIntentForPackage(ShizukuGateway.MANAGER_PACKAGE)?.let(::startActivity)
    }

    override fun openAppInfo(packageName: String) = openFirst(
        Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.fromParts("package", packageName, null)),
    )

    override suspend fun requestShizuku(): Boolean = shizuku.requestPermission()

    override fun isReviewApproved() = preferences.getBoolean(KEY_REVIEWED, false)

    override fun setReviewApproved() {
        preferences.edit().putBoolean(KEY_REVIEWED, true).apply()
    }

    override fun isWelcomeSeen() = safety.welcomeSeen

    override fun setWelcomeSeen() {
        safety.welcomeSeen = true
    }

    override fun cleanMode(): CleanMode = safety.gate.mode

    override fun setCleanMode(mode: CleanMode, understood: Boolean): String? = safety.gate.change(mode, understood)

    override suspend fun history(): HistoryList = withContext(Dispatchers.IO) { safety.history.list() }

    override suspend fun historyEntry(id: Long): HistoryEntry? =
        withContext(Dispatchers.IO) { safety.history.entry(id) }

    override suspend fun clearHistory(): String? = withContext(Dispatchers.IO) {
        safety.gate.whenIdle { if (safety.history.clear()) null else "Sebagian catatan tidak bisa dihapus" }
    }

    override suspend fun scan(startedByUser: Boolean): ScanResult = engine.scan(startedByUser)

    override fun setPathChoice(choice: PathChoice) {
        paths.choice = choice
    }

    override suspend fun testConnection(): ConnectionTest {
        val started = SystemClock.elapsedRealtime()
        fun result(problem: String?, user: String?) = ConnectionTest(
            problem = problem,
            path = if (problem == null) paths.access.active else null,
            isRoot = user == "0",
            durationMs = SystemClock.elapsedRealtime() - started,
        )
        return try {
            result(null, paths.access.use { it.identify() })
        } catch (e: IOException) {
            result(e.message ?: "Sambungan gagal", null)
        }
    }

    override suspend fun startPairing(): Boolean {
        if (!notificationsAllowed()) return false
        startForegroundService(PairingService.start(this))
        openWirelessDebugging()
        return true
    }

    private suspend fun notificationsAllowed(): Boolean {
        val manager = getSystemService(NotificationManager::class.java)
        if (Build.VERSION.SDK_INT >= 33 && !manager.areNotificationsEnabled()) {
            val answer = CompletableDeferred<Boolean>().also { notificationAnswer = it }
            requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), REQUEST_NOTIFICATIONS)
            answer.await()
        }
        return manager.areNotificationsEnabled()
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, results: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, results)
        if (requestCode == REQUEST_NOTIFICATIONS) notificationAnswer?.complete(true)
    }

    /** Membuka Opsi pengembang dengan baris Debugging nirkabel disorot bila didukung. */
    override fun openWirelessDebugging() {
        // Selama Opsi pengembang mati, halamannya langsung tertutup lagi tanpa penjelasan.
        if (Settings.Global.getInt(contentResolver, Settings.Global.DEVELOPMENT_SETTINGS_ENABLED, 0) == 0) {
            return openFirst(
                Intent(Settings.ACTION_DEVICE_INFO_SETTINGS).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
                Intent(Settings.ACTION_SETTINGS),
            )
        }
        val row = "toggle_adb_wireless"
        openFirst(
            Intent(Settings.ACTION_APPLICATION_DEVELOPMENT_SETTINGS)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK) // Tugas terpisah agar aplikasi ini mudah dibuka lagi.
                .putExtra(":settings:fragment_args_key", row)
                .putExtra(":settings:show_fragment_args", Bundle().apply { putString(":settings:fragment_args_key", row) }),
            Intent(Settings.ACTION_DEVICE_INFO_SETTINGS),
        )
    }

    override suspend fun pairManually(port: Long, code: String, connectPort: Long): String? =
        paths.pair(port.toInt(), code, connectPort.toInt())

    override suspend fun setAutoConnect(enabled: Boolean): String? {
        if (enabled) return paths.enableAutoConnect()
        paths.memory.autoConnect = false
        paths.adb.release()
        return null
    }

    override suspend fun setRootApproved(approved: Boolean): String? {
        if (approved) return paths.root.approve()
        paths.root.forget()
        return null
    }

    override fun onResume() {
        super.onResume()
        gaming.visible = true
        locks.appShown()
        GameService.clearResult(this)
    }

    override fun onStop() {
        gaming.visible = false
        locks.appHidden()
        super.onStop()
    }

    override fun onDestroy() {
        val release = isFinishing && !gaming.releaseWhenDone()
        val closed = terminal.close()
        terminalScope.launch {
            closed.join()
            if (release) paths.release()
        }
        super.onDestroy()
    }

    override suspend fun clean(request: CleanRequest): CleanResult = engine.clean(request)

    override suspend fun lastResult(): CleanResult? = engine.lastResult()

    override fun progress(sink: CleanerApiPigeonEventSink<WorkProgress>): AutoCloseable {
        progressSink = sink
        return AutoCloseable { if (progressSink === sink) progressSink = null }
    }

    override fun analyzeProgress(sink: CleanerApiPigeonEventSink<AnalyzeProgress>): AutoCloseable {
        analyzeSink = sink
        return AutoCloseable { if (analyzeSink === sink) analyzeSink = null }
    }

    override fun deleteProgress(sink: CleanerApiPigeonEventSink<DeleteProgress>): AutoCloseable {
        deleteSink = sink
        return AutoCloseable { if (deleteSink === sink) deleteSink = null }
    }

    override suspend fun appAccess(startedByUser: Boolean): AccessOverview = control.overview(startedByUser)

    override suspend fun setAppStart(packageName: String, allowed: Boolean): String? =
        shellAction { control.setStart(packageName, allowed) }

    override suspend fun setAppNetwork(packageName: String, mode: NetworkMode): String? =
        shellAction { control.setNetwork(packageName, mode) }

    override suspend fun reapplyNetwork(): String? = shellAction { control.reapply() }

    override suspend fun setAppHidden(packageName: String, hidden: Boolean): String? =
        shellAction { control.setHidden(packageName, hidden) }

    override suspend fun showAllHidden(): String? = shellAction { control.showAll() }

    override suspend fun openHiddenApp(packageName: String): String? =
        shellAction { control.openHidden(this, packageName) }

    override fun openStartPage(): Boolean = control.openStartPage(this)

    override suspend fun appLoads(startedByUser: Boolean): LoadOverview = control.loads(startedByUser)

    override suspend fun stopApp(packageName: String): StopReport = shellAction { control.stop(packageName, forGood = false) }

    override suspend fun stopForGood(packageName: String): StopReport =
        shellAction { control.stop(packageName, forGood = true) }

    override suspend fun allowRestart(packageName: String): String? = shellAction { control.allowRestart(packageName) }

    private val locks by lazy { Locks.of(this) }
    private var lockAnswer: CompletableDeferred<Boolean>? = null

    override suspend fun lockOverview(): LockOverview = withContext(Dispatchers.IO) {
        val open = locks.mayChange
        val roles = locks.roles()
        val chosen = locks.chosen
        val launcher = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER)
        val apps = if (!open) emptyList() else packageManager.queryIntentActivities(launcher, 0)
            .map { it.activityInfo.applicationInfo }.distinctBy { it.packageName }
            .map { app ->
                LockApp(
                    app.packageName, AppReading.label(packageManager, app), app.packageName in chosen,
                    LockRules.exempt(app.packageName, app.uid, roles),
                )
            }.sortedBy { it.label.lowercase() }
        LockOverview(
            enabled = locks.enabled,
            running = LockService.running,
            hasPattern = locks.vault.hasPattern,
            mayChange = open,
            phoneSecure = locks.phoneSecure,
            fingerprintReady = locks.fingerprintReady,
            useFingerprint = locks.useFingerprint,
            delay = locks.delay,
            steps = buildList {
                add(LockStep(LockNeed.USAGE, true, locks.usageAllowed))
                add(LockStep(LockNeed.OVERLAY, true, locks.overlayAllowed))
                add(LockStep(LockNeed.NOTIFICATIONS, false, locks.notifications))
                add(LockStep(LockNeed.BATTERY, false, locks.batteryFree))
                if (locks.isXiaomi) {
                    add(LockStep(LockNeed.POPUP, false, locks.makerAllows(MIUI_POPUP)))
                    add(LockStep(LockNeed.AUTOSTART, false, locks.makerAllows(PhoneShell.MAKER)))
                }
            },
            apps = apps,
        )
    }

    override suspend fun lockAsk(ask: LockAsk): Boolean {
        lockAnswer?.complete(false)
        val answer = CompletableDeferred<Boolean>().also { lockAnswer = it }
        @Suppress("DEPRECATION") // FlutterActivity bukan ComponentActivity.
        startActivityForResult(LockActivity.ask(this, ask), REQUEST_LOCK)
        return answer.await()
    }

    private fun lockChange(act: () -> String?): String? =
        if (locks.mayChange) act() else "Buka kuncinya dulu"

    override suspend fun setAppLocked(packageName: String, locked: Boolean): String? = withContext(Dispatchers.IO) {
        lockChange {
            if (locked) locks.exempt(packageName)?.let { return@lockChange it }
            locks.chosen = if (locked) locks.chosen + packageName else locks.chosen - packageName
            if (LockService.startIfNeeded(this@MainActivity)) null else "Android menolak menjalankan kuncinya"
        }
    }

    override fun setLockEnabled(enabled: Boolean): String? = lockChange {
        if (enabled) locks.missing()?.let { return@lockChange it }
        locks.enabled = enabled
        locks.session.closeAll()
        if (LockService.startIfNeeded(this)) null else "Android menolak menjalankan kuncinya"
    }

    override fun setLockOptions(useFingerprint: Boolean, delay: LockDelay): String? = lockChange {
        locks.useFingerprint = useFingerprint
        locks.delay = delay
        null
    }

    override fun removeLockPattern(): String? = lockChange {
        locks.enabled = false
        locks.vault.clear()
        null
    }

    override suspend fun openLockSetting(need: LockNeed) {
        when (need) {
            LockNeed.USAGE -> openUsageAccess()
            LockNeed.OVERLAY -> openOverlaySettings()
            LockNeed.NOTIFICATIONS -> if (!notificationsAllowed()) openFirst(
                Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).putExtra(Settings.EXTRA_APP_PACKAGE, packageName),
                Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, ownUri),
            )
            LockNeed.BATTERY -> openFirst(
                Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS),
                Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, ownUri),
            )
            LockNeed.POPUP -> openFirst(
                Intent("miui.intent.action.APP_PERM_EDITOR")
                    .setClassName("com.miui.securitycenter", "com.miui.permcenter.permissions.PermissionsEditorActivity")
                    .putExtra("extra_pkgname", packageName),
                Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, ownUri),
            )
            LockNeed.AUTOSTART -> if (!control.openStartPage(this)) {
                openFirst(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, ownUri))
            }
        }
    }

    override suspend fun deviceDetails(): DeviceDetails = withContext(Dispatchers.IO) { device.details() }

    override suspend fun cpuLive(): CpuLive = withContext(Dispatchers.IO) { device.cpu() }

    override fun memoryLive(): MemoryLive = device.memoryNow()

    override fun batteryLive(): BatteryLive = device.batteryNow()

    override fun displayLive(): DisplayLive = device.displayNow()

    override fun batteryHealth(): BatteryHealth = charging.health()

    override fun setDesignCapacity(milliAmpHours: Long?): BatteryHealth = charging.setDesign(milliAmpHours)

    override suspend fun startCharge(): String? {
        // Tanpa izin notifikasi pengukuran tetap jalan; Hentikan masih ada di aplikasi.
        notificationsAllowed()
        return charging.start(this)
    }

    override fun stopCharge() = charging.stop()

    override fun clearCharges(): BatteryHealth = charging.clear()

    override suspend fun learnedCapacity(startedByUser: Boolean): LearnedBattery? {
        if (!paths.access.isConfigured) return null
        val rows = try {
            paths.access.use(mayEnable = startedByUser) { it.learnedCapacity() }
        } catch (e: IOException) {
            if (startedByUser) throw FlutterError("jalur", e.message ?: "Sambungan gagal")
            return LearnedBattery(asleep = true)
        }
        val sizes = rows.associate { it.substringBefore('\t') to it.substringAfter('\t').toLongOrNull() }
        return if (sizes.isEmpty()) null else LearnedBattery(last = sizes["Last"], min = sizes["Min"], max = sizes["Max"], asleep = false)
    }

    override fun uptimeMs(): Long = SystemClock.elapsedRealtime()

    override fun sensors(sink: CleanerApiPigeonEventSink<SensorLive>): AutoCloseable = device.listen(sink::success)

    override fun volumeChanges(sink: CleanerApiPigeonEventSink<Boolean>): AutoCloseable {
        volumeSink = sink
        return AutoCloseable { if (volumeSink === sink) volumeSink = null }
    }

    override suspend fun volumes(): List<StorageVolumeInfo> = withContext(Dispatchers.IO) {
        volumes.list().mapNotNull { volume ->
            try {
                volumes.info(volume)
            } catch (_: VolumeGone) {
                null
            }
        }
    }

    override suspend fun analyzeStorage(root: String): StorageOverview? = analyzer.analyze(root)

    override fun cancelAnalysis() {
        duplicates.cancel()
        analyzer.cancel()
    }

    override suspend fun findDuplicates(fresh: Boolean): DuplicateResult? = duplicates.find(fresh)

    override suspend fun currentDuplicates(): DuplicateResult = duplicates.current()

    override suspend fun planDuplicates(paths: List<String>, emptied: List<String>): DuplicatePlan =
        duplicates.plan(paths, emptied)

    override suspend fun runDuplicates(planId: Long): DeleteReport = duplicates.run(planId)

    override suspend fun managedApps(): ManagedApps = try {
        appManager.apps()
    } catch (e: CancellationException) {
        throw e
    } catch (e: Exception) {
        val device = "Aktype Clean Pro ${BuildConfig.VERSION_NAME}, Android ${Build.VERSION.RELEASE}, ${Build.MODEL}"
        throw FlutterError(
            "daftar", "Daftar aplikasi tidak bisa dibaca dari Android", "$device\n${e.stackTraceToString().take(4000)}",
        )
    }

    override suspend fun appIcon(packageName: String): ByteArray? =
        withContext(Dispatchers.IO) { appManager.icon(packageName) }

    override suspend fun removeApps(packages: List<String>, consented: List<String>): AppActionReport =
        shellAction { appManager.remove(packages, consented) }

    override suspend fun restoreApps(packages: List<String>): AppActionReport =
        shellAction { appManager.restore(packages) }

    private suspend fun <T> shellAction(action: suspend () -> T): T = try {
        action()
    } catch (e: IOException) {
        throw FlutterError("jalur", e.message ?: "Sambungan gagal")
    }

    override suspend fun gameOverview(): GameOverview = withContext(Dispatchers.IO) { gaming.overview() }

    override suspend fun gameChoices(): List<GameApp> = withContext(Dispatchers.IO) { gaming.choices() }

    override fun setGame(packageName: String, selected: Boolean) = gaming.store.setGame(packageName, selected)

    override fun saveGameSettings(packageName: String, settings: GameSettings): GameSettings =
        gaming.store.save(packageName, settings)

    override suspend fun keptApps(): List<GameApp> = withContext(Dispatchers.IO) { gaming.keptApps() }

    override fun setKept(packageName: String, kept: Boolean) = gaming.store.setKept(packageName, kept)

    override suspend fun gameCheck(packageName: String): GameCheck = gaming.check(packageName)

    override suspend fun startGame(packageName: String, withMode: Boolean, resume: Boolean): String? {
        gaming.obstacle()?.let { return it }
        // Tanpa izin notifikasi sesi tetap jalan; Selesai main masih ada di aplikasi.
        notificationsAllowed()
        return gaming.start(this, packageName, withMode, resume)
    }

    override suspend fun finishedGame(): GameStatus? = gaming.finished()

    override fun openGame(): Boolean {
        val name = gaming.status.packageName ?: return false
        return try {
            startActivity(packageManager.getLaunchIntentForPackage(name) ?: return false)
            true
        } catch (_: ActivityNotFoundException) {
            false
        }
    }

    override fun endGame() = gaming.end()

    override suspend fun gameReports(packageName: String): GameReports = withContext(Dispatchers.IO) {
        GameReports(gaming.store.report(packageName, true), gaming.store.report(packageName, false))
    }

    override fun openOverlaySettings() = openFirst(
        Intent(Settings.ACTION_MANAGE_OVERLAY_PERMISSION, ownUri),
        Intent(Settings.ACTION_MANAGE_OVERLAY_PERMISSION),
        Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, ownUri),
    )

    override fun fpsLook(): FpsLook = gaming.store.fpsLook()

    override fun saveFpsLook(look: FpsLook): FpsLook = gaming.store.saveFpsLook(look)

    override fun resetFpsLook(): FpsLook = gaming.store.saveFpsLook(FpsRules.start())

    override fun fpsPreview(look: FpsLook, fps: Double, tenthsCelsius: Long): ByteArray =
        FpsPainter.preview(this, look, fps, tenthsCelsius)

    override suspend fun retryGameRestore(): String? = gaming.recover(mayEnable = true)

    override fun gameStatus(sink: CleanerApiPigeonEventSink<GameStatus>): AutoCloseable = gaming.listen(sink::success)

    override suspend fun preview(path: String, size: Long): ByteArray? =
        withContext(Dispatchers.IO) { outside.preview(path, size.toInt().coerceIn(64, 1024)) }

    override fun openFile(path: String): String? = outside.file(path)

    override fun openLink(address: String): Boolean = outside.link(address)

    override fun appUsage(): List<AppUsage> = analyzer.apps

    override suspend fun listFolder(path: String, category: StorageCategory?): List<StorageItem> =
        analyzer.list(path, category)

    override suspend fun largestFiles(root: String, limit: Long): List<StorageItem> =
        analyzer.largest(root, limit.toInt())

    override suspend fun planDelete(paths: List<String>, category: StorageCategory?): DeletePlan =
        analyzer.plan(paths, category)

    override suspend fun runDelete(planId: Long): DeleteReport = analyzer.delete(planId)

    @Deprecated("Activity bawaan Flutter belum memakai Activity Result API")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode == REQUEST_LOCK) {
            lockAnswer?.complete(resultCode == RESULT_OK)
            lockAnswer = null
        } else if (!trashBin.onResult(requestCode, resultCode)) {
            @Suppress("DEPRECATION")
            super.onActivityResult(requestCode, resultCode, data)
        }
    }

    private val ownUri: Uri get() = Uri.fromParts("package", packageName, null)

    /** Tidak semua pembuat HP mengenali halaman izin per aplikasi, jadi ada halaman cadangan. */
    private fun openFirst(vararg intents: Intent) {
        for (intent in intents) {
            try {
                startActivity(intent)
                return
            } catch (_: ActivityNotFoundException) {
                continue
            } catch (_: SecurityException) {
                continue
            } catch (_: SecurityException) {
                continue // Ada halaman setelan pembuat HP yang tertutup untuk aplikasi lain.
            }
        }
    }

    private companion object {
        const val KEY_REVIEWED = "review_approved"
        const val REQUEST_NOTIFICATIONS = 4108
        const val REQUEST_LOCK = 4109

        /** Izin "tampilkan jendela pop-up saat berjalan di latar belakang" di MIUI. */
        const val MIUI_POPUP = 10021
    }
}
