package dev.starlight.launcher

import android.content.Intent
import android.graphics.Color
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.os.Bundle
import android.text.InputType
import android.view.Gravity
import android.widget.Button
import android.widget.EditText
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.SeekBar
import android.widget.TextView
import androidx.appcompat.app.AppCompatActivity
import java.util.Locale

class MainActivity : AppCompatActivity() {

    private var sensitivity = 0.0045f

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)

        val scroll = ScrollView(this).apply {
            setBackgroundColor(Color.parseColor("#0B0E17"))
            isFillViewport = true
        }

        val container = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER_HORIZONTAL
            setPadding(dp(24), dp(42), dp(24), dp(28))
        }

        val badge = TextView(this).apply {
            text = "GOOSE EDITION  •  MC 1.21.11 TARGET (PROTO 774)"
            textSize = 11f
            typeface = Typeface.DEFAULT_BOLD
            setTextColor(Color.parseColor("#7FC7FF"))
            setPadding(dp(12), dp(6), dp(12), dp(6))
            background = GradientDrawable().apply {
                setColor(Color.parseColor("#14213D"))
                cornerRadius = dp(18).toFloat()
                setStroke(dp(1), Color.parseColor("#2A4A80"))
            }
        }
        container.addView(badge)

        val title = TextView(this).apply {
            text = "STARLIGHT"
            textSize = 40f
            letterSpacing = 0.14f
            typeface = Typeface.DEFAULT_BOLD
            setTextColor(Color.WHITE)
            setPadding(0, dp(18), 0, dp(4))
        }
        container.addView(title)

        val subtitle = TextView(this).apply {
            text = "Clean-room voxel engine compiled from Goose to native ARM64"
            textSize = 14f
            gravity = Gravity.CENTER
            setTextColor(Color.parseColor("#9BA8C2"))
            setPadding(0, 0, 0, dp(28))
        }
        container.addView(subtitle)

        // Launcher config card.
        val card = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(dp(20), dp(20), dp(20), dp(20))
            background = GradientDrawable().apply {
                setColor(Color.parseColor("#121826"))
                cornerRadius = dp(18).toFloat()
                setStroke(dp(1), Color.parseColor("#222F4A"))
            }
            layoutParams = LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT,
                LinearLayout.LayoutParams.WRAP_CONTENT
            )
        }

        val seedLabel = TextView(this).apply {
            text = "WORLD SEED"
            textSize = 11f
            typeface = Typeface.DEFAULT_BOLD
            setTextColor(Color.parseColor("#7E8CA8"))
        }
        card.addView(seedLabel)

        val seedInput = EditText(this).apply {
            setText("12111")
            inputType = InputType.TYPE_CLASS_NUMBER or InputType.TYPE_NUMBER_FLAG_SIGNED
            setTextColor(Color.WHITE)
            setHintTextColor(Color.parseColor("#54617A"))
            textSize = 16f
            setPadding(dp(14), dp(12), dp(14), dp(12))
            background = GradientDrawable().apply {
                setColor(Color.parseColor("#0B0F1A"))
                cornerRadius = dp(10).toFloat()
                setStroke(dp(1), Color.parseColor("#253452"))
            }
            layoutParams = LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT,
                LinearLayout.LayoutParams.WRAP_CONTENT
            ).apply {
                setMargins(0, dp(8), 0, dp(18))
            }
        }
        card.addView(seedInput)

        val sensLabel = TextView(this).apply {
            text = String.format(Locale.US, "LOOK SENSITIVITY: %.1fx", sensitivity / 0.0045f)
            textSize = 11f
            typeface = Typeface.DEFAULT_BOLD
            setTextColor(Color.parseColor("#7E8CA8"))
        }
        card.addView(sensLabel)

        val sensSeek = SeekBar(this).apply {
            max = 20
            progress = 9
            setOnSeekBarChangeListener(object : SeekBar.OnSeekBarChangeListener {
                override fun onProgressChanged(seekBar: SeekBar?, progress: Int, fromUser: Boolean) {
                    val mult = 0.3f + progress * 0.1f
                    sensitivity = 0.0045f * mult
                    sensLabel.text = String.format(Locale.US, "LOOK SENSITIVITY: %.1fx", mult)
                }
                override fun onStartTrackingTouch(seekBar: SeekBar?) {}
                override fun onStopTrackingTouch(seekBar: SeekBar?) {}
            })
            layoutParams = LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT,
                LinearLayout.LayoutParams.WRAP_CONTENT
            ).apply {
                setMargins(0, dp(8), 0, dp(16))
            }
        }
        card.addView(sensSeek)

        val versionRow = TextView(this).apply {
            text = "Build: v${BuildConfig.VERSION_NAME}  •  Data Version: 4671  •  ABI: arm64-v8a"
            textSize = 12f
            setTextColor(Color.parseColor("#90A0BF"))
            setPadding(0, dp(4), 0, dp(18))
        }
        card.addView(versionRow)

        val playBtn = Button(this).apply {
            text = "LAUNCH STARLIGHT"
            textSize = 15f
            typeface = Typeface.DEFAULT_BOLD
            setTextColor(Color.WHITE)
            background = GradientDrawable(
                GradientDrawable.Orientation.LEFT_RIGHT,
                intArrayOf(Color.parseColor("#4F7CFF"), Color.parseColor("#8B5CF6"))
            ).apply {
                cornerRadius = dp(14).toFloat()
            }
            layoutParams = LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT,
                dp(54)
            )
            setOnClickListener {
                val seed = seedInput.text.toString().trim().toLongOrNull() ?: 12111L
                val intent = Intent(this@MainActivity, GameActivity::class.java).apply {
                    putExtra(GameActivity.EXTRA_SEED, seed)
                    putExtra(GameActivity.EXTRA_SENSITIVITY, sensitivity)
                }
                startActivity(intent)
            }
        }
        card.addView(playBtn)

        container.addView(card)

        val legal = TextView(this).apply {
            text = "Milestone 1 vertical slice: procedural placeholder shading is used. " +
                "No Mojang jars, textures, or sounds are bundled. Bring your own Minecraft 1.21.11 " +
                "assets once resource-pack import lands in M2/M3."
            textSize = 12f
            gravity = Gravity.CENTER
            setTextColor(Color.parseColor("#6E7C98"))
            setPadding(dp(8), dp(24), dp(8), 0)
        }
        container.addView(legal)

        scroll.addView(container)
        setContentView(scroll)
    }

    private fun dp(v: Int): Int = (v * resources.displayMetrics.density).toInt()
}
