#!/system/bin/sh
# Google Services Toggle core logic (v2.2.2)
#
# Ownership model: this module only changes packages IT disabled.
#   touched.txt  packages this module disabled. Restore and uninstall re-enable only these.
#   format       state layout marker. Missing on a non-fresh install means a legacy v2.1 install.
#
# Every package-state read is checked. A failed query is never treated as an empty result.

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

# Prints package names in the given state (enabled | disabled).
# Returns 1 if the query itself failed. An empty list is valid for "disabled",
# but an empty "enabled" list is treated as a failure, since a working device
# always has enabled packages.
list_pkgs() {
  case "$1" in
    enabled)  OUT=$(pm list packages -e --user 0 2>/dev/null) || return 1 ;;
    disabled) OUT=$(pm list packages -d --user 0 2>/dev/null) || return 1 ;;
    *) return 1 ;;
  esac
  if [ "$1" = "enabled" ] && [ -z "$OUT" ]; then return 1; fi
  printf '%s\n' "$OUT" | sed 's/^package://'
}

is_enabled()  { list_pkgs enabled  | grep -qx -F "$1"; }
is_disabled() { list_pkgs disabled | grep -qx -F "$1"; }

# 0 = installed, 1 = not installed, 2 = query failed
installed_state() {
  OUT=$(pm list packages --user 0 2>/dev/null) || return 2
  if printf '%s\n' "$OUT" | sed 's/^package://' | grep -qx -F "$1"; then
    return 0
  fi
  return 1
}

in_file() { [ -f "$2" ] && grep -qx -F "$1" "$2"; }

add_touched() { in_file "$1" "$TOUCHED" || echo "$1" >> "$TOUCHED"; }

del_touched() {
  [ -f "$TOUCHED" ] || return 0
  grep -v -x -F "$1" "$TOUCHED" > "$TOUCHED.tmp"
  mv "$TOUCHED.tmp" "$TOUCHED"
}

# Selection minus the safe list, with blank lines removed
pkg_list() {
  EXCL=$(clean "$EXCLUDE")
  clean "$EXTRA" | sort -u | {
    if [ -n "$EXCL" ]; then grep -v -x -F -e "$EXCL"; else cat; fi
  }
}

# Re-enable one package, but only if this module disabled it.
# The record is dropped only after the enable is verified.
restore_one() {
  in_file "$1" "$TOUCHED" || return 0
  installed_state "$1"; RC=$?
  if [ "$RC" -eq 1 ]; then
    del_touched "$1"
    log "dropped $1 from record (not installed)"
    return 0
  fi
  if [ "$RC" -eq 2 ]; then
    FAIL=$((FAIL + 1))
    log "FAILED to read package list for $1 (kept in record)"
    return 0
  fi
  pm enable --user 0 "$1" >/dev/null 2>&1
  if is_enabled "$1"; then
    del_touched "$1"
    log "enabled $1"
  else
    FAIL=$((FAIL + 1))
    log "FAILED to enable $1 (kept in record)"
  fi
}

# Legacy v2.1 upgrade: selected packages that are currently disabled are assumed
# to be ours. Returns 1 if the state cannot be read, and then writes nothing.
migrate() {
  DIS=$(list_pkgs disabled) || return 1
  : > "$TOUCHED"
  for pkg in $(pkg_list); do
    if echo "$DIS" | grep -qx -F "$pkg"; then
      add_touched "$pkg"
    fi
  done
  echo "$(date '+%Y-%m-%d %H:%M:%S') Migrated ownership record from v2.1" >> "$LOG"
}

# Runs before every command. The format marker is written only after the
# ownership file is in a known state, so an interrupted or failed migration
# is retried on the next run.
init_state() {
  [ -f "$FORMAT" ] && return 0
  if [ -f "$DISABLED_FLAG" ] && [ ! -f "$TOUCHED" ]; then
    migrate || return 1
  fi
  [ -f "$TOUCHED" ] || : > "$TOUCHED"
  echo "$FORMAT_VERSION" > "$FORMAT" || return 1
  echo "$(date '+%Y-%m-%d %H:%M:%S') Initialized state format $FORMAT_VERSION" >> "$LOG"
  return 0
}

disable_all() {
  if [ ! -f "$SELECTED" ]; then
    log "Run Discover and save a selection first."
    return 1
  fi
  ENABLED=$(list_pkgs enabled) || {
    log "Could not read package state. Check that root access is granted."
    return 1
  }
  FAIL=0
  for pkg in $(pkg_list); do
    installed_state "$pkg"; RC=$?
    [ "$RC" -eq 1 ] && continue
    if [ "$RC" -eq 2 ]; then
      FAIL=$((FAIL + 1))
      log "FAILED to read package list for $pkg"
      continue
    fi
    # Already disabled before the module ran: leave it alone
    echo "$ENABLED" | grep -qx -F "$pkg" || continue
    if pm disable-user --user 0 "$pkg" >/dev/null 2>&1; then
      # Record ownership right after the disable command succeeds
      add_touched "$pkg"
      am force-stop "$pkg" >/dev/null 2>&1
      if is_disabled "$pkg"; then
        log "disabled $pkg"
      else
        FAIL=$((FAIL + 1))
        log "UNVERIFIED $pkg (recorded, restored on Enable). Tap Disable again."
      fi
    else
      # The command can report failure even when the change happened
      if is_disabled "$pkg"; then
        add_touched "$pkg"
        log "disabled $pkg (command reported failure, state verified)"
      else
        FAIL=$((FAIL + 1))
        log "FAILED to disable $pkg"
      fi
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
  ENABLED=$(list_pkgs enabled) || { echo "error"; return 1; }
  for pkg in $(pkg_list); do
    installed_state "$pkg"; RC=$?
    [ "$RC" -eq 1 ] && continue
    if [ "$RC" -eq 2 ]; then echo "error"; return 1; fi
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

if ! init_state; then
  if [ "$1" = "status" ]; then
    echo "error"
  else
    echo "Could not read package state. Check root access and try again."
  fi
  exit 1
fi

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
