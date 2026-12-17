
#!/system/bin/sh
# Google Services Toggle core logic
#
# Ownership model:
#   touched.txt contains packages this module disabled.
#   Only packages in touched.txt may be re-enabled.
#
# Performance:
#   Package state is read once before and once after each batch.
#   No full package-list queries are performed inside the package loop.

MODDIR=${0%/*}
STATE_DIR=/data/adb/google_services_toggle
DISABLED_FLAG=$STATE_DIR/disabled
TOUCHED=$STATE_DIR/touched.txt
MIGRATING=$STATE_DIR/touched.txt.migrate
FORMAT=$STATE_DIR/format
SELECTED=$STATE_DIR/selected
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

logf() {
  echo "$(date '+%Y-%m-%d %H:%M:%S') $*" >> "$LOG"
}

clean() {
  sed -e 's/#.*//' -e 's/[[:space:]]//g' -e '/^$/d' "$@" 2>/dev/null
}

# Validate raw pm list packages output.
valid_pkg_output() {
  if [ -z "$1" ]; then
    [ "$2" = "empty_ok" ]
    return
  fi

  if printf '%s\n' "$1" | grep -qv -E '^package:[a-zA-Z0-9._]+$'; then
    return 1
  fi

  return 0
}

# Read one package list.
read_pkgs() {
  OUT=$(pm list packages $1 2>/dev/null) || return 1
  valid_pkg_output "$OUT" "$2" || return 1

  [ -z "$OUT" ] && return 0

  printf '%s\n' "$OUT" | sed 's/^package://'
}

list_pkgs() {
  case "$1" in
    enabled)  read_pkgs "-e --user 0" nonempty ;;
    disabled) read_pkgs "-d --user 0" empty_ok ;;
    *) return 1 ;;
  esac
}

# Clears the snapshot so a failed load can never leave stale data behind.
clear_snapshot() {
  SNAP_ALL=""
  SNAP_ENABLED=""
  SNAP_DISABLED=""
}

# Read and validate all three package lists. Snapshot variables change only
# after every read succeeds. A failed load clears them.
load_snapshot() {
  NEW_ALL=$(read_pkgs "--user 0" nonempty) || { clear_snapshot; return 1; }
  NEW_ENABLED=$(read_pkgs "-e --user 0" nonempty) || { clear_snapshot; return 1; }
  NEW_DISABLED=$(read_pkgs "-d --user 0" empty_ok) || { clear_snapshot; return 1; }

  SNAP_ALL=$NEW_ALL
  SNAP_ENABLED=$NEW_ENABLED
  SNAP_DISABLED=$NEW_DISABLED
  return 0
}

# Answers only from a loaded snapshot. With no snapshot it returns "unknown",
# never "absent". An empty disabled list is valid, so only ALL and ENABLED
# are required to be present.
pkg_state_cached() {
  if [ -z "$SNAP_ALL" ] || [ -z "$SNAP_ENABLED" ]; then
    echo unknown
    return
  fi
  if printf '%s\n' "$SNAP_ENABLED" | grep -qx -F "$1"; then
    echo enabled
    return
  fi
  if printf '%s\n' "$SNAP_DISABLED" | grep -qx -F "$1"; then
    echo disabled
    return
  fi
  if printf '%s\n' "$SNAP_ALL" | grep -qx -F "$1"; then
    echo unknown
    return
  fi
  echo absent
}

# Fresh state query for individual operations outside batch processing.
pkg_state() {
  load_snapshot || {
    echo unknown
    return
  }

  pkg_state_cached "$1"
}

in_file() {
  [ -f "$2" ] && grep -qx -F "$1" "$2"
}

add_touched() {
  in_file "$1" "$TOUCHED" || echo "$1" >> "$TOUCHED"
}

del_touched() {
  [ -f "$TOUCHED" ] || return 0
  grep -v -x -F "$1" "$TOUCHED" > "$TOUCHED.tmp"
  mv "$TOUCHED.tmp" "$TOUCHED"
}

pkg_list() {
  EXCL=$(clean "$EXCLUDE")
  clean "$EXTRA" | sort -u | {
    if [ -n "$EXCL" ]; then
      grep -v -x -F -e "$EXCL"
    else
      cat
    fi
  }
}

# Restore one package. Used when changing the saved selection.
restore_one() {
  in_file "$1" "$TOUCHED" || return 0

  case "$(pkg_state "$1")" in
    enabled)
      del_touched "$1"
      return 0
      ;;
    absent)
      del_touched "$1"
      logf "dropped $1 from record (not installed)"
      return 0
      ;;
    unknown)
      FAIL=$((FAIL + 1))
      log "FAILED to read state of $1 (kept in record)"
      return 0
      ;;
  esac

  pm enable --user 0 "$1" >/dev/null 2>&1

  case "$(pkg_state "$1")" in
    enabled)
      del_touched "$1"
      log "enabled $1"
      ;;
    absent)
      del_touched "$1"
      logf "dropped $1 from record (not installed)"
      ;;
    *)
      FAIL=$((FAIL + 1))
      log "FAILED to enable $1 (kept in record)"
      ;;
  esac
}

# Legacy v2.1 migration.
migrate() {
  DIS=$(list_pkgs disabled) || return 1

  rm -f "$MIGRATING"
  : > "$MIGRATING" || return 1

  for pkg in $(pkg_list); do
    if printf '%s\n' "$DIS" | grep -qx -F "$pkg"; then
      echo "$pkg" >> "$MIGRATING" || {
        rm -f "$MIGRATING"
        return 1
      }
    fi
  done

  mv "$MIGRATING" "$TOUCHED" || {
    rm -f "$MIGRATING"
    return 1
  }

  logf "Migrated ownership record from v2.1"
}

init_state() {
  [ -f "$FORMAT" ] && return 0

  if [ -f "$TOUCHED" ]; then
    :
  elif [ -f "$DISABLED_FLAG" ]; then
    migrate || return 1
  else
    : > "$TOUCHED" || return 1
  fi

  echo "$FORMAT_VERSION" > "$FORMAT" || return 1
  logf "Initialized state format $FORMAT_VERSION"

  return 0
}

# Disable selected packages using one initial and one final snapshot.
disable_all() {
  if [ ! -f "$SELECTED" ]; then
    log "Run Discover and save a selection first."
    return 1
  fi

  if ! load_snapshot; then
    log "Could not read package state. Check that root access is granted."
    return 1
  fi

  FAIL=0
  ATTEMPTED=""

  for pkg in $(pkg_list); do
    case "$(pkg_state_cached "$pkg")" in
      enabled)
        ;;
      absent|disabled)
        continue
        ;;
      unknown)
        FAIL=$((FAIL + 1))
        log "FAILED to read state of $pkg"
        continue
        ;;
    esac

    # Record ownership before changing package state.
    add_touched "$pkg"
    ATTEMPTED="$ATTEMPTED $pkg"

    if pm disable-user --user 0 "$pkg" >/dev/null 2>&1; then
      am force-stop "$pkg" >/dev/null 2>&1
    fi
  done

  # No package changes need verification.
  if [ -z "$ATTEMPTED" ]; then
    touch "$DISABLED_FLAG"

    if [ "$FAIL" -gt 0 ]; then
      log "Finished with $FAIL problem(s). Tap Disable again to retry."
      return 1
    fi

    log "Google services DISABLED"
    return 0
  fi

  # One fresh snapshot verifies the entire batch.
  if ! load_snapshot; then
    FAIL=$((FAIL + 1))
    log "Could not verify package states. Ownership records were preserved."
  else
    for pkg in $ATTEMPTED; do
      case "$(pkg_state_cached "$pkg")" in
        disabled)
          log "disabled $pkg"
          ;;
        enabled)
          del_touched "$pkg"
          FAIL=$((FAIL + 1))
          log "FAILED to disable $pkg"
          ;;
        absent)
          del_touched "$pkg"
          logf "dropped $pkg from record (not installed)"
          ;;
        unknown)
          FAIL=$((FAIL + 1))
          log "UNVERIFIED $pkg (recorded, restored on Enable)"
          ;;
      esac
    done
  fi

  touch "$DISABLED_FLAG"

  if [ "$FAIL" -gt 0 ]; then
    log "Finished with $FAIL problem(s). Tap Disable again to retry."
    return 1
  fi

  log "Google services DISABLED"
}

# Enable only packages owned by this module.
# All candidates are checked against one initial snapshot.
# All attempted restores are checked against one final snapshot.
enable_all() {
  FAIL=0
  ATTEMPTED=""

  if ! load_snapshot; then
    log "Could not read package state. Ownership records were preserved."
    return 1
  fi

  for pkg in $CORE $(cat "$TOUCHED" 2>/dev/null); do
    in_file "$pkg" "$TOUCHED" || continue

    case "$(pkg_state_cached "$pkg")" in
      enabled)
        del_touched "$pkg"
        ;;
      absent)
        del_touched "$pkg"
        logf "dropped $pkg from record (not installed)"
        ;;
      unknown)
        FAIL=$((FAIL + 1))
        log "FAILED to read state of $pkg (kept in record)"
        ;;
      disabled)
        pm enable --user 0 "$pkg" >/dev/null 2>&1
        ATTEMPTED="$ATTEMPTED $pkg"
        ;;
    esac
  done

  if [ -n "$ATTEMPTED" ]; then
    if ! load_snapshot; then
      FAIL=$((FAIL + 1))
      log "Could not verify restored packages. Ownership records were preserved."
    else
      for pkg in $ATTEMPTED; do
        case "$(pkg_state_cached "$pkg")" in
          enabled)
            del_touched "$pkg"
            log "enabled $pkg"
            ;;
          absent)
            del_touched "$pkg"
            logf "dropped $pkg from record (not installed)"
            ;;
          *)
            FAIL=$((FAIL + 1))
            log "FAILED to enable $pkg (kept in record)"
            ;;
        esac
      done
    fi
  fi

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

  if ! load_snapshot; then
    echo "error"
    return 1
  fi

  for pkg in $(pkg_list); do
    case "$(pkg_state_cached "$pkg")" in
      enabled)
        echo "partial"
        return 0
        ;;
      unknown)
        echo "error"
        return 1
        ;;
    esac
  done

  echo "disabled"
}

discover() {
  CUR=$(clean "$EXCLUDE" | sort -u)

  RAW=$(pm list packages -f 2>/dev/null) || {
    echo "Could not read the installed package list." >&2
    return 1
  }

  if [ -n "$RAW" ] && printf '%s\n' "$RAW" | grep -qv -E '^package:.+=([a-zA-Z0-9._]+)$'; then
    echo "The installed package list had an unexpected format." >&2
    return 1
  fi

  printf '%s\n' "$RAW" \
    | sed 's/^package://' \
    | grep -i -E 'google|vending|gmscore' \
    | grep -v -i 'overlay' \
    | sed 's/.*=//' \
    | sort -u \
    | {
        if [ -n "$CUR" ]; then
          grep -v -x -F -e "$CUR"
        else
          cat
        fi
      }
}

set_extra() {
  FAIL=0
  NEW=" "

  for p in "$@"; do
    case "$p" in
      ""|*[!a-zA-Z0-9._]*)
        continue
        ;;
    esac

    NEW="$NEW$p "
  done

  # Restore packages removed from the selection.
  if [ -s "$TOUCHED" ]; then
    for pkg in $(cat "$TOUCHED"); do
      case "$NEW" in
        *" $pkg "*)
          ;;
        *)
          restore_one "$pkg"
          ;;
      esac
    done
  fi

  : > "$EXTRA"

  for p in $NEW; do
    echo "$p" >> "$EXTRA"
  done

  touch "$SELECTED"
  log "Saved $(clean "$EXTRA" | wc -l) package(s)"

  if [ "$FAIL" -gt 0 ]; then
    return 1
  fi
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
  status)
    status
    ;;
  has_selection)
    if [ -f "$SELECTED" ]; then
      echo "yes"
    else
      echo "no"
    fi
    ;;
  discover)
    discover
    ;;
  set_extra)
    shift
    set_extra "$@"
    ;;
  off|disable)
    disable_all
    ;;
  on|enable)
    enable_all
    ;;
  reapply)
    if [ -f "$DISABLED_FLAG" ]; then
      disable_all
    fi
    ;;
  *)
    echo "usage: $0 {status|has_selection|discover|set_extra PKG...|off|on|reapply}"
    exit 1
    ;;
esac
