#!/system/bin/sh
# Google Services Toggle core logic (v2.2.1)
#
# Ownership model: this module only changes packages IT disabled.
#   touched.txt  packages this module disabled. Restore and uninstall re-enable only these.
#   format       state layout marker, created on first run. Its absence marks a legacy v2.1 install.
# Packages the user had already disabled are never touched.
#
# Usage: gtoggle.sh {status|has_selection|discover|set_extra PKG...|off|on|reapply}

MODDIR=${0%/*}
STATE_DIR=/data/adb/google_services_toggle
DISABLED_FLAG=$STATE_DIR/disabled      # module is in "disabled" mode
TOUCHED=$STATE_DIR/touched.txt         # packages this module disabled
FORMAT=$STATE_DIR/format               # state layout version marker
SELECTED=$STATE_DIR/selected           # a Discover selection was saved
EXTRA=$STATE_DIR/extra.txt
EXCLUDE=$MODDIR/exclude.txt
LOG=$STATE_DIR/log.txt
CORE="com.google.android.gsf com.google.android.gms"
FORMAT_VERSION=2
FAIL=0

mkdir -p "$STATE_DIR"

log() {
  echo "$(date '+%Y-%m-%d %H:%M:%S') $*" >> "$LOG"
  echo "$*"
}

clean() { sed -e 's/#.*//' -e 's/[[:space:]]//g' -e '/^$/d' "$@" 2>/dev/null; }

enabled_now()  { pm list packages -e --user 0 2>/dev/null | sed 's/^package://'; }
disabled_now() { pm list packages -d --user 0 2>/dev/null | sed 's/^package://'; }

installed() { pm path "$1" >/dev/null 2>&1; }

in_file() { [ -f "$2" ] && grep -qx -F "$1" "$2"; }

add_touched() { in_file "$1" "$TOUCHED" || echo "$1" >> "$TOUCHED"; }

del_touched() {
  [ -f "$TOUCHED" ] || return 0
  grep -v -x -F "$1" "$TOUCHED" > "$TOUCHED.tmp"
  mv "$TOUCHED.tmp" "$TOUCHED"
}

# Selection minus the safe list
pkg_list() {
  OUT=$( [ -f "$EXTRA" ] && clean "$EXTRA" | sort -u )
  EXCL=$(clean "$EXCLUDE")
  if [ -n "$OUT" ] && [ -n "$EXCL" ]; then
    printf '%s\n' "$OUT" | grep -v -x -F -e "$EXCL"
  else
    printf '%s\n' "$OUT"
  fi
}

# Re-enable one package, but only if this module disabled it
restore_one() {
  in_file "$1" "$TOUCHED" || return 0
  if ! installed "$1"; then
    del_touched "$1"
    return 0
  fi
  if pm enable --user 0 "$1" >/dev/null 2>&1; then
    del_touched "$1"
    log "enabled $1"
  else
    FAIL=$((FAIL + 1))
    log "FAILED to enable $1"
  fi
}

# Legacy v2.1 upgrade: selected packages that are currently disabled are assumed
# to be ours. Logs to file only, so command output stays clean for the WebUI.
migrate() {
  : > "$TOUCHED"
  DIS=$(disabled_now)
  for pkg in $(pkg_list); do
    if echo "$DIS" | grep -qx -F "$pkg"; then
      add_touched "$pkg"
    fi
  done
  echo "$(date '+%Y-%m-%d %H:%M:%S') Migrated ownership record from v2.1" >> "$LOG"
}

# Runs before every command. A fresh install gets an empty ownership file right away,
# so an empty or all-pre-disabled selection can never be mistaken for a legacy install.
init_state() {
  [ -f "$FORMAT" ] && return 0
  if [ -f "$DISABLED_FLAG" ] && [ ! -f "$TOUCHED" ]; then
    migrate
  elif [ ! -f "$TOUCHED" ]; then
    : > "$TOUCHED"
  fi
  echo "$FORMAT_VERSION" > "$FORMAT"
  echo "$(date '+%Y-%m-%d %H:%M:%S') Initialized state format $FORMAT_VERSION" >> "$LOG"
}

disable_all() {
  if [ ! -f "$SELECTED" ]; then
    log "Run Discover and save a selection first."
    return 1
  fi
  ENABLED=$(enabled_now)
  if [ -z "$ENABLED" ]; then
    log "Could not read package state. Check that root access is granted."
    return 1
  fi
  FAIL=0
  for pkg in $(pkg_list); do
    installed "$pkg" || continue
    # Already disabled before the module ran: leave it alone
    echo "$ENABLED" | grep -qx -F "$pkg" || continue
    if pm disable-user --user 0 "$pkg" >/dev/null 2>&1; then
      # Record ownership immediately, before any verification, so a later
      # check failure can never leave a disabled package unrecorded.
      add_touched "$pkg"
      am force-stop "$pkg" >/dev/null 2>&1
      if disabled_now | grep -qx -F "$pkg"; then
        log "disabled $pkg"
      else
        FAIL=$((FAIL + 1))
        log "UNVERIFIED $pkg (recorded, will be restored on Enable). Tap Disable again."
      fi
    else
      FAIL=$((FAIL + 1))
      log "FAILED to disable $pkg"
    fi
  done
  touch "$DISABLED_FLAG"
  if [ "$FAIL" -gt 0 ]; then
    log "Finished with $FAIL problem(s). Tap Disable again to retry."
    return 1
  fi
  log "Google services DISABLED"
}

enable_all() {
  FAIL=0
  for c in $CORE; do restore_one "$c"; done
  for pkg in $(cat "$TOUCHED" 2>/dev/null); do restore_one "$pkg"; done
  if [ "$FAIL" -gt 0 ]; then
    log "Finished with $FAIL failure(s). Tap Enable again to retry."
    return 1
  fi
  if [ ! -s "$TOUCHED" ]; then
    rm -f "$DISABLED_FLAG"
    log "Google services ENABLED"
  fi
}

status() {
  if [ ! -f "$DISABLED_FLAG" ]; then
    echo "enabled"
    return 0
  fi
  ENABLED=$(enabled_now)
  if [ -z "$ENABLED" ]; then
    echo "error"
    return 1
  fi
  for pkg in $(pkg_list); do
    installed "$pkg" || continue
    if echo "$ENABLED" | grep -qx -F "$pkg"; then
      echo "partial"
      return 0
    fi
  done
  echo "disabled"
}

discover() {
  CUR=$(clean "$EXCLUDE" | sort -u)
  pm list packages -f 2>/dev/null \
    | sed 's/^package://' \
    | grep -i -E 'google|vending|gmscore' \
    | grep -v -i 'overlay' \
    | sed 's/.*=//' \
    | sort -u \
    | { if [ -n "$CUR" ]; then grep -v -x -F -e "$CUR"; else cat; fi; }
}

set_extra() {
  FAIL=0
  NEW=" "
  for p in "$@"; do
    case "$p" in
      ""|*[!a-zA-Z0-9._]*) continue ;;
    esac
    NEW="$NEW$p "
  done
  # Restore only packages this module disabled that are being dropped
  if [ -s "$TOUCHED" ]; then
    for pkg in $(cat "$TOUCHED"); do
      case "$NEW" in
        *" $pkg "*) ;;
        *) restore_one "$pkg" ;;
      esac
    done
  fi
  : > "$EXTRA"
  for p in $NEW; do echo "$p" >> "$EXTRA"; done
  touch "$SELECTED"
  log "Saved $(clean "$EXTRA" | wc -l) package(s)"
  if [ "$FAIL" -gt 0 ]; then return 1; fi
}

init_state

case "$1" in
  status)        status ;;
  has_selection) if [ -f "$SELECTED" ]; then echo "yes"; else echo "no"; fi ;;
  discover)      discover ;;
  set_extra)     shift; set_extra "$@" ;;
  off|disable)   disable_all ;;
  on|enable)     enable_all ;;
  reapply)       if [ -f "$DISABLED_FLAG" ]; then disable_all; fi ;;
  *)             echo "usage: $0 {status|has_selection|discover|set_extra PKG...|off|on|reapply}"; exit 1 ;;
esac
