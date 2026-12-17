#!/system/bin/sh
# Reapply the saved disabled state after KernelSU Next swaps in this module.
MODDIR=${0%/*}

"$MODDIR/gtoggle.sh" reapply
