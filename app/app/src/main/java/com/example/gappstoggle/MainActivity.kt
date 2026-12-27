package com.example.gappstoggle

import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.provider.Settings
import android.view.View
import android.widget.TextView
import android.widget.Toast
import androidx.appcompat.app.AppCompatActivity
import com.google.android.material.button.MaterialButton
import com.google.android.material.color.DynamicColors
import com.google.android.material.dialog.MaterialAlertDialogBuilder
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
    private lateinit var blockChannelButton: MaterialButton
    private lateinit var blockChannelProgress: CircularProgressIndicator
    private var updating = false
    private var promoCheckedThisSession = false

    override fun onCreate(savedInstanceState: Bundle?) {
        // Monet: use the wallpaper-based system palette on Android 12+.
        // Must run before the views are inflated.
        DynamicColors.applyToActivityIfAvailable(this)

        super.onCreate(savedInstanceState)
        setContentView(R.layout.activity_main)

        toggle = findViewById(R.id.toggle)
        progress = findViewById(R.id.progress)
        moduleMissing = findViewById(R.id.moduleMissing)
        blockChannelButton = findViewById(R.id.blockChannelButton)
        blockChannelProgress = findViewById(R.id.blockChannelProgress)

        toggle.setOnCheckedChangeListener { _, checked ->
            if (!updating) setGoogle(checked)
        }
        blockChannelButton.setOnClickListener { blockDialerChannel() }
        maybeAskBatteryOptimization()
    }

    override fun onResume() {
        super.onResume()
        refresh()
        // Show GitHub promo on the 2nd launch only, after the battery dialog is handled.
        maybeShowGithubPromo()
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
        val functionEnabled = available && status.out != "disabled"
        val functionDisabled = available && status.out == "disabled"
        setBusy(false)
        moduleMissing.setText(
            if (status.out == "error") R.string.package_state_unavailable else R.string.module_missing
        )
        moduleMissing.visibility = if (available) View.GONE else View.VISIBLE
        toggle.isEnabled = available
        updating = true
        toggle.isChecked = functionEnabled
        updating = false
        updateDialerFixVisibility(functionDisabled)
    }

    private fun updateDialerFixVisibility(functionDisabled: Boolean) {
        if (!functionDisabled) {
            blockChannelButton.visibility = View.GONE
            blockChannelProgress.visibility = View.GONE
            return
        }
        Thread {
            val r = RootShell.isDialerSystemApp()
            val show = r.code == 0 && r.out.trim() == "yes"
            main.post {
                blockChannelButton.visibility = if (show) View.VISIBLE else View.GONE
                if (!show) blockChannelProgress.visibility = View.GONE
            }
        }.start()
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

    private fun blockDialerChannel() {
        blockChannelButton.isEnabled = false
        blockChannelProgress.visibility = View.VISIBLE
        Thread {
            val r = RootShell.blockDialerChannel()
            main.post {
                blockChannelButton.isEnabled = true
                blockChannelProgress.visibility = View.GONE
                val msg = if (r.code == 0) {
                    getString(R.string.block_dialer_channel_done)
                } else {
                    getString(R.string.block_dialer_channel_failed, r.out.ifBlank { "exit ${r.code}" })
                }
                Toast.makeText(this@MainActivity, msg, Toast.LENGTH_LONG).show()
            }
        }.start()
    }

    private fun maybeAskBatteryOptimization() {
        val prefs = getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        if (prefs.getBoolean(KEY_BATTERY_OPT_ASKED, false)) return

        val pm = getSystemService(Context.POWER_SERVICE) as PowerManager
        if (pm.isIgnoringBatteryOptimizations(packageName)) {
            prefs.edit().putBoolean(KEY_BATTERY_OPT_ASKED, true).apply()
            return
        }

        MaterialAlertDialogBuilder(this)
            .setTitle(R.string.battery_opt_title)
            .setMessage(R.string.battery_opt_message)
            .setNegativeButton(R.string.battery_opt_never) { _, _ ->
                prefs.edit().putBoolean(KEY_BATTERY_OPT_ASKED, true).apply()
            }
            .setPositiveButton(R.string.battery_opt_ok) { _, _ ->
                prefs.edit().putBoolean(KEY_BATTERY_OPT_ASKED, true).apply()
                requestIgnoreBatteryOptimization()
            }
            .setCancelable(false)
            .show()
    }

    private fun maybeShowGithubPromo() {
        if (promoCheckedThisSession) return
        promoCheckedThisSession = true

        val prefs = getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        if (prefs.getBoolean(KEY_GITHUB_PROMO_DONE, false)) return
        // Don't stack on top of the battery-optimization dialog.
        if (!prefs.getBoolean(KEY_BATTERY_OPT_ASKED, false)) return

        val launches = prefs.getInt(KEY_LAUNCH_COUNT, 0) + 1
        prefs.edit().putInt(KEY_LAUNCH_COUNT, launches).apply()
        if (launches != 2) return

        MaterialAlertDialogBuilder(this)
            .setMessage(R.string.github_promo_message)
            .setNegativeButton(R.string.github_promo_never) { _, _ ->
                prefs.edit().putBoolean(KEY_GITHUB_PROMO_DONE, true).apply()
            }
            .setPositiveButton(R.string.github_promo_go) { _, _ ->
                prefs.edit().putBoolean(KEY_GITHUB_PROMO_DONE, true).apply()
                openGithub()
            }
            .setCancelable(false)
            .show()
    }

    private fun openGithub() {
        try {
            startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(GITHUB_URL)))
        } catch (_: Exception) {
        }
    }

    private fun requestIgnoreBatteryOptimization() {
        val pm = getSystemService(Context.POWER_SERVICE) as PowerManager
        if (pm.isIgnoringBatteryOptimizations(packageName)) return
        try {
            startActivity(
                Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS).apply {
                    data = Uri.parse("package:$packageName")
                }
            )
        } catch (_: Exception) {
            // Some ROMs block the direct request; fall back to the generic settings screen.
            try {
                startActivity(Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS))
            } catch (_: Exception) {
            }
        }
    }

    companion object {
        private const val PREFS = "prefs"
        private const val KEY_BATTERY_OPT_ASKED = "battery_opt_asked"
        private const val KEY_GITHUB_PROMO_DONE = "github_promo_done"
        private const val KEY_LAUNCH_COUNT = "launch_count"
        private const val GITHUB_URL = "https://github.com/R9TRH/google-services-toggle"
    }
}
