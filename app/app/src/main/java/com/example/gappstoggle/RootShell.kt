package com.example.gappstoggle

/**
 * Calls the Google Services Toggle KernelSU module through root.
 * The module is required; if it is missing, status returns a non-zero code.
 */
object RootShell {
    private const val SCRIPT = "/data/adb/modules/google_services_toggle/gtoggle.sh"

    data class Result(val code: Int, val out: String)

    fun run(args: String): Result = try {
        val process = ProcessBuilder("su", "-c", "sh $SCRIPT $args")
            .redirectErrorStream(true)
            .start()
        val out = process.inputStream.bufferedReader().use { it.readText() }.trim()
        Result(process.waitFor(), out)
    } catch (e: Exception) {
        Result(-1, e.message ?: "error")
    }
}
