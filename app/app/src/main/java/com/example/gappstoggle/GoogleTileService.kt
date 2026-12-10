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
            val status = RootShell.run("status")
            if (status.code != 0) {
                toast(getString(R.string.module_missing))
            } else {
                val enabled = status.out != "disabled"
                val r = RootShell.run(if (enabled) "off" else "on")
                if (r.code != 0) toast(r.out)
            }
            main.post { refreshTile() }
        }.start()
    }

    private fun refreshTile() {
        Thread {
            val status = RootShell.run("status")
            main.post {
                val tile = qsTile ?: return@post
                tile.label = getString(R.string.tile_label)
                if (status.code != 0) {
                    tile.state = Tile.STATE_UNAVAILABLE
                    tile.subtitle = getString(R.string.module_missing_short)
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
}
