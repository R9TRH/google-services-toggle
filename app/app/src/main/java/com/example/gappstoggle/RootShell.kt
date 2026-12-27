package com.example.gappstoggle

/**
 * Runs root commands through KernelSU / su.
 */
object RootShell {
    private const val SCRIPT = "/data/adb/modules/google_services_toggle/gtoggle.sh"

    enum class Command(val argument: String) {
        STATUS("status"),
        ENABLE("on"),
        DISABLE("off")
    }

    data class Result(val code: Int, val out: String)

    fun run(command: Command): Result = runShell("sh $SCRIPT ${command.argument}")

    /**
     * Patches /data/system/notification_policy.xml so the target Dialer channel is
     * blocked (importance=0, blockable_system=true). This only touches that one channel.
     * A reboot (or system_server restart) is required for Android to reload the policy.
     */
    fun blockDialerChannel(): Result = runShell(BLOCK_DIALER_CHANNEL_SCRIPT)

    /**
     * True when com.google.android.dialer is installed as a system app.
     * `pm list packages -s` includes updated system apps too.
     */
    fun isDialerSystemApp(): Result = runShell(
        """
        if pm list packages -s 2>/dev/null | grep -Fxq "package:com.google.android.dialer"; then
          echo yes
        else
          echo no
        fi
        """.trimIndent()
    )

    fun runShell(command: String): Result = try {
        val process = ProcessBuilder("su", "-c", command)
            .redirectErrorStream(true)
            .start()
        val out = process.inputStream.bufferedReader().use { it.readText() }.trim()
        Result(process.waitFor(), out)
    } catch (e: Exception) {
        Result(-1, e.message ?: "error")
    }

    private val BLOCK_DIALER_CHANNEL_SCRIPT = """
        set -e
        POLICY=/data/system/notification_policy.xml
        TMP=/data/local/tmp/gapps_np.xml
        BK=/data/local/tmp/notification_policy.xml.bak
        TARGET_PKG='com.google.android.dialer'
        TARGET_CH='com.google.android.gms.availability'

        if [ ! -f "${'$'}POLICY" ]; then
          echo "policy-missing"
          exit 2
        fi

        cp "${'$'}POLICY" "${'$'}BK"

        IS_ABX=0
        WORK="${'$'}POLICY"
        if command -v abx2xml >/dev/null 2>&1 && command -v xml2abx >/dev/null 2>&1; then
          if abx2xml "${'$'}POLICY" "${'$'}TMP" >/dev/null 2>&1; then
            IS_ABX=1
            WORK="${'$'}TMP"
          fi
        fi

        # Prefer python3 for a reliable XML-attribute patch; fall back to sed.
        PYTHON=""
        for p in python3 python /data/data/com.termux/files/usr/bin/python3; do
          if command -v "${'$'}p" >/dev/null 2>&1; then PYTHON="${'$'}p"; break; fi
          if [ -x "${'$'}p" ]; then PYTHON="${'$'}p"; break; fi
        done

        if [ -n "${'$'}PYTHON" ]; then
          "${'$'}PYTHON" - "${'$'}WORK" "${'$'}TARGET_PKG" "${'$'}TARGET_CH" <<'PY'
import re, sys
path, pkg, ch = sys.argv[1], sys.argv[2], sys.argv[3]
data = open(path, 'r', errors='ignore').read()
pkg_re = re.compile(r'(<package\b[^>]*\bname="' + re.escape(pkg) + r'"[^>]*>)(.*?)(</package>)', re.S)

def fix_block(block):
    tag_re = re.compile(r'(<channel\b[^>]*\bid="' + re.escape(ch) + r'"[^>]*)(/?>)', re.S)
    def fix_tag(t):
        tag = t.group(1)
        for name, value in [('importance','0'), ('blockable_system','true'), ('orig_imp','0')]:
            if re.search(r'\b' + re.escape(name) + r'="[^"]*"', tag):
                tag = re.sub(r'\b' + re.escape(name) + r'="[^"]*"', name + '="' + value + '"', tag)
            else:
                tag = tag + ' ' + name + '="' + value + '"'
        return tag + t.group(2)
    return tag_re.subn(fix_tag, block, count=1)

count = 0
out = []
pos = 0
for m in pkg_re.finditer(data):
    out.append(data[pos:m.start()])
    new_block, n = fix_block(m.group(0))
    out.append(new_block)
    count += n
    pos = m.end()
out.append(data[pos:])
result = ''.join(out)
if count == 0:
    # Fallback: patch the unique channel id anywhere (still only that channel).
    def fix_block_any(block):
        return fix_block(block)
    result, count = fix_block_any(data)
open(path, 'w').write(result)
if count == 0:
    print('channel-not-found')
    sys.exit(3)
print('patched=' + str(count))
PY
          RC=${'$'}?
          if [ ${'$'}RC -ne 0 ]; then
            echo "patch-failed rc=${'$'}RC"
            exit ${'$'}RC
          fi
        else
          # sed fallback: only mutate a tag that contains the exact channel id.
          if ! grep -q 'id="com.google.android.gms.availability"' "${'$'}WORK"; then
            echo "channel-not-found"
            exit 3
          fi
          # Replace existing attributes or append before tag close for the matching tag.
          sed -i 's#\(<channel[^>]*id="com.google.android.gms.availability"[^>]*\)\(importance="[^"]*"\)#\1importance="0"#g' "${'$'}WORK"
          sed -i 's#\(<channel[^>]*id="com.google.android.gms.availability"[^>]*\)\(blockable_system="[^"]*"\)#\1blockable_system="true"#g' "${'$'}WORK"
          sed -i 's#\(<channel[^>]*id="com.google.android.gms.availability"[^>]*\)\(orig_imp="[^"]*"\)#\1orig_imp="0"#g' "${'$'}WORK"
          # Add missing attributes if they weren't present.
          grep -q 'id="com.google.android.gms.availability"[^>]*importance=' "${'$'}WORK" || \
            sed -i 's#\(<channel[^>]*id="com.google.android.gms.availability"[^>]*\)\(/>\|>\)#\1 importance="0"\2#g' "${'$'}WORK"
          grep -q 'id="com.google.android.gms.availability"[^>]*blockable_system=' "${'$'}WORK" || \
            sed -i 's#\(<channel[^>]*id="com.google.android.gms.availability"[^>]*\)\(/>\|>\)#\1 blockable_system="true"\2#g' "${'$'}WORK"
          grep -q 'id="com.google.android.gms.availability"[^>]*orig_imp=' "${'$'}WORK" || \
            sed -i 's#\(<channel[^>]*id="com.google.android.gms.availability"[^>]*\)\(/>\|>\)#\1 orig_imp="0"\2#g' "${'$'}WORK"
          echo "patched=sed"
        fi

        if [ "${'$'}IS_ABX" = "1" ]; then
          xml2abx "${'$'}WORK" "${'$'}POLICY"
        fi
        chmod 660 "${'$'}POLICY" 2>/dev/null || chmod 600 "${'$'}POLICY" 2>/dev/null || true
        chown system:system "${'$'}POLICY" 2>/dev/null || true
        restorecon "${'$'}POLICY" 2>/dev/null || true
        echo "ok"
    """.trimIndent()
}
