package id.abukania.aktype_clean_pro

import android.app.KeyguardManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.ServiceInfo
import android.graphics.PixelFormat
import android.hardware.display.DisplayManager
import android.os.Build
import android.os.IBinder
import android.os.PowerManager
import android.os.SystemClock
import android.view.Display
import android.view.WindowManager
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.cancel
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

/** Melihat aplikasi di depan selama layar menyala, lalu menutup yang dikunci. */
class LockService : Service() {
    private val locks by lazy { Locks.of(this) }
    private val scope = CoroutineScope(Dispatchers.Main.immediate)
    private var watching: Job? = null
    private var following: Job? = null
    private var guarded = emptySet<String>()

    private val windowContext by lazy {
        createDisplayContext(getSystemService(DisplayManager::class.java).getDisplay(Display.DEFAULT_DISPLAY))
            .createWindowContext(WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY, null)
    }
    private val windows by lazy { windowContext.getSystemService(WindowManager::class.java) }
    private var cover: LockPanel? = null
    private var covered: String? = null
    private var asked: String? = null

    private val screen = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) {
            if (intent.action == Intent.ACTION_SCREEN_OFF) {
                locks.session.screenOff(SystemClock.elapsedRealtime())
                asked = null
                watching?.cancel()
                watching = null
            } else {
                watch()
            }
        }
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        registerReceiver(screen, IntentFilter(Intent.ACTION_SCREEN_OFF).apply {
            addAction(Intent.ACTION_SCREEN_ON)
            addAction(Intent.ACTION_USER_PRESENT)
        })
        running = true
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val shown = runCatching {
            if (Build.VERSION.SDK_INT >= 34) {
                startForeground(ID, notice(), ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE)
            } else {
                startForeground(ID, notice())
            }
        }.isSuccess
        if (!shown) {
            // Android menolak dari latar belakang. Layar Kunci menampilkan bahwa kuncinya tidak berjalan.
            stopSelf()
            return START_NOT_STICKY
        }
        if (following == null) following = scope.launch {
            locks.changes.collect {
                guarded = withContext(Dispatchers.IO) { locks.guarded() }
                if (guarded.isEmpty()) stopSelf() else if (watching == null) watch()
            }
        }
        return START_STICKY
    }

    private fun watch() {
        if (guarded.isEmpty() || !getSystemService(PowerManager::class.java).isInteractive) return
        watching?.cancel()
        watching = scope.launch {
            val keyguard = getSystemService(KeyguardManager::class.java)
            // Peran seperti peluncur bisa berganti sejak layar terakhir menyala.
            guarded = withContext(Dispatchers.IO) { locks.guarded() }
            val watcher = locks.Watcher()
            var front = emptySet<String>()
            while (true) {
                // Bacaan yang gagal tidak berarti aplikasinya ditinggalkan.
                front = withContext(Dispatchers.IO) { runCatching { watcher.front() }.getOrDefault(front) }
                // Di atas layar kunci HP hanya ada panggilan dan alarm.
                val target = if (keyguard.isKeyguardLocked) null else
                    locks.session.target(front, guarded, SystemClock.elapsedRealtime())
                if (target == null) uncover() else cover(target)
                delay(EVERY_MS)
            }
        }
    }

    private fun cover(name: String) {
        if (locks.shownFor == name) return hide()
        if (covered != name || cover == null) {
            hide()
            val withFingerprint = locks.useFingerprint && locks.fingerprintReady
            val panel = LockScreens.panel(
                windowContext, locks, name,
                open = {
                    locks.session.open(name)
                    uncover()
                },
                leave = { LockScreens.home(this) },
                fingerprint = { openScreen(name) }.takeIf { withFingerprint },
            )
            val params = WindowManager.LayoutParams(
                WindowManager.LayoutParams.MATCH_PARENT, WindowManager.LayoutParams.MATCH_PARENT,
                WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY,
                WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN or WindowManager.LayoutParams.FLAG_LAYOUT_NO_LIMITS,
                PixelFormat.OPAQUE,
            ).apply {
                fitInsetsTypes = 0
                layoutInDisplayCutoutMode = WindowManager.LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_ALWAYS
                title = "Kunci aplikasi"
            }
            if (runCatching { windows.addView(panel, params) }.isSuccess) {
                cover = panel
                covered = name
            }
        }
        // Sekali per kunjungan. Bila HP menolak membukanya, polanya tetap bisa digambar di lapisan.
        if (asked != name) {
            asked = name
            if (locks.useFingerprint && locks.fingerprintReady) openScreen(name)
        }
    }

    private fun openScreen(name: String) {
        runCatching { startActivity(LockOverActivity.over(this, name)) }
    }

    private fun hide() {
        cover?.let { runCatching { windows.removeView(it) } }
        cover = null
        covered = null
    }

    private fun uncover() {
        hide()
        asked = null
    }

    private fun notice(): Notification {
        val manager = getSystemService(NotificationManager::class.java)
        manager.createNotificationChannel(NotificationChannel(CHANNEL, "Kunci aplikasi", NotificationManager.IMPORTANCE_LOW))
        val open = PendingIntent.getActivity(
            this, 3,
            Intent(this, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP),
            PendingIntent.FLAG_IMMUTABLE,
        )
        return Notification.Builder(this, CHANNEL)
            .setSmallIcon(R.drawable.ic_notification)
            .setContentTitle("Kunci aplikasi menyala")
            .setContentIntent(open)
            .setOngoing(true)
            .build()
    }

    override fun onDestroy() {
        running = false
        unregisterReceiver(screen)
        scope.cancel()
        uncover()
        super.onDestroy()
    }

    companion object {
        private const val CHANNEL = "kunci_aplikasi"
        private const val ID = 44
        private const val EVERY_MS = 300L

        @Volatile var running = false
            private set

        /** Salah bila Android menolak menjalankannya. */
        fun startIfNeeded(context: Context): Boolean {
            val locks = Locks.of(context)
            if (!locks.enabled || locks.chosen.isEmpty()) return true
            return runCatching { context.startForegroundService(Intent(context, LockService::class.java)) }.isSuccess
        }
    }
}

/** Menyalakan kunci lagi setelah HP dinyalakan atau aplikasi ini diperbarui. */
class LockStarter : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action == Intent.ACTION_BOOT_COMPLETED || intent.action == Intent.ACTION_MY_PACKAGE_REPLACED) {
            LockService.startIfNeeded(context)
        }
    }
}
