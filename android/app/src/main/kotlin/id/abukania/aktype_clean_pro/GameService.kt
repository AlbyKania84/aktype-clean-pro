package id.abukania.aktype_clean_pro

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.graphics.PixelFormat
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.graphics.drawable.Icon
import android.os.Build
import android.os.IBinder
import android.view.Gravity
import android.view.WindowManager
import android.widget.TextView
import java.util.Locale

/** Menjaga sesi tetap hidup selama main. Alurnya ada di [GameSession]. */
class GameService : Service() {
    private val gaming by lazy { Gaming.of(this) }
    private val overlay by lazy { GameOverlay(this) }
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

    private fun notice(status: GameStatus): Notification {
        val manager = getSystemService(NotificationManager::class.java)
        manager.createNotificationChannel(
            NotificationChannel(CHANNEL, "Mode Gaming", NotificationManager.IMPORTANCE_LOW),
        )
        val open = PendingIntent.getActivity(
            this, 1,
            Intent(this, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP),
            PendingIntent.FLAG_IMMUTABLE,
        )
        val end = PendingIntent.getService(
            this, 2, Intent(this, GameService::class.java).setAction(ACTION_END), PendingIntent.FLAG_IMMUTABLE,
        )
        val text = when {
            status.phase == GamePhase.RESTORING -> "Mengembalikan setelan HP"
            status.phase != GamePhase.PLAYING && status.phase != GamePhase.READY -> "Menyiapkan HP"
            status.withMode -> "Setelan HP kembali seperti semula setelah selesai."
            else -> "Mengukur tanpa mengubah setelan HP."
        }
        return Notification.Builder(this, CHANNEL)
            .setSmallIcon(R.drawable.ic_notification)
            .setContentTitle(status.packageName?.let(gaming::label) ?: "Mode Gaming")
            .setContentText(text)
            .setContentIntent(open)
            .setOngoing(true)
            .addAction(
                Notification.Action.Builder(Icon.createWithResource(this, R.drawable.ic_notification), "Selesai main", end).build(),
            )
            .build()
    }

    override fun onDestroy() {
        listening?.close()
        overlay.hide()
        super.onDestroy()
    }

    private companion object {
        const val ACTION_END = "selesai"
        const val CHANNEL = "mode_gaming"
        const val ID = 42
    }
}

/** Angka kecil di pojok layar. Tidak menerima sentuhan, dan selalu di bawah notifikasi. */
private class GameOverlay(private val context: Context) {
    private val windows = context.getSystemService(WindowManager::class.java)
    private var view: TextView? = null

    fun show(fps: Double?, tenthsCelsius: Long?) {
        val view = view ?: create()?.also { view = it } ?: return
        view.text = listOfNotNull(
            if (fps == null) "– FPS" else "${Math.round(fps)} FPS",
            tenthsCelsius?.let { String.format(Locale.ROOT, "%d °C", Math.round(it / 10.0)) },
        ).joinToString("   ")
    }

    private fun create(): TextView? {
        val density = context.resources.displayMetrics.density
        fun px(dp: Int) = (dp * density).toInt()
        val view = TextView(context).apply {
            setTextColor(0xFFF3F7FF.toInt())
            textSize = 15f
            typeface = Typeface.create(Typeface.DEFAULT, Typeface.BOLD)
            setPadding(px(12), px(6), px(12), px(6))
            background = GradientDrawable().apply {
                setColor(0xFF04060C.toInt())
                cornerRadius = px(10).toFloat()
            }
        }
        val place = WindowManager.LayoutParams(
            WindowManager.LayoutParams.WRAP_CONTENT, WindowManager.LayoutParams.WRAP_CONTENT,
            WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY,
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or WindowManager.LayoutParams.FLAG_NOT_TOUCHABLE,
            PixelFormat.TRANSLUCENT,
        ).apply {
            gravity = Gravity.TOP or Gravity.START
            x = px(24)
            y = px(20)
            // Di atas 0,8 Android memblokir sentuhan ke game di bawahnya.
            alpha = 0.8f
        }
        return try {
            windows.addView(view, place)
            view
        } catch (_: RuntimeException) {
            null // Izinnya baru saja dicabut.
        }
    }

    fun hide() {
        view?.let { runCatching { windows.removeView(it) } }
        view = null
    }
}
