package id.abukania.aktype_clean_pro

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.RemoteInput
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.graphics.drawable.Icon
import android.os.Build
import android.os.IBinder
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

/**
 * Menunggu dialog kode Debugging nirkabel terbuka, lalu menerima kodenya lewat balasan
 * notifikasi. Dialog itu tertutup bila pengguna pindah ke aplikasi lain.
 */
class PairingService : Service() {
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    private var search: Job? = null
    private var port = 0
    private var busy = false

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            ACTION_START -> begin()
            ACTION_CODE -> submit(RemoteInput.getResultsFromIntent(intent)?.getCharSequence(KEY_CODE)?.toString().orEmpty())
            else -> stopSelf()
        }
        return START_NOT_STICKY
    }

    private fun begin() {
        val waiting = notice("Menunggu kode penyandingan", "Buka Debugging nirkabel, lalu ketuk Sandingkan perangkat dengan kode.")
        if (Build.VERSION.SDK_INT >= 34) {
            startForeground(ID, waiting, ServiceInfo.FOREGROUND_SERVICE_TYPE_SHORT_SERVICE)
        } else {
            startForeground(ID, waiting)
        }
        search?.cancel()
        search = scope.launch {
            launch {
                delay(LIMIT_MS)
                finish("Penyandingan dihentikan", "Kode belum dimasukkan. Mulai lagi dari layar Izin.")
            }
            AdbFinder(this@PairingService).ports(AdbFinder.PAIRING).collect { found ->
                port = found
                if (!busy) askCode("Masukkan kode 6 angka", "Ketuk Masukkan kode, lalu tulis angka yang tampil di dialog.")
            }
        }
    }

    private fun submit(code: String) {
        if (busy) return
        busy = true
        show(notice("Menyandingkan…", "Tunggu sebentar."))
        scope.launch {
            val paths = Paths.of(this@PairingService)
            val problem = paths.pair(port, code.trim())
            busy = false
            if (problem != null) {
                askCode("Penyandingan gagal", problem)
                return@launch
            }
            val connection = runCatching { paths.adb.connect(mayEnable = false) }.exceptionOrNull()
            finish(
                "Tersanding",
                if (connection == null) "ADB bawaan siap dipakai. Kembali ke Aktype Clean Pro."
                else "Buka Aktype Clean Pro, lalu tekan Uji sambungan.",
            )
        }
    }

    /** Batas waktu Android untuk layanan singkat. */
    override fun onTimeout(startId: Int) {
        finish("Penyandingan dihentikan", "Waktu habis. Mulai lagi dari layar Izin.")
    }

    private fun askCode(title: String, text: String) {
        val input = RemoteInput.Builder(KEY_CODE).setLabel("Kode 6 angka").build()
        val intent = PendingIntent.getService(
            this, 1, Intent(this, PairingService::class.java).setAction(ACTION_CODE),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_MUTABLE, // Balasan ditulis ke intent ini.
        )
        val reply = Notification.Action.Builder(Icon.createWithResource(this, R.drawable.ic_notification), "Masukkan kode", intent)
            .addRemoteInput(input)
            .build()
        show(builder(title, text).setOngoing(true).addAction(reply).build())
    }

    private fun finish(title: String, text: String) {
        stopForeground(STOP_FOREGROUND_REMOVE)
        show(builder(title, text).setAutoCancel(true).build())
        stopSelf()
    }

    private fun notice(title: String, text: String) = builder(title, text).setOngoing(true).build()

    private fun builder(title: String, text: String): Notification.Builder {
        manager.createNotificationChannel(
            NotificationChannel(CHANNEL, "Penyandingan ADB", NotificationManager.IMPORTANCE_HIGH),
        )
        val open = PendingIntent.getActivity(
            this, 2,
            Intent(this, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP),
            PendingIntent.FLAG_IMMUTABLE,
        )
        return Notification.Builder(this, CHANNEL)
            .setSmallIcon(R.drawable.ic_notification)
            .setContentTitle(title)
            .setContentText(text)
            .setStyle(Notification.BigTextStyle().bigText(text))
            .setContentIntent(open)
            .setOnlyAlertOnce(false)
    }

    private fun show(notification: Notification) = manager.notify(ID, notification)

    private val manager get() = getSystemService(NotificationManager::class.java)

    override fun onDestroy() {
        scope.cancel()
        super.onDestroy()
    }

    companion object {
        private const val ACTION_START = "mulai"
        private const val ACTION_CODE = "kode"
        private const val KEY_CODE = "kode"
        private const val CHANNEL = "penyandingan"
        private const val ID = 41
        private const val LIMIT_MS = 170_000L

        fun start(context: Context): Intent =
            Intent(context, PairingService::class.java).setAction(ACTION_START)
    }
}
