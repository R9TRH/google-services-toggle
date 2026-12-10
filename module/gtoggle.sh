#!/system/bin/sh
# Google Services Toggle core logic (v2.2.5)
#
# Ownership model: this module only changes packages IT disabled.
#   touched.txt  packages this module disabled. Restore and uninstall re-enable only these.
#   format       state layout marker. Written only after touched.txt is complete.
#
# Every package-state read is checked. A failed or inconclusive query is never
# treated as "absent", so it can never cause an ownership record to be dropped.

MODDIR=${0%/*}
STATE_DIR=/data/adb/google_services_toggle
DISABLED_FLAG=$STATE_DIR/disabled      # module is in "disabled" mode
TOUCHED=$STATE_DIR/touched.txt         # packages this module disabled
MIGRATING=$STATE_DIR/touched.txt.migrate
FORMAT=$STATE_DIR/format               # state layout version marker
SELECTED=$STATE_DIR/selected           # a Discover selection was saved
EXTRA=$STATE_DIR/extra.txt
EXCLUDE=$MODDIR/exclude.txt
LOG=$STATE_DIR/log.txt
CORE="com.google.android.gsf com.google.android.gms"
FORMAT_VERSION=2
FAIL=0

mkdir -p "$STATE_DIR"

# Logs to stdout and the log file
log() {
  echo "$(date '+%Y-%m-%d %H:%M:%S') $*" >> "$LOG"
  echo "$*"
}

# Logs to the file only, so background steps keep command output clean
logf() {
  echo "$(date '+%Y-%m-%d %H:%M:%S') $*" >> "$LOG"
}

clean() { sed -e 's/#.*//' -e 's/[[:space:]]//g' -e '/^$/d' "$@" 2>/dev/null; }

# Prints package names in the given state (enabled | disabled).
# Returns 1 if the query failed. An empty "enabled" list is treated as a failure,
# since a working device always has enabled packages.
list_pkgs() {
  case "$1" in
    enabled)  OUT=$(pm list packages -e --user 0 2>/dev/null) || return 1 ;;
    disabled) OUT=$(pm list packages -d --user 0 2>/dev/null) || return 1 ;;
    *) return 1 ;;
  esac
  if [ "$1" = "enabled" ] && [ -z "$OUT" ]; then return 1; fi
  printf '%s\n' "$OUT" | sed 's/^package://'
}

# Prints one package's state: enabled | disabled | absent | unknown.
#
# "absent" is returned only when the full installed-package list for user 0
# was read successfully, is well-formed, and does not contain the package.
# A failed or malformed command never counts as proof of absence, and a
# failed "pm path" call is never used as evidence at all.
pkg_state() {
  # Full installed list. Must succeed and contain package lines, since any
  # working device has installed packages.
  ALL=$(pm list packages --user 0 2>/dev/null) || { echo unknown; return; }
  printf '%s\n' "$ALL" | grep -q '^package:' || { echo unknown; return; }

  # Enabled list. Must succeed and contain package lines.
  ENAB=$(pm list packages -e --user 0 2>/dev/null) || { echo unknown; return; }
  printf '%s\n' "$ENAB" | grep -q '^package:' || { echo unknown; return; }

  # Disabled list. May be empty, but any output must be package lines.
  DISAB=$(pm list packages -d --user 0 2>/dev/null) || { echo unknown; return; }
  if [ -n "$DISAB" ] && ! printf '%s\n' "$DISAB" | grep -q '^package:'; then
    echo unknown; return
  fi

  if printf '%s\n' "$ENAB" | sed 's/^package://' | grep -qx -F "$1"; then
    echo enabled; return
  fi
  if printf '%s\n' "$DISAB" | sed 's/^package://' | grep -qx -F "$1"; then
    echo disabled; return
  fi
  # Installed but in neither state: inconsistent, so do not decide
  if printf '%s\n' "$ALL" | sed 's/^package://' | grep -qx -F "$1"; then
    echo unknown; return
  fi
  # Every list was read and validated, and the package is in none of them
  echo absent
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
# The record is dropped only after the state is confirmed.
restore_one() {
  in_file "$1" "$TOUCHED" || return 0
  case "$(pkg_state "$1")" in
    enabled)
      del_touched "$1"
      return 0 ;;
    absent)
      del_touched "$1"
      logf "dropped $1 from record (not installed)"
      return 0 ;;
    unknown)
      FAIL=$((FAIL + 1))
      log "FAILED to read state of $1 (kept in record)"
      return 0 ;;
  esac
  pm enable --user 0 "$1" >/dev/null 2>&1
  if [ "$(pkg_state "$1")" = "enabled" ]; then
    del_touched "$1"
    log "enabled $1"
  else
    FAIL=$((FAIL + 1))
    log "FAILED to enable $1 (kept in record)"
  fi
}

# Legacy v2.1 upgrade. The list is built in a temporary file and renamed into place
# only when complete, so an interrupted migration leaves no touched.txt behind and
# is retried on the next run.
migrate() {
  DIS=$(list_pkgs disabled) || return 1
  rm -f "$MIGRATING"
  : > "$MIGRATING" || return 1
  for pkg in $(pkg_list); do
    if printf '%s\n' "$DIS" | grep -qx -F "$pkg"; then
      echo "$pkg" >> "$MIGRATING" || { rm -f "$MIGRATING"; return 1; }
    fi
  done
  mv "$MIGRATING" "$TOUCHED" || { rm -f "$MIGRATING"; return 1; }
  logf "Migrated ownership record from v2.1"
}

# Runs before every command. The format marker is written last, so any earlier
# failure leaves the install unmarked and the next run tries again.
init_state() {
  [ -f "$FORMAT" ] && return 0
  if [ -f "$TOUCHED" ]; then
    : # touched.txt exists only after a complete write, so it is trustworthy
  elif [ -f "$DISABLED_FLAG" ]; then
    migrate || return 1
  else
    : > "$TOUCHED" || return 1
  fi
  echo "$FORMAT_VERSION" > "$FORMAT" || return 1
  logf "Initialized state format $FORMAT_VERSION"
  return 0
}

disable_all() {
  if [ ! -f "$SELECTED" ]; then
    log "Run Discover and save a selection first."
    return 1
  fi
  list_pkgs enabled >/dev/null || {
    log "Could not read package state. Check that root access is granted."
    return 1
  }
  FAIL=0
  for pkg in $(pkg_list); do
    case "$(pkg_state "$pkg")" in
      enabled) ;;
      absent|disabled) continue ;;   # not ours to change, or already disabled
      unknown)
        FAIL=$((FAIL + 1))
        log "FAILED to read state of $pkg"
        continue ;;
    esac

    # Record ownership before the disable. If the command changes the state but
    # reports failure, or verification cannot run, the record still exists.
    add_touched "$pkg"
    if pm disable-user --user 0 "$pkg" >/dev/null 2>&1; then
      am force-stop "$pkg" >/dev/null 2>&1
      if [ "$(pkg_state "$pkg")" = "disabled" ]; then
        log "disabled $pkg"
      else
        FAIL=$((FAIL + 1))
        log "UNVERIFIED $pkg (recorded, restored on Enable). Tap Disable again."
      fi
    else
      case "$(pkg_state "$pkg")" in
        disabled)
          log "disabled $pkg (command reported failure, state verified)" ;;
        enabled)
          # Confirmed still enabled: this module did not change it
          del_touched "$pkg"
          FAIL=$((FAIL + 1))
          log "FAILED to disable $pkg" ;;
        *)
          # Cannot confirm either way: keep the record so Enable can restore it
          FAIL=$((FAIL + 1))
          log "UNVERIFIED $pkg after failed command (kept in record)" ;;
      esac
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
  list_pkgs enabled >/dev/null || { echo "error"; return 1; }
  for pkg in $(pkg_list); do
    case "$(pkg_state "$pkg")" in
      enabled) echo "partial"; return 0 ;;
      unknown) echo "error"; return 1 ;;
    esac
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
