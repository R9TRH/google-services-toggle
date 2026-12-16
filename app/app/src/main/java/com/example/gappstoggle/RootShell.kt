package com.example.gappstoggle

/**
 * Runs the Google Services Toggle module script as root through KernelSU.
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
