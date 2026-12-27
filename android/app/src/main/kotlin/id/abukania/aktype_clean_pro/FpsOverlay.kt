package id.abukania.aktype_clean_pro

import android.annotation.SuppressLint
import android.content.Context
import android.content.res.Configuration
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.PixelFormat
import android.graphics.Rect
import android.graphics.Typeface
import android.hardware.display.DisplayManager
import android.hardware.input.InputManager
import android.os.Build
import android.view.Display
import android.view.Gravity
import android.view.MotionEvent
import android.view.View
import android.view.WindowInsets
import android.view.WindowManager
import java.io.ByteArrayOutputStream
import kotlin.math.ceil

/** Menggambar tulisannya. Dipakai tampilan di atas game dan contoh di pengaturan. */
class FpsPainter(context: Context, size: Long) {
    private val density = context.resources.displayMetrics.density
    private val sideways = 6 * density
    private val upright = 3 * density

    // Huruf besar diikuti sampai batas tertentu, supaya tidak menutupi game.
    private val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        typeface = Typeface.create(Typeface.DEFAULT, Typeface.BOLD)
        textSize = SIZES[size.toInt()] * density * context.resources.configuration.fontScale.coerceIn(1f, 1.3f)
        strokeJoin = Paint.Join.ROUND
        strokeWidth = textSize / 5
    }

    fun width(text: String) = ceil(paint.measureText(text) + 2 * sideways).toInt()
    val height = ceil(paint.descent() - paint.ascent() + 2 * upright).toInt()

    fun draw(canvas: Canvas, text: String) {
        val base = upright - paint.ascent()
        paint.style = Paint.Style.STROKE
        paint.color = OUTLINE
        canvas.drawText(text, sideways, base, paint)
        paint.style = Paint.Style.FILL
        paint.color = LETTERS
        canvas.drawText(text, sideways, base, paint)
    }

    companion object {
        private val SIZES = listOf(11f, 14f, 18f)
        private const val OUTLINE = 0xFF04060C.toInt()
        private const val LETTERS = 0xFFF3F7FF.toInt()

        fun preview(context: Context, look: FpsLook, fps: Double, tenthsCelsius: Long): ByteArray {
            val tidy = FpsRules.tidy(look)
            val painter = FpsPainter(context, tidy.size)
            val text = FpsRules.text(fps, tenthsCelsius, tidy.temperature)
            val bitmap = Bitmap.createBitmap(painter.width(text), painter.height, Bitmap.Config.ARGB_8888)
            val canvas = Canvas(bitmap)
            canvas.saveLayerAlpha(null, Math.round(FpsRules.alpha(tidy.opacity, touchLimit(context)) * 255))
            painter.draw(canvas, text)
            canvas.restore()
            return ByteArrayOutputStream().also { bitmap.compress(Bitmap.CompressFormat.PNG, 100, it) }.toByteArray()
        }

        /** Di atas batas ini Android 12 ke atas menahan sentuhan yang seharusnya sampai ke game. */
        fun touchLimit(context: Context): Float =
            if (Build.VERSION.SDK_INT < 31) 0.8f
            else context.getSystemService(InputManager::class.java).maximumObscuringOpacityForTouch
    }
}

/** Angka kecil di atas game. Bisa digeser, atau dikunci supaya semua sentuhan tembus. */
class FpsOverlay(service: Context, private val look: () -> FpsLook, private val onDragged: (Boolean, FpsPlace) -> Unit) {
    private val context = service.createDisplayContext(
        service.getSystemService(DisplayManager::class.java).getDisplay(Display.DEFAULT_DISPLAY),
    ).createWindowContext(WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY, null)
    private val windows = context.getSystemService(WindowManager::class.java)
    private var view: Label? = null

    fun show(fps: Double?, tenthsCelsius: Long?) {
        val shown = view ?: Label().also { view = it }
        val now = look()
        shown.apply(now, FpsRules.text(fps, tenthsCelsius, now.temperature))
        if (!shown.attach()) view = null
    }

    /** Layar diputar atau ukurannya berubah. */
    fun place() {
        view?.attach()
    }

    fun hide() {
        view?.let { runCatching { windows.removeView(it) } }
        view = null
    }

    private fun wide(bounds: Rect) = bounds.width() > bounds.height()

    private fun area(): Pair<FpsArea, Boolean> {
        val metrics = windows.currentWindowMetrics
        val bounds = metrics.bounds
        val bars = metrics.windowInsets.getInsets(WindowInsets.Type.systemBars() or WindowInsets.Type.displayCutout())
        val edge = (4 * context.resources.displayMetrics.density).toInt()
        return FpsArea(
            bounds.left + bars.left + edge, bounds.top + bars.top + edge / 2,
            bounds.right - bars.right - edge, bounds.bottom - bars.bottom - edge / 2,
        ) to wide(bounds)
    }

    private inner class Label : View(context) {
        private var painter = FpsPainter(context, 0)
        private var drawn: Pair<Long, Configuration>? = null
        private var text = ""
        private var current = look()
        private var dragging = false
        private var fromX = 0f
        private var fromY = 0f
        private var startX = 0
        private var startY = 0

        private val params = WindowManager.LayoutParams(
            0, 0, WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY, 0, PixelFormat.TRANSLUCENT,
        ).apply {
            gravity = Gravity.TOP or Gravity.LEFT
            fitInsetsTypes = 0
            layoutInDisplayCutoutMode = WindowManager.LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_ALWAYS
        }

        fun apply(next: FpsLook, words: String) {
            val setup = next.size to Configuration(context.resources.configuration)
            if (setup != drawn) {
                painter = FpsPainter(context, next.size)
                drawn = setup
            }
            current = next
            if (words != text) {
                text = words
                contentDescription = words
            }
            invalidate()
        }

        /** Memasang atau memindahkan. Salah bila izinnya baru saja dicabut. */
        fun attach(): Boolean {
            // Yang sedang dipegang tidak dipindah dari bawah jari.
            if (dragging && !current.locked) return true
            dragging = false
            params.width = painter.width(text)
            params.height = painter.height
            val (area, wide) = area()
            val (x, y) = FpsPlace.of(current, wide).pixels(area, params.width, params.height)
            params.x = x
            params.y = y
            params.alpha = FpsRules.alpha(current.opacity, FpsPainter.touchLimit(context))
            params.flags = WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or
                WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN or
                WindowManager.LayoutParams.FLAG_LAYOUT_NO_LIMITS or
                if (current.locked) WindowManager.LayoutParams.FLAG_NOT_TOUCHABLE else 0
            return try {
                if (isAttachedToWindow || parent != null) windows.updateViewLayout(this, params) else windows.addView(this, params)
                true
            } catch (_: RuntimeException) {
                false
            }
        }

        override fun onLayout(changed: Boolean, left: Int, top: Int, right: Int, bottom: Int) {
            // Geseran dari tepi layar tidak dibaca sebagai gerakan Kembali.
            systemGestureExclusionRects = if (current.locked) emptyList() else listOf(Rect(0, 0, width, height))
        }

        override fun onDraw(canvas: Canvas) = painter.draw(canvas, text)

        @SuppressLint("ClickableViewAccessibility") // Tidak ada yang bisa diketuk, hanya digeser.
        override fun onTouchEvent(event: MotionEvent): Boolean {
            when (event.actionMasked) {
                MotionEvent.ACTION_DOWN -> {
                    dragging = true
                    fromX = event.rawX
                    fromY = event.rawY
                    startX = params.x
                    startY = params.y
                }
                MotionEvent.ACTION_MOVE -> if (dragging) {
                    val at = FpsPlace.from(
                        startX + (event.rawX - fromX).toInt(), startY + (event.rawY - fromY).toInt(),
                        area().first, params.width, params.height,
                    )
                    val (x, y) = at.pixels(area().first, params.width, params.height)
                    params.x = x
                    params.y = y
                    runCatching { windows.updateViewLayout(this, params) }
                }
                MotionEvent.ACTION_UP, MotionEvent.ACTION_CANCEL -> if (dragging) {
                    dragging = false
                    if (params.x != startX || params.y != startY) {
                        val (area, wide) = area()
                        onDragged(wide, FpsPlace.from(params.x, params.y, area, params.width, params.height))
                        current = look()
                    }
                }
            }
            return true
        }
    }
}
