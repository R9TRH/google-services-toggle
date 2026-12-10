#!/system/bin/sh
# On module removal, re-enable everything this module touched.
MODDIR=${0%/*}
"$MODDIR/gtoggle.sh" on >/dev/null 2>&1
rm -rf /data/adb/google_services_toggle
