#!/system/bin/sh
# Core logic.
# Usage: gtoggle.sh COMMAND
#   status          print enabled | disabled
#   has_selection   print yes | no (a saved Discover selection exists)
#   discover        list Google-related packages not on the safe list
#   set_extra PKG.. save the selection (replaces the previous one)
#   off             disable selected packages (requires a saved selection)
#   on              enable GSF and GMS first, then the selected packages
#   reapply         if disabled, disable again (runs at boot)

MODDIR=${0%/*}
STATE_DIR=/data/adb/google_services_toggle
STATE_FILE=$STATE_DIR/disabled
SELECTED=$STATE_DIR/selected
EXTRA=$STATE_DIR/extra.txt
EXCLUDE=$MODDIR/exclude.txt
LOG=$STATE_DIR/log.txt

# Enabled first on every enable, before any other package
CORE="com.google.android.gsf com.google.android.gms"

mkdir -p "$STATE_DIR"

log() {
  echo "$(date '+%Y-%m-%d %H:%M:%S') $*" >> "$LOG"
  echo "$*"
}

is_disabled() { [ -f "$STATE_FILE" ]; }
has_selection() { [ -f "$SELECTED" ]; }

clean() {
  sed -e 's/#.*//' -e 's/[[:space:]]//g' -e '/^$/d' "$@" 2>/dev/null
}

# Packages to act on: the saved selection, minus the safe list
pkg_list() {
  OUT=$( [ -f "$EXTRA" ] && clean "$EXTRA" | sort -u )
  EXCL=$(clean "$EXCLUDE")
  if [ -n "$OUT" ] && [ -n "$EXCL" ]; then
    printf '%s\n' "$OUT" | grep -v -x -F -e "$EXCL"
  else
    printf '%s\n' "$OUT"
  fi
}

enable_core() {
  for p in $CORE; do
    if pm path "$p" >/dev/null 2>&1; then
      pm enable --user 0 "$p" >/dev/null 2>&1
      log "enable $p (core)"
    fi
  done
}

apply_all() {
  action=$1
  pkg_list | while read -r pkg; do
    [ -n "$pkg" ] || continue
    # Core packages were already enabled first
    case " $CORE " in
      *" $pkg "*) if [ "$action" = "enable" ]; then continue; fi ;;
    esac
    if pm path "$pkg" >/dev/null 2>&1; then
      if [ "$action" = "disable" ]; then
        pm disable-user --user 0 "$pkg" >/dev/null 2>&1
        am force-stop "$pkg" >/dev/null 2>&1
      else
        pm enable --user 0 "$pkg" >/dev/null 2>&1
      fi
      log "$action $pkg"
    fi
  done
}

disable_all() {
  if ! has_selection; then
    log "Run Discover and save a selection first."
    return 1
  fi
  apply_all disable
  touch "$STATE_FILE"
  log "Google services DISABLED"
}

enable_all() {
  enable_core
  apply_all enable
  rm -f "$STATE_FILE"
  log "Google services ENABLED"
}

discover() {
  CUR=$(clean "$EXCLUDE" | sort -u)
  pm list packages -f 2>/dev/null \
    | sed 's/^package://' \
    | grep -i -E 'google|vending' \
    | grep -v -i 'overlay' \
    | sed 's/.*=//' \
    | sort -u \
    | { if [ -n "$CUR" ]; then grep -v -x -F -e "$CUR"; else cat; fi; }
}

set_extra() {
  # Re-enable the previous selection (core first) so unchecked items come back
  if [ -f "$EXTRA" ]; then
    enable_core
    clean "$EXTRA" | while read -r p; do
      [ -n "$p" ] && pm enable --user 0 "$p" >/dev/null 2>&1
    done
  fi
  : > "$EXTRA"
  for p in "$@"; do
    case "$p" in
      ""|*[!a-zA-Z0-9._]*) continue ;;
    esac
    echo "$p" >> "$EXTRA"
  done
  touch "$SELECTED"
  log "Saved $(clean "$EXTRA" | wc -l) package(s)"
}

case "$1" in
  status)        if is_disabled; then echo "disabled"; else echo "enabled"; fi ;;
  has_selection) if has_selection; then echo "yes"; else echo "no"; fi ;;
  discover)      discover ;;
  set_extra)     shift; set_extra "$@" ;;
  off|disable)   disable_all ;;
  on|enable)     enable_all ;;
  reapply)       if is_disabled; then disable_all; fi ;;
  *)             echo "usage: $0 {status|has_selection|discover|set_extra PKG...|off|on|reapply}"; exit 1 ;;
esac
