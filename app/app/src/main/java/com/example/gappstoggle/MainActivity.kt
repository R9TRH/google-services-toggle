package com.example.gappstoggle

import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.view.View
import android.widget.TextView
import android.widget.Toast
import androidx.appcompat.app.AppCompatActivity
import com.google.android.material.color.DynamicColors
import com.google.android.material.materialswitch.MaterialSwitch
import com.google.android.material.progressindicator.CircularProgressIndicator

/**
 * Minimal screen: Google G logo and one toggle, centered.
 * Switch ON = Google services enabled. While a change is running, the switch
 * is replaced by a loading indicator.
 */
class MainActivity : AppCompatActivity() {

    private val main = Handler(Looper.getMainLooper())
    private lateinit var toggle: MaterialSwitch
    private lateinit var progress: CircularProgressIndicator
    private lateinit var moduleMissing: TextView
    private var updating = false

    override fun onCreate(savedInstanceState: Bundle?) {
        // Monet: use the wallpaper-based system palette on Android 12+.
        // Must run before the views are inflated.
        DynamicColors.applyToActivityIfAvailable(this)

        super.onCreate(savedInstanceState)
        setContentView(R.layout.activity_main)

        toggle = findViewById(R.id.toggle)
        progress = findViewById(R.id.progress)
        moduleMissing = findViewById(R.id.moduleMissing)

        toggle.setOnCheckedChangeListener { _, checked ->
            if (!updating) setGoogle(checked)
        }
    }

    override fun onResume() {
        super.onResume()
        refresh()
    }

    private fun refresh() {
        Thread {
            val r = RootShell.run(RootShell.Command.STATUS)
            main.post { render(r) }
        }.start()
    }

    private fun render(status: RootShell.Result) {
        val validStatus = status.out == "enabled" || status.out == "disabled" || status.out == "partial"
        val available = status.code == 0 && validStatus
        setBusy(false)
        moduleMissing.setText(
            if (status.out == "error") R.string.package_state_unavailable else R.string.module_missing
        )
        moduleMissing.visibility = if (available) View.GONE else View.VISIBLE
        toggle.isEnabled = available
        updating = true
        toggle.isChecked = available && status.out != "disabled"
        updating = false
    }

    // Shows the loading indicator in place of the switch while a change runs
    private fun setBusy(busy: Boolean) {
        progress.visibility = if (busy) View.VISIBLE else View.GONE
        toggle.visibility = if (busy) View.INVISIBLE else View.VISIBLE
    }

    private fun setGoogle(enable: Boolean) {
        setBusy(true)
        Thread {
            val r = RootShell.run(if (enable) RootShell.Command.ENABLE else RootShell.Command.DISABLE)
            main.post {
                if (r.code != 0) {
                    Toast.makeText(this@MainActivity, r.out, Toast.LENGTH_LONG).show()
                }
                // refresh() reads the real state and updates the switch
                refresh()
            }
        }.start()
    }
}
