#!/system/bin/sh
# Re-enable only the packages this module disabled.
# The state directory is removed only when every restore succeeded, so a
# failed restore keeps its record and can be finished later.
MODDIR=${0%/*}
STATE_DIR=/data/adb/google_services_toggle
TOUCHED=$STATE_DIR/touched.txt
LOG=$STATE_DIR/log.txt

if "$MODDIR/gtoggle.sh" on >/dev/null 2>&1 && [ ! -s "$TOUCHED" ]; then
  rm -rf "$STATE_DIR"
else
  mkdir -p "$STATE_DIR"
  echo "$(date '+%Y-%m-%d %H:%M:%S') Uninstall: some packages could not be restored. State kept in $STATE_DIR. Reinstall the module and tap Enable to finish." >> "$LOG"
fi
