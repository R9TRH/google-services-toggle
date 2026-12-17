package com.example.gappstoggle

import android.os.Handler
import android.os.Looper
import android.service.quicksettings.Tile
import android.service.quicksettings.TileService
import android.widget.Toast

/**
 * Quick Settings tile titled "GApps". ACTIVE = Google services enabled.
 * Unavailable when the KernelSU module is not installed.
 */
class GoogleTileService : TileService() {

    private val main = Handler(Looper.getMainLooper())

    override fun onStartListening() {
        super.onStartListening()
        refreshTile()
    }

    override fun onClick() {
        super.onClick()
        Thread {
            val status = RootShell.run(RootShell.Command.STATUS)
            if (!status.isUsable) {
                toast(getString(status.unavailableMessage))
            } else {
                val enabled = status.out != "disabled"
                val r = RootShell.run(if (enabled) RootShell.Command.DISABLE else RootShell.Command.ENABLE)
                if (r.code != 0) toast(r.out)
            }
            main.post { refreshTile() }
        }.start()
    }

    private fun refreshTile() {
        Thread {
            val status = RootShell.run(RootShell.Command.STATUS)
            main.post {
                val tile = qsTile ?: return@post
                tile.label = getString(R.string.tile_label)
                if (!status.isUsable) {
                    tile.state = Tile.STATE_UNAVAILABLE
                    tile.subtitle = getString(status.unavailableShortMessage)
                } else {
                    tile.state = if (status.out == "disabled") Tile.STATE_INACTIVE else Tile.STATE_ACTIVE
                    tile.subtitle = ""
                }
                tile.updateTile()
            }
        }.start()
    }

    private fun toast(message: String) {
        main.post { Toast.makeText(applicationContext, message, Toast.LENGTH_LONG).show() }
    }

    private val RootShell.Result.isUsable: Boolean
        get() = code == 0 && out in setOf("enabled", "disabled", "partial")

    private val RootShell.Result.unavailableMessage: Int
        get() = if (out == "error") R.string.package_state_unavailable else R.string.module_missing

    private val RootShell.Result.unavailableShortMessage: Int
        get() = if (out == "error") R.string.package_state_unavailable_short else R.string.module_missing_short
}
