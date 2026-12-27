package id.abukania.aktype_clean_pro

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.content.res.Configuration
import android.graphics.drawable.Icon
import android.os.Build
import android.os.IBinder

/** Menjaga sesi tetap hidup selama main. Alurnya ada di [GameSession]. */
class GameService : Service() {
    private val gaming by lazy { Gaming.of(this) }
    private val overlay by lazy { FpsOverlay(this, gaming.store::fpsLook, gaming.store::dragFps) }
    private var listening: AutoCloseable? = null
    private var shown: GamePhase? = null

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == ACTION_END) gaming.end()
        val notification = notice(gaming.status)
        if (Build.VERSION.SDK_INT >= 34) {
            startForeground(ID, notification, ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE)
        } else {
            startForeground(ID, notification)
        }
        if (listening == null) listening = gaming.listen(::onStatus)
        return START_NOT_STICKY
    }

    private fun onStatus(status: GameStatus) {
        if (status.phase == GamePhase.IDLE) {
            // Pada panggilan pertama sesinya mungkin belum sempat mulai.
            if (gaming.active && shown == null) return
            status.report?.let(::present)
            stopForeground(STOP_FOREGROUND_REMOVE)
            stopSelf()
            return
        }
        if (status.phase != shown) getSystemService(NotificationManager::class.java).notify(ID, notice(status))
        shown = status.phase
        val game = status.packageName
        // FPS kosong bisa berarti pengguna sedang keluar dari game.
        if (status.phase == GamePhase.PLAYING && game != null && gaming.inFront && gaming.showsOverlay(game)) {
            overlay.show(status.fps, gaming.battery().tenthsCelsius)
        } else {
            overlay.hide()
        }
    }

    /** Hasilnya langsung tampil bila boleh. Notifikasinya tetap ada karena sebagian HP menolak membukanya. */
    private fun present(packageName: String) {
        val view = gaming.resultView()
        if (view == ResultView.IN_APP) return
        val manager = getSystemService(NotificationManager::class.java)
        manager.createNotificationChannel(
            NotificationChannel(RESULTS, "Hasil main", NotificationManager.IMPORTANCE_DEFAULT),
        )
        manager.notify(
            RESULT_ID,
            Notification.Builder(this, RESULTS)
                .setSmallIcon(R.drawable.ic_notification)
                .setContentTitle("Hasil main ${gaming.label(packageName)}")
                .setContentText("Ketuk untuk melihat FPS, suhu, dan baterai terpakai.")
                .setContentIntent(openApp())
                .setAutoCancel(true)
                .build(),
        )
        if (view == ResultView.OPEN) runCatching { startActivity(appIntent()) }
    }

    private fun appIntent() = Intent(this, MainActivity::class.java)
        .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)

    private fun openApp() = PendingIntent.getActivity(this, 1, appIntent(), PendingIntent.FLAG_IMMUTABLE)

    private fun notice(status: GameStatus): Notification {
        val manager = getSystemService(NotificationManager::class.java)
        manager.createNotificationChannel(
            NotificationChannel(CHANNEL, "Mode Gaming", NotificationManager.IMPORTANCE_LOW),
        )
        val end = PendingIntent.getService(
            this, 2, Intent(this, GameService::class.java).setAction(ACTION_END), PendingIntent.FLAG_IMMUTABLE,
        )
        val text = when {
            status.phase == GamePhase.RESTORING -> "Mengembalikan setelan HP"
            status.phase != GamePhase.PLAYING && status.phase != GamePhase.READY -> "Menyiapkan HP"
            status.phase == GamePhase.PLAYING -> "Ketuk setelah selesai main untuk melihat hasilnya."
            else -> "Siap dimainkan"
        }
        return Notification.Builder(this, CHANNEL)
            .setSmallIcon(R.drawable.ic_notification)
            .setContentTitle(status.packageName?.let(gaming::label) ?: "Mode Gaming")
            .setContentText(text)
            .setContentIntent(openApp())
            .setOngoing(true)
            .addAction(
                Notification.Action.Builder(Icon.createWithResource(this, R.drawable.ic_notification), "Selesai main", end).build(),
            )
            .build()
    }

    override fun onConfigurationChanged(newConfig: Configuration) {
        super.onConfigurationChanged(newConfig)
        overlay.place()
    }

    override fun onDestroy() {
        listening?.close()
        overlay.hide()
        super.onDestroy()
    }

    companion object {
        private const val ACTION_END = "selesai"
        private const val CHANNEL = "mode_gaming"
        private const val RESULTS = "hasil_main"
        private const val ID = 42
        private const val RESULT_ID = 43

        fun clearResult(context: Context) =
            context.getSystemService(NotificationManager::class.java).cancel(RESULT_ID)
    }
}
