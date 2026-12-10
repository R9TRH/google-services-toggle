package com.example.gappstoggle

import android.app.Activity
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.view.View
import android.widget.Switch
import android.widget.TextView
import android.widget.Toast

/**
 * Minimal screen: Google G logo and one toggle. Everything else lives in the module WebUI.
 * Switch ON = Google services enabled.
 */
class MainActivity : Activity() {

    private val main = Handler(Looper.getMainLooper())
    private lateinit var toggle: Switch
    private lateinit var moduleMissing: TextView
    private var updating = false

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setContentView(R.layout.activity_main)

        toggle = findViewById(R.id.toggle)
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
            val r = RootShell.run("status")
            main.post { render(r) }
        }.start()
    }

    private fun render(status: RootShell.Result) {
        val available = status.code == 0
        moduleMissing.visibility = if (available) View.GONE else View.VISIBLE
        toggle.isEnabled = available
        updating = true
        toggle.isChecked = available && status.out != "disabled"
        updating = false
    }

    private fun setGoogle(enable: Boolean) {
        toggle.isEnabled = false
        Thread {
            val r = RootShell.run(if (enable) "on" else "off")
            main.post {
                if (r.code != 0) {
                    Toast.makeText(this@MainActivity, r.out, Toast.LENGTH_LONG).show()
                }
                refresh()
            }
        }.start()
    }
}
