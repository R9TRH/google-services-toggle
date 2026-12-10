#!/system/bin/sh
# Runs at boot. Re-applies "disabled" in case GApps or OTA re-enabled packages.
MODDIR=${0%/*}
until [ "$(getprop sys.boot_completed)" = "1" ]; do sleep 5; done
sleep 30
"$MODDIR/gtoggle.sh" reapply >/dev/null 2>&1
