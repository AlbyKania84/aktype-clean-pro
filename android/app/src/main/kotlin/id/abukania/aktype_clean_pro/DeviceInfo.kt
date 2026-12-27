package id.abukania.aktype_clean_pro

import android.app.ActivityManager
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.res.Resources
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import android.hardware.camera2.CameraCharacteristics
import android.hardware.camera2.CameraManager
import android.hardware.display.DisplayManager
import android.opengl.EGL14
import android.opengl.EGLConfig
import android.opengl.GLES20
import android.os.BatteryManager
import android.os.Build
import android.os.PowerManager
import android.os.SystemClock
import android.provider.Settings
import android.util.DisplayMetrics
import android.view.Display
import java.io.File
import java.io.IOException
import java.util.concurrent.TimeUnit

/** Pembaca Info HP. Hanya membaca, tanpa hak shell, jadi berlaku di kedua mode. */
class DeviceInfo(private val context: Context, private val paths: Paths) {
    private val cpu = CpuFiles()
    private val activity = context.getSystemService(ActivityManager::class.java)
    private val power = context.getSystemService(PowerManager::class.java)
    private val battery = context.getSystemService(BatteryManager::class.java)
    private val sensorManager = context.getSystemService(SensorManager::class.java)
    private val display: Display
        get() = context.getSystemService(DisplayManager::class.java).getDisplay(Display.DEFAULT_DISPLAY)

    fun details(): DeviceDetails {
        val types = CpuReading.coreTypes(textOf(File("/proc/cpuinfo")).orEmpty())
        val limits = cpu.maxKhz()
        val code = chipCode()
        val chip = CpuReading.chip(code)
        val graphics = runCatching(::graphics).getOrNull()
        val metrics = DisplayMetrics().also {
            @Suppress("DEPRECATION") // Satu-satunya sumber kerapatan fisik.
            display.getRealMetrics(it)
        }
        val mode = display.mode
        val rates = display.supportedModes
            .filter { it.physicalWidth == mode.physicalWidth && it.physicalHeight == mode.physicalHeight }
            .map { it.refreshRate.toDouble() }
        return DeviceDetails(
            maker = Build.MANUFACTURER,
            model = Build.MODEL,
            marketName = property("ro.product.marketname"),
            chipCode = code,
            chipMaker = if (Build.VERSION.SDK_INT >= 31) known(Build.SOC_MANUFACTURER) else null,
            chipName = chip?.name,
            chipNm = chip?.processNm,
            abi = Build.SUPPORTED_ABIS.firstOrNull().orEmpty(),
            cores = cpu.indexes.mapIndexed { i, index -> CpuCoreInfo(index.toLong(), limits[i], types[index]) },
            gpuName = graphics?.first,
            glVersion = graphics?.second,
            advertisedRam = if (Build.VERSION.SDK_INT >= 34) memory().advertisedMem.takeIf { it > 0 } else null,
            widthPx = mode.physicalWidth.toLong(),
            heightPx = mode.physicalHeight.toLong(),
            densityPpi = metrics.xdpi.toDouble().takeIf { it in 80.0..1200.0 },
            inches = ScreenReading.inches(metrics.widthPixels, metrics.heightPixels, metrics.xdpi, metrics.ydpi),
            refreshRates = rates.distinctBy { Math.round(it) }.sorted(),
            cameras = runCatching(::cameras).getOrNull(),
            batteryCapacityMah = BatteryReading.capacity(designCapacity()),
            accelerometer = has(Sensor.TYPE_ACCELEROMETER),
            gyroscope = has(Sensor.TYPE_GYROSCOPE),
            compass = has(Sensor.TYPE_MAGNETIC_FIELD),
            light = has(Sensor.TYPE_LIGHT),
            androidVersion = Build.VERSION.RELEASE,
            skin = SystemReading.skin(property("ro.miui.ui.version.name"), property("ro.mi.os.version.name")),
            securityPatch = Build.VERSION.SECURITY_PATCH,
            route = paths.access.active ?: paths.access.configured,
            rootDetected = paths.root.isDetected,
        )
    }

    fun cpu(): CpuLive = CpuLive(
        khz = cpu.currentKhz(),
        thermalStatus = power.currentThermalStatus.toLong(),
        gpuLoad = gpuNodes.firstNotNullOfOrNull { node -> textOf(File(node))?.let(CpuReading::percent) },
    )

    fun memoryNow(): MemoryLive {
        val info = memory()
        val swap = MemoryReading.swap(textOf(File("/proc/meminfo")).orEmpty())
        return MemoryLive(info.totalMem, info.availMem, info.threshold, swap?.first, swap?.second)
    }

    fun batteryNow(): BatteryLive {
        val state = batteryState(context)
        fun number(key: String) = state?.getIntExtra(key, -1)?.takeIf { it > 0 }?.toLong()
        val status = state?.getIntExtra(BatteryManager.EXTRA_STATUS, -1)
        val charging = status == BatteryManager.BATTERY_STATUS_CHARGING
        val plugged = (state?.getIntExtra(BatteryManager.EXTRA_PLUGGED, 0) ?: 0) != 0
        return BatteryLive(
            percent = batteryPercent(state),
            tenthsCelsius = batteryTenths(state),
            milliVolts = number(BatteryManager.EXTRA_VOLTAGE),
            milliAmps = BatteryReading.milliAmps(
                battery.getIntProperty(BatteryManager.BATTERY_PROPERTY_CURRENT_NOW), charging || status == BatteryManager.BATTERY_STATUS_FULL,
            ),
            charging = charging,
            plugged = plugged,
            health = (state?.getIntExtra(BatteryManager.EXTRA_HEALTH, 0) ?: 0).toLong(),
            technology = state?.getStringExtra(BatteryManager.EXTRA_TECHNOLOGY)?.ifBlank { null },
            cycles = if (Build.VERSION.SDK_INT >= 34) number(BatteryManager.EXTRA_CYCLE_COUNT) else null,
        )
    }

    fun displayNow(): DisplayLive {
        val level = runCatching {
            Settings.System.getInt(context.contentResolver, Settings.System.SCREEN_BRIGHTNESS).toLong()
        }.getOrNull()
        val highest = systemInteger("config_screenBrightnessSettingMaximum")
        val sensible = level != null && highest != null && level in 0..highest
        return DisplayLive(
            display.refreshRate.toDouble(), level.takeIf { sensible }, highest.takeIf { sensible },
        )
    }

    /** Menyala sampai hasilnya ditutup. Dikirim paling sering dua kali sedetik. */
    fun listen(send: (SensorLive) -> Unit): AutoCloseable {
        var now = SensorLive()
        var sent = 0L
        val listener = object : SensorEventListener {
            override fun onSensorChanged(event: SensorEvent) {
                when (event.sensor.type) {
                    Sensor.TYPE_ACCELEROMETER -> now = now.copy(
                        x = event.values[0].toDouble(),
                        y = event.values[1].toDouble(),
                        z = event.values[2].toDouble(),
                    )
                    Sensor.TYPE_LIGHT -> now = now.copy(lux = event.values[0].toDouble())
                }
                val time = SystemClock.elapsedRealtime()
                if (time - sent < 500 && event.sensor.type != Sensor.TYPE_LIGHT) return
                sent = time
                send(now)
            }

            override fun onAccuracyChanged(sensor: Sensor, accuracy: Int) = Unit
        }
        for (type in listOf(Sensor.TYPE_ACCELEROMETER, Sensor.TYPE_LIGHT)) {
            sensorManager.getDefaultSensor(type)?.let {
                sensorManager.registerListener(listener, it, SensorManager.SENSOR_DELAY_UI)
            }
        }
        return AutoCloseable { sensorManager.unregisterListener(listener) }
    }

    private fun memory() = ActivityManager.MemoryInfo().also(activity::getMemoryInfo)

    private fun has(sensor: Int) = sensorManager.getDefaultSensor(sensor) != null

    private fun chipCode(): String {
        val model = if (Build.VERSION.SDK_INT >= 31) known(Build.SOC_MODEL) else null
        return model ?: Build.HARDWARE
    }

    private fun known(text: String) = text.takeIf { it.isNotBlank() && it != Build.UNKNOWN }

    /** Nama GPU dan versi OpenGL ES dari konteks sementara yang langsung dilepas. */
    private fun graphics(): Pair<String?, String?>? {
        val egl = EGL14.eglGetDisplay(EGL14.EGL_DEFAULT_DISPLAY)
        if (egl == EGL14.EGL_NO_DISPLAY || !EGL14.eglInitialize(egl, IntArray(1), 0, IntArray(1), 0)) return null
        val configs = arrayOfNulls<EGLConfig>(1)
        val wanted = intArrayOf(
            EGL14.EGL_SURFACE_TYPE, EGL14.EGL_PBUFFER_BIT,
            EGL14.EGL_RENDERABLE_TYPE, EGL14.EGL_OPENGL_ES2_BIT, EGL14.EGL_NONE,
        )
        if (!EGL14.eglChooseConfig(egl, wanted, 0, configs, 0, 1, IntArray(1), 0) || configs[0] == null) return null
        // Versi tertinggi yang tersedia menentukan tulisan GL_VERSION.
        val made = listOf(3, 2).firstNotNullOfOrNull { version ->
            EGL14.eglCreateContext(
                egl, configs[0], EGL14.EGL_NO_CONTEXT,
                intArrayOf(EGL14.EGL_CONTEXT_CLIENT_VERSION, version, EGL14.EGL_NONE), 0,
            ).takeIf { it != null && it != EGL14.EGL_NO_CONTEXT }
        } ?: return null
        val surface = EGL14.eglCreatePbufferSurface(
            egl, configs[0], intArrayOf(EGL14.EGL_WIDTH, 1, EGL14.EGL_HEIGHT, 1, EGL14.EGL_NONE), 0,
        )
        try {
            if (!EGL14.eglMakeCurrent(egl, surface, surface, made)) return null
            val version = GLES20.glGetString(GLES20.GL_VERSION)
            return GLES20.glGetString(GLES20.GL_RENDERER)?.ifBlank { null } to
                version?.let { glNumber.find(it)?.value }
        } finally {
            // Tampilan EGL dipakai bersama seluruh proses, jadi tidak dihentikan di sini.
            EGL14.eglMakeCurrent(egl, EGL14.EGL_NO_SURFACE, EGL14.EGL_NO_SURFACE, EGL14.EGL_NO_CONTEXT)
            EGL14.eglDestroySurface(egl, surface)
            EGL14.eglDestroyContext(egl, made)
        }
    }

    /** Dibaca dari keterangannya saja; kamera tidak pernah dibuka. */
    private fun cameras(): List<CameraInfo> {
        val manager = context.getSystemService(CameraManager::class.java)
        val listed = manager.cameraIdList.toList()
        val known = listed.associateWith(manager::getCameraCharacteristics)
        val behind = known.values.flatMap { it.physicalCameraIds }.toSet()
        return known.flatMap { (id, about) ->
            when {
                about.physicalCameraIds.isNotEmpty() ->
                    about.physicalCameraIds.sorted().map { known[it] ?: manager.getCameraCharacteristics(it) }
                id in behind -> emptyList() // Sudah dihitung sebagai lensa kamera gabungan.
                else -> listOf(about)
            }
        }.mapNotNull { about ->
            val facing = about[CameraCharacteristics.LENS_FACING]
            if (facing == CameraCharacteristics.LENS_FACING_EXTERNAL) return@mapNotNull null
            val sizes = listOfNotNull(
                about[CameraCharacteristics.SENSOR_INFO_PIXEL_ARRAY_SIZE],
                if (Build.VERSION.SDK_INT >= 31) {
                    about[CameraCharacteristics.SENSOR_INFO_PIXEL_ARRAY_SIZE_MAXIMUM_RESOLUTION]
                } else {
                    null
                },
            )
            val pixels = sizes.maxOfOrNull { it.width.toLong() * it.height } ?: return@mapNotNull null
            CameraInfo(facing == CameraCharacteristics.LENS_FACING_FRONT, pixels / 1e6)
        }
    }

    private fun designCapacity(): Double? = runCatching {
        val type = Class.forName("com.android.internal.os.PowerProfile")
        val profile = type.getConstructor(Context::class.java).newInstance(context)
        type.getMethod("getBatteryCapacity").invoke(profile) as? Double
    }.getOrNull()

    @Suppress("DiscouragedApi") // Batas ini tidak tersedia lewat API terbuka.
    private fun systemInteger(name: String): Long? = runCatching {
        val system = Resources.getSystem()
        system.getInteger(system.getIdentifier(name, "integer", "android")).toLong().takeIf { it > 0 }
    }.getOrNull()

    private fun property(name: String): String? = try {
        val process = ProcessBuilder("getprop", name).start()
        process.outputStream.close()
        val text = process.inputStream.bufferedReader().readText().trim()
        process.waitFor(2, TimeUnit.SECONDS)
        text.ifEmpty { null }
    } catch (_: IOException) {
        null
    }

    companion object {
        private val glNumber = Regex("\\d+\\.\\d+")
        private val gpuNodes = listOf(
            "/sys/class/kgsl/kgsl-3d0/gpu_busy_percentage",
            "/sys/kernel/ged/hal/gpu_utilization",
            "/sys/kernel/gpu/gpu_busy",
        )

        fun batteryState(context: Context): Intent? =
            context.registerReceiver(null, IntentFilter(Intent.ACTION_BATTERY_CHANGED))

        fun batteryPercent(state: Intent?): Long? {
            val level = state?.getIntExtra(BatteryManager.EXTRA_LEVEL, -1) ?: return null
            val scale = state.getIntExtra(BatteryManager.EXTRA_SCALE, -1)
            return if (level < 0 || scale <= 0) null else level * 100L / scale
        }

        fun batteryTenths(state: Intent?): Long? =
            state?.getIntExtra(BatteryManager.EXTRA_TEMPERATURE, Int.MIN_VALUE)?.takeIf { it > -400 }?.toLong()
    }
}
