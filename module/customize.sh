#!/system/bin/sh
ui_print "- Google Services Toggle v2.2.5"
ui_print "- Open the WebUI, run Discover, save a selection, then disable."
set_perm_recursive "$MODPATH" 0 0 0755 0644
set_perm "$MODPATH/gtoggle.sh" 0 0 0755
set_perm "$MODPATH/service.sh" 0 0 0755
set_perm "$MODPATH/uninstall.sh" 0 0 0755
