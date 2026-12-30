package dev.starlight.launcher

import android.graphics.Color
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.opengl.GLSurfaceView
import android.os.Bundle
import android.view.Gravity
import android.view.MotionEvent
import android.view.View
import android.view.WindowInsets
import android.view.WindowInsetsController
import android.widget.Button
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.TextView
import androidx.appcompat.app.AppCompatActivity
import java.util.Locale

class GameActivity : AppCompatActivity() {

    private lateinit var glView: GLSurfaceView
    private lateinit var renderer: StarlightRenderer
    private lateinit var hudText: TextView
    private val slotViews = ArrayList<TextView>(8)
    private var selectedSlot = 0
    private var lookSensitivity = 0.0045f

    private var lookPointerId = MotionEvent.INVALID_POINTER_ID
    private var lastLookX = 0f
    private var lastLookY = 0f

    private val slotNames = arrayOf("GRS", "DRT", "STN", "CBL", "PLK", "LOG", "SND", "LMP")
    private val slotColors = intArrayOf(
        Color.rgb(92, 184, 64),
        Color.rgb(135, 92, 56),
        Color.rgb(138, 143, 148),
        Color.rgb(112, 115, 120),
        Color.rgb(178, 140, 84),
        Color.rgb(102, 71, 41),
        Color.rgb(217, 204, 148),
        Color.rgb(250, 227, 133)
    )

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)

        val seed = intent.getLongExtra(EXTRA_SEED, 12111L)
        lookSensitivity = intent.getFloatExtra(EXTRA_SENSITIVITY, 0.0045f)

        val root = FrameLayout(this)

        hudText = TextView(this).apply {
            setTextColor(Color.WHITE)
            setShadowLayer(4f, 0f, 1f, Color.BLACK)
            textSize = 12f
            typeface = Typeface.MONOSPACE
            text = "Starlight booting Goose engine..."
            setPadding(dp(12), dp(8), dp(12), dp(8))
        }

        renderer = StarlightRenderer(seed) { fps, x, y, z, quads, info ->
            runOnUiThread {
                hudText.text = String.format(
                    Locale.US,
                    "%s\nFPS %d | Quads %d | XYZ %.1f / %.1f / %.1f",
                    info, fps, quads, x, y, z
                )
            }
        }

        glView = GLSurfaceView(this).apply {
            setEGLContextClientVersion(3)
            preserveEGLContextOnPause = true
            setRenderer(renderer)
            renderMode = GLSurfaceView.RENDERMODE_CONTINUOUSLY
            setOnTouchListener { _, event -> handleLookTouch(event) }
        }
        root.addView(glView, FrameLayout.LayoutParams(
            FrameLayout.LayoutParams.MATCH_PARENT,
            FrameLayout.LayoutParams.MATCH_PARENT
        ))

        // Crosshair.
        val crosshair = TextView(this).apply {
            text = "+"
            setTextColor(Color.argb(215, 255, 255, 255))
            setShadowLayer(3f, 0f, 0f, Color.BLACK)
            textSize = 22f
            gravity = Gravity.CENTER
        }
        root.addView(crosshair, FrameLayout.LayoutParams(dp(36), dp(36), Gravity.CENTER))

        // Top-left HUD.
        root.addView(hudText, FrameLayout.LayoutParams(
            FrameLayout.LayoutParams.WRAP_CONTENT,
            FrameLayout.LayoutParams.WRAP_CONTENT,
            Gravity.TOP or Gravity.START
        ))

        // Top-right back button.
        val exitBtn = makePillButton("EXIT", Color.argb(170, 20, 25, 40)).apply {
            setOnClickListener { finish() }
        }
        val exitLp = FrameLayout.LayoutParams(dp(74), dp(38), Gravity.TOP or Gravity.END).apply {
            setMargins(0, dp(12), dp(12), 0)
        }
        root.addView(exitBtn, exitLp)

        // Bottom-left touch D-pad.
        root.addView(buildDpad(), FrameLayout.LayoutParams(
            dp(168), dp(168), Gravity.BOTTOM or Gravity.START
        ).apply {
            setMargins(dp(16), 0, 0, dp(16))
        })

        // Bottom-right actions (Break, Place, Jump).
        root.addView(buildActionPad(), FrameLayout.LayoutParams(
            FrameLayout.LayoutParams.WRAP_CONTENT,
            FrameLayout.LayoutParams.WRAP_CONTENT,
            Gravity.BOTTOM or Gravity.END
        ).apply {
            setMargins(0, 0, dp(16), dp(22))
        })

        // Bottom-center hotbar.
        root.addView(buildHotbar(), FrameLayout.LayoutParams(
            FrameLayout.LayoutParams.WRAP_CONTENT,
            FrameLayout.LayoutParams.WRAP_CONTENT,
            Gravity.BOTTOM or Gravity.CENTER_HORIZONTAL
        ).apply {
            setMargins(0, 0, 0, dp(12))
        })

        setContentView(root)
        hideSystemBars()
    }

    private fun handleLookTouch(event: MotionEvent): Boolean {
        when (event.actionMasked) {
            MotionEvent.ACTION_DOWN, MotionEvent.ACTION_POINTER_DOWN -> {
                val idx = event.actionIndex
                if (lookPointerId == MotionEvent.INVALID_POINTER_ID) {
                    lookPointerId = event.getPointerId(idx)
                    lastLookX = event.getX(idx)
                    lastLookY = event.getY(idx)
                }
            }
            MotionEvent.ACTION_MOVE -> {
                val idx = event.findPointerIndex(lookPointerId)
                if (idx >= 0) {
                    val x = event.getX(idx)
                    val y = event.getY(idx)
                    val dx = x - lastLookX
                    val dy = y - lastLookY
                    lastLookX = x
                    lastLookY = y
                    renderer.addLookDelta(dx * lookSensitivity, -dy * lookSensitivity)
                }
            }
            MotionEvent.ACTION_UP, MotionEvent.ACTION_POINTER_UP, MotionEvent.ACTION_CANCEL -> {
                val idx = event.actionIndex
                if (event.getPointerId(idx) == lookPointerId) {
                    lookPointerId = MotionEvent.INVALID_POINTER_ID
                }
            }
        }
        return true
    }

    private fun buildDpad(): View {
        val pad = FrameLayout(this)
        val size = dp(52)

        fun makeDir(label: String, gravity: Int, onDown: () -> Unit, onUp: () -> Unit): Button {
            return makePillButton(label, Color.argb(145, 18, 24, 38)).apply {
                setOnTouchListener { _, ev ->
                    when (ev.actionMasked) {
                        MotionEvent.ACTION_DOWN -> { onDown(); true }
                        MotionEvent.ACTION_UP, MotionEvent.ACTION_CANCEL -> { onUp(); true }
                        else -> true
                    }
                }
                layoutParams = FrameLayout.LayoutParams(size, size, gravity)
            }
        }

        pad.addView(makeDir("▲", Gravity.TOP or Gravity.CENTER_HORIZONTAL,
            { renderer.inForward = 1f }, { renderer.inForward = 0f }))
        pad.addView(makeDir("▼", Gravity.BOTTOM or Gravity.CENTER_HORIZONTAL,
            { renderer.inForward = -1f }, { renderer.inForward = 0f }))
        pad.addView(makeDir("◀", Gravity.CENTER_VERTICAL or Gravity.START,
            { renderer.inStrafe = -1f }, { renderer.inStrafe = 0f }))
        pad.addView(makeDir("▶", Gravity.CENTER_VERTICAL or Gravity.END,
            { renderer.inStrafe = 1f }, { renderer.inStrafe = 0f }))
        return pad
    }

    private fun buildActionPad(): View {
        val col = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.END
        }
        val row = LinearLayout(this).apply { orientation = LinearLayout.HORIZONTAL }

        val breakBtn = makePillButton("BREAK", Color.argb(175, 168, 52, 62)).apply {
            setOnClickListener { glView.queueEvent { StarlightEngine.nativeBreakBlock() } }
            layoutParams = LinearLayout.LayoutParams(dp(74), dp(46)).apply { setMargins(0, 0, dp(8), 0) }
        }
        val placeBtn = makePillButton("PLACE", Color.argb(175, 58, 128, 224)).apply {
            setOnClickListener { glView.queueEvent { StarlightEngine.nativePlaceBlock() } }
            layoutParams = LinearLayout.LayoutParams(dp(74), dp(46))
        }
        row.addView(breakBtn)
        row.addView(placeBtn)

        val jumpBtn = makePillButton("JUMP", Color.argb(165, 110, 92, 224)).apply {
            setOnTouchListener { _, ev ->
                when (ev.actionMasked) {
                    MotionEvent.ACTION_DOWN -> { renderer.inJump = true; true }
                    MotionEvent.ACTION_UP, MotionEvent.ACTION_CANCEL -> { renderer.inJump = false; true }
                    else -> true
                }
            }
            layoutParams = LinearLayout.LayoutParams(dp(156), dp(48)).apply { setMargins(0, dp(8), 0, 0) }
        }

        col.addView(row)
        col.addView(jumpBtn)
        return col
    }

    private fun buildHotbar(): View {
        val bar = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            setPadding(dp(4), dp(4), dp(4), dp(4))
            background = GradientDrawable().apply {
                setColor(Color.argb(170, 12, 16, 28))
                cornerRadius = dp(10).toFloat()
            }
        }
        slotViews.clear()
        for (i in slotNames.indices) {
            val tv = TextView(this).apply {
                text = slotNames[i]
                textSize = 10f
                typeface = Typeface.DEFAULT_BOLD
                gravity = Gravity.CENTER
                setTextColor(Color.WHITE)
                setShadowLayer(2f, 0f, 1f, Color.BLACK)
                layoutParams = LinearLayout.LayoutParams(dp(42), dp(36)).apply {
                    setMargins(dp(2), 0, dp(2), 0)
                }
                setOnClickListener { selectSlot(i) }
            }
            slotViews.add(tv)
            bar.addView(tv)
        }
        updateHotbarSelection()
        return bar
    }

    private fun selectSlot(slot: Int) {
        selectedSlot = slot
        updateHotbarSelection()
        glView.queueEvent { StarlightEngine.nativeSelectSlot(slot) }
    }

    private fun updateHotbarSelection() {
        for (i in slotViews.indices) {
            val active = (i == selectedSlot)
            slotViews[i].background = GradientDrawable().apply {
                setColor(slotColors[i])
                cornerRadius = dp(6).toFloat()
                setStroke(
                    if (active) dp(3) else dp(1),
                    if (active) Color.WHITE else Color.argb(110, 0, 0, 0)
                )
            }
        }
    }

    private fun makePillButton(label: String, bgColor: Int): Button {
        return Button(this).apply {
            text = label
            textSize = 12f
            isAllCaps = false
            setTextColor(Color.WHITE)
            background = GradientDrawable().apply {
                setColor(bgColor)
                cornerRadius = dp(12).toFloat()
                setStroke(dp(1), Color.argb(90, 255, 255, 255))
            }
        }
    }

    private fun hideSystemBars() {
        if (android.os.Build.VERSION.SDK_INT >= android.os.Build.VERSION_CODES.R) {
            window.insetsController?.let { ctrl ->
                ctrl.hide(WindowInsets.Type.statusBars() or WindowInsets.Type.navigationBars())
                ctrl.systemBarsBehavior = WindowInsetsController.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE
            }
        } else {
            @Suppress("DEPRECATION")
            window.decorView.systemUiVisibility = (
                View.SYSTEM_UI_FLAG_IMMERSIVE_STICKY or
                    View.SYSTEM_UI_FLAG_FULLSCREEN or
                    View.SYSTEM_UI_FLAG_HIDE_NAVIGATION
                )
        }
    }

    private fun dp(v: Int): Int = (v * resources.displayMetrics.density).toInt()

    override fun onResume() {
        super.onResume()
        glView.onResume()
    }

    override fun onPause() {
        renderer.inForward = 0f
        renderer.inStrafe = 0f
        renderer.inJump = false
        glView.onPause()
        super.onPause()
    }

    override fun onDestroy() {
        glView.queueEvent { StarlightEngine.nativeShutdown() }
        super.onDestroy()
    }

    companion object {
        const val EXTRA_SEED = "seed"
        const val EXTRA_SENSITIVITY = "sensitivity"
    }
}
