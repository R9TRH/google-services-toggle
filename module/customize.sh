#!/system/bin/sh
ui_print "- Google Services Toggle v2.3.1"
ui_print "- Open the WebUI, run Discover, save a selection, then disable."
set_perm_recursive "$MODPATH" 0 0 0755 0644
set_perm "$MODPATH/gtoggle.sh" 0 0 0755
set_perm "$MODPATH/service.sh" 0 0 0755
set_perm "$MODPATH/uninstall.sh" 0 0 0755
set_perm "$MODPATH/hotinstall.sh" 0 0 0755

# This module contains no system/overlay files and can be activated immediately.
export MODULE_HOT_INSTALL_REQUEST=true
export MODULE_HOT_RUN_SCRIPT=hotinstall.sh
