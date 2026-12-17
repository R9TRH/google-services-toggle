package com.example.gappstoggle

/**
 * Runs the Google Services Toggle module script as root through KernelSU.
 */
object RootShell {
    private const val SCRIPT = "/data/adb/modules/google_services_toggle/gtoggle.sh"

    enum class Command(val argument: String) {
        STATUS("status"),
        ENABLE("on"),
        DISABLE("off")
    }

    data class Result(val code: Int, val out: String)

    fun run(command: Command): Result = try {
        val process = ProcessBuilder("su", "-c", "sh $SCRIPT ${command.argument}")
            .redirectErrorStream(true)
            .start()
        val out = process.inputStream.bufferedReader().use { it.readText() }.trim()
        Result(process.waitFor(), out)
    } catch (e: Exception) {
        Result(-1, e.message ?: "error")
    }
}
