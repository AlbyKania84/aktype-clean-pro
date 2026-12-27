package id.abukania.aktype_clean_pro

import android.annotation.SuppressLint
import android.app.Activity
import android.content.Context
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.Path
import android.graphics.Typeface
import android.graphics.drawable.Drawable
import android.graphics.drawable.GradientDrawable
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.view.Gravity
import android.view.HapticFeedbackConstants
import android.view.KeyEvent
import android.view.MotionEvent
import android.view.View
import android.view.WindowInsets
import android.view.WindowInsetsController
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.TextView
import android.window.OnBackInvokedCallback
import android.window.OnBackInvokedDispatcher
import kotlin.concurrent.thread
import kotlin.math.ceil
import kotlin.math.hypot

/** Sembilan titik. Garisnya hanya terlihat selama digambar. */
@SuppressLint("ViewConstructor")
class PatternView(context: Context, private val shade: Shade, private val onDrawn: (List<Int>) -> Unit) : View(context) {
    private val density = resources.displayMetrics.density
    private val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply { strokeCap = Paint.Cap.ROUND }
    private var pattern = emptyList<Int>()
    private var fingerX = 0f
    private var fingerY = 0f
    private var drawing = false

    init {
        contentDescription = "Tempat menggambar pola"
    }

    private fun x(dot: Int) = width * (dot % 3 * 2 + 1) / 6f
    private fun y(dot: Int) = height * (dot / 3 * 2 + 1) / 6f

    override fun onMeasure(widthSpec: Int, heightSpec: Int) {
        val screen = resources.displayMetrics
        val side = minOf(MeasureSpec.getSize(widthSpec).toFloat(), 320 * density, screen.heightPixels * 0.55f).toInt()
        setMeasuredDimension(side, side)
    }

    override fun onDraw(canvas: Canvas) {
        paint.color = shade.cyan
        paint.style = Paint.Style.STROKE
        paint.strokeWidth = 5 * density
        val path = Path()
        pattern.forEachIndexed { i, dot -> if (i == 0) path.moveTo(x(dot), y(dot)) else path.lineTo(x(dot), y(dot)) }
        if (drawing && pattern.isNotEmpty()) path.lineTo(fingerX, fingerY)
        canvas.drawPath(path, paint)
        paint.style = Paint.Style.FILL
        for (dot in 0..8) {
            val on = dot in pattern
            paint.color = if (on) shade.cyan else if (isEnabled) shade.soft else shade.idle
            canvas.drawCircle(x(dot), y(dot), (if (on) 11 else 7) * density, paint)
        }
    }

    @SuppressLint("ClickableViewAccessibility") // Polanya digambar, bukan diketuk.
    override fun onTouchEvent(event: MotionEvent): Boolean {
        if (!isEnabled) return true
        when (event.actionMasked) {
            MotionEvent.ACTION_DOWN -> {
                parent.requestDisallowInterceptTouchEvent(true)
                pattern = emptyList()
                drawing = true
                touch(event.x, event.y)
            }
            MotionEvent.ACTION_MOVE -> if (drawing) {
                for (i in 0 until event.historySize) touch(event.getHistoricalX(i), event.getHistoricalY(i))
                touch(event.x, event.y)
            }
            MotionEvent.ACTION_UP -> if (drawing) {
                val done = pattern
                clear()
                if (done.isNotEmpty()) onDrawn(done)
            }
            MotionEvent.ACTION_CANCEL -> clear()
        }
        return true
    }

    private fun touch(atX: Float, atY: Float) {
        fingerX = atX
        fingerY = atY
        val dot = (0..8).firstOrNull { hypot(x(it) - atX, y(it) - atY) < width / 8f }
        if (dot != null && dot !in pattern) {
            pattern = LockRules.add(pattern, dot)
            performHapticFeedback(HapticFeedbackConstants.VIRTUAL_KEY)
        }
        invalidate()
    }

    fun clear() {
        pattern = emptyList()
        drawing = false
        invalidate()
    }
}

/** Isi layar kunci. Dipakai sebagai lapisan di atas aplikasi dan sebagai layar biasa. */
@SuppressLint("ViewConstructor")
class LockPanel(
    context: Context,
    private val locks: Locks,
    private val creating: Boolean,
    title: String,
    icon: Drawable?,
    private val onOpen: () -> Unit,
    private val onLeave: () -> Unit,
    onFingerprint: (() -> Unit)? = null,
    /** Tulisan tombol dan tindakannya bila polanya lupa. */
    forgot: Pair<String, () -> Unit>? = null,
) : ScrollView(context) {
    private val density = resources.displayMetrics.density
    private val main = Handler(Looper.getMainLooper())
    private val shade = Appearance(context).shade
    private val message = label("", 15f, shade.soft)
    private val dots = PatternView(context, shade, ::drawn)
    private var first: List<Int>? = null
    private var busy = false
    private var back: Any? = null

    init {
        setBackgroundColor(shade.ink)
        isFillViewport = true
        isFocusableInTouchMode = true
        val column = LinearLayout(context).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER_HORIZONTAL or Gravity.CENTER_VERTICAL
            val side = (24 * density).toInt()
            setPadding(side, side, side, side)
        }
        icon?.let {
            val size = (56 * density).toInt()
            column.addView(ImageView(context).apply { setImageDrawable(it) }, LinearLayout.LayoutParams(size, size))
        }
        column.addView(label(title, 22f, shade.text, heading = true))
        column.addView(message)
        column.addView(dots, spaced(16))
        onFingerprint?.let { column.addView(button("Sidik jari", shade.cyan, it), spaced(16)) }
        forgot?.let { (text, act) -> column.addView(button(text, shade.soft) { act(); noticeRefusal() }, spaced(8)) }
        column.addView(button(if (creating) "Batal" else "Keluar", shade.soft, ::leave), spaced(8))
        addView(column)
        say(if (creating) "Gambar pola baru, minimal 4 titik" else "Gambar pola Anda")
        if (!creating) countDown()
        setOnApplyWindowInsetsListener { _, insets ->
            val bars = insets.getInsets(WindowInsets.Type.systemBars() or WindowInsets.Type.displayCutout())
            setPadding(bars.left, bars.top, bars.right, bars.bottom)
            insets
        }
    }

    private fun label(text: String, size: Float, color: Int, heading: Boolean = false) = TextView(context).apply {
        this.text = text
        textSize = size
        setTextColor(color)
        gravity = Gravity.CENTER
        typeface = font(context, heading)
        setPadding(0, (8 * density).toInt(), 0, 0)
        if (heading) isAccessibilityHeading = true else accessibilityLiveRegion = ACCESSIBILITY_LIVE_REGION_POLITE
    }

    private fun button(text: String, color: Int, act: () -> Unit) = TextView(context).apply {
        this.text = text
        textSize = 16f
        setTextColor(color)
        gravity = Gravity.CENTER
        typeface = font(context, false)
        minHeight = (48 * density).toInt()
        val side = (22 * density).toInt()
        setPadding(side, (10 * density).toInt(), side, (10 * density).toInt())
        background = GradientDrawable().apply {
            cornerRadius = 14 * density
            setStroke((1.4f * density).toInt().coerceAtLeast(1), if (color == shade.cyan) color else shade.edge)
        }
        isClickable = true
        isFocusable = true
        setOnClickListener { act() }
    }

    private fun spaced(top: Int) = LinearLayout.LayoutParams(
        LinearLayout.LayoutParams.WRAP_CONTENT, LinearLayout.LayoutParams.WRAP_CONTENT,
    ).apply { topMargin = (top * density).toInt() }

    private fun leave() {
        onLeave()
        noticeRefusal()
    }

    /** MIUI bisa diam-diam menolak membuka layar dari lapisan, tanpa memberi tahu aplikasi. */
    private fun noticeRefusal() {
        if (context is Activity) return
        main.postDelayed({
            if (isAttachedToWindow) say("Bila tidak terbuka, tekan tombol Home atau geser ke Home dari bawah layar.")
        }, 1500)
    }

    fun say(text: String, wrong: Boolean = false) {
        message.text = text
        message.setTextColor(if (wrong) shade.orange else shade.soft)
    }

    private fun drawn(pattern: List<Int>) {
        if (busy) return
        if (creating) return create(pattern)
        busy = true
        dots.isEnabled = false
        // Hash-nya sengaja lambat, jadi tidak dihitung di jalur tampilan.
        thread {
            val result = locks.vault.check(pattern)
            main.post {
                busy = false
                dots.isEnabled = true
                when (result) {
                    LockCheck.OPEN -> onOpen()
                    LockCheck.WRONG -> say("Pola salah", wrong = true)
                    LockCheck.WAIT -> countDown()
                    LockCheck.BROKEN -> say("Polanya tidak bisa diperiksa. Ganti lewat Lupa pola di Aktype Clean Pro.", wrong = true)
                }
            }
        }
    }

    private fun create(pattern: List<Int>) {
        val before = first
        when {
            !LockRules.valid(pattern) -> say("Terlalu pendek. Hubungkan minimal 4 titik.", wrong = true)
            before == null -> {
                first = pattern
                say("Gambar sekali lagi")
            }
            before != pattern -> {
                first = null
                say("Tidak sama. Gambar pola baru dari awal.", wrong = true)
            }
            else -> {
                busy = true
                dots.isEnabled = false
                thread {
                    val problem = runCatching { locks.setPattern(pattern) }.exceptionOrNull()
                    main.post {
                        busy = false
                        dots.isEnabled = true
                        first = null
                        if (problem == null) onOpen() else say("HP ini menolak menyimpan polanya: ${problem.javaClass.simpleName}", wrong = true)
                    }
                }
            }
        }
    }

    private val tick = Runnable { countDown() }

    private fun countDown() {
        main.removeCallbacks(tick)
        val left = locks.vault.waitMs()
        dots.isEnabled = left == 0L
        dots.invalidate()
        if (left > 0) {
            val seconds = ceil(left / 1000.0).toLong()
            say("Terlalu banyak salah. Coba lagi dalam ${if (seconds >= 60) "${(seconds + 59) / 60} menit" else "$seconds detik"}.", wrong = true)
            main.postDelayed(tick, 1000)
        } else if (message.text.startsWith("Terlalu banyak")) {
            say("Gambar pola Anda")
        }
    }

    override fun dispatchKeyEvent(event: KeyEvent): Boolean {
        if (event.keyCode != KeyEvent.KEYCODE_BACK) return super.dispatchKeyEvent(event)
        if (event.action == KeyEvent.ACTION_UP) leave()
        return true
    }

    override fun onAttachedToWindow() {
        super.onAttachedToWindow()
        val dark = WindowInsetsController.APPEARANCE_LIGHT_STATUS_BARS or WindowInsetsController.APPEARANCE_LIGHT_NAVIGATION_BARS
        windowInsetsController?.setSystemBarsAppearance(if (shade.light) dark else 0, dark)
        requestFocus()
        if (!creating) countDown()
        if (Build.VERSION.SDK_INT >= 33) {
            val leave = OnBackInvokedCallback { leave() }
            findOnBackInvokedDispatcher()?.registerOnBackInvokedCallback(OnBackInvokedDispatcher.PRIORITY_DEFAULT, leave)
            back = leave
        }
    }

    override fun onDetachedFromWindow() {
        main.removeCallbacks(tick)
        if (Build.VERSION.SDK_INT >= 33) {
            (back as OnBackInvokedCallback?)?.let { findOnBackInvokedDispatcher()?.unregisterOnBackInvokedCallback(it) }
        }
        super.onDetachedFromWindow()
    }

    private companion object {
        fun font(context: Context, heading: Boolean): Typeface = runCatching {
            Typeface.createFromAsset(context.assets, "flutter_assets/assets/fonts/${if (heading) "Oxanium" else "Manrope"}.ttf")
        }.getOrDefault(Typeface.DEFAULT)
    }
}
