#!/usr/bin/env bash
# Cleans up orphaned erosanix mkWindowsApp state left behind when a
# `nix run`/`nix build` for a Wine-based package (dragon-age-origins,
# rollercoaster-tycoon-3) gets killed or crashes mid-install/mid-run: its
# wine processes, unionfs FUSE mount, lock dir, and .incomplete cache
# layer don't get cleaned up by the parent that died.
#
# "Orphaned" = either the mount's owning unionfs process has no live
# parent anymore (reparented to init, ppid 1), or that process has
# already died/crashed outright, leaving a dead ("Transport endpoint is
# not connected") mount behind - `mountpoint`/`stat` can't see those, so
# this reads /proc/mounts directly instead. An active run still has a
# live `nix` parent and is left alone either way.
#
# Usage: scripts/cleanup-failed-runs.sh [-n|--dry-run]

set -u

CACHE_DIR="$HOME/.cache/mkWindowsApp"
DRY_RUN=0
[ "${1:-}" = "-n" ] || [ "${1:-}" = "--dry-run" ] && DRY_RUN=1

run () {
  if [ "$DRY_RUN" = "1" ]; then
    echo "  [dry-run] $*"
  else
    "$@"
  fi
}

echo "Scanning for orphaned/dead mkWindowsApp mounts..."
found_any=0

# Mount-table-driven, not process-driven: a crashed unionfs process
# leaves a dead mount in /proc/mounts with no process to find by pgrep.
while read -r mountpoint; do
  [ -z "$mountpoint" ] && continue
  found_any=1

  # The live unionfs process for this mount, if any (its last argv is
  # always the mountpoint).
  pid=$(pgrep -f "unionfs.*mkwindows" | while read -r p; do
    [ "$(ps -o cmd= -p "$p" 2>/dev/null | awk '{print $NF}')" = "$mountpoint" ] && echo "$p" && break
  done)

  if [ -n "$pid" ]; then
    ppid=$(ps -o ppid= -p "$pid" 2>/dev/null | tr -d ' ')
    if [ "$ppid" != "1" ]; then
      echo "Active mount (live parent) - skipping: $mountpoint"
      continue
    fi
    echo "Orphaned mount: pid=$pid mountpoint=$mountpoint"
  else
    echo "Dead mount (no backing process): $mountpoint"
  fi

  # Every process whose cwd is rooted under this mountpoint (services.exe,
  # wineserver, winedevice.exe, explorer.exe, the game's own exe, ...).
  pids_here="${pid:-}"
  for p in /proc/[0-9]*; do
    p=${p#/proc/}
    cwd=$(readlink "/proc/$p/cwd" 2>/dev/null) || continue
    case "$cwd" in
    "$mountpoint"*) pids_here="$pids_here $p" ;;
    esac
  done

  if [ -n "${pids_here// /}" ]; then
    echo "  killing:$pids_here"
    # shellcheck disable=SC2086
    run kill -9 $pids_here
  fi

  # Killing the unionfs process doesn't release the FUSE mount instantly
  # - retry for a few seconds rather than racing it once. A dead
  # ("Transport endpoint is not connected") mount unmounts immediately.
  if [ "$DRY_RUN" = "1" ]; then
    echo "  [dry-run] fusermount -u $mountpoint"
    echo "  [dry-run] rm -rf $(dirname "$mountpoint")"
  else
    unmounted=0
    for _ in 1 2 3 4 5; do
      if fusermount -u "$mountpoint" 2>/dev/null; then
        unmounted=1
        break
      fi
      sleep 1
    done
    if [ "$unmounted" = "1" ]; then
      rm -rf "$(dirname "$mountpoint")"
    else
      echo "  WARNING: could not unmount $mountpoint (still busy) - left in place, not removing its directory"
    fi
  fi
done < <(awk '$2 ~ /mkwindows.*\/wineprefix$/ { print $2 }' /proc/mounts)

[ "$found_any" = "0" ] && echo "  none found"

echo "Removing empty/unmounted leftover tmp dirs..."
for d in /tmp/tmp.*.mkwindowsApp /tmp/*.mkwindowsapp; do
  [ -e "$d" ] || continue
  # /proc/mounts, not `mountpoint` - a dead FUSE mount's endpoint can't
  # be stat()'d, which makes `mountpoint -q` wrongly report "not mounted".
  grep -q " $d/wineprefix " /proc/mounts && continue # still mounted, leave it
  echo "  $d"
  run rm -rf "$d"
done

if [ -d "$CACHE_DIR" ]; then
  echo "Removing abandoned .incomplete app layers..."
  for d in "$CACHE_DIR"/*.incomplete; do
    [ -e "$d" ] || continue
    hash=$(basename "$d" .incomplete)
    if pgrep -f "$hash" >/dev/null 2>&1; then
      echo "  $d (still referenced by a running process - skipped)"
      continue
    fi
    echo "  $d"
    run rm -rf "$d"
  done
fi

echo "Removing abandoned lock dirs..."
for d in /tmp/*.lock; do
  [ -e "$d" ] || continue
  hash=$(basename "$d" .lock)
  if pgrep -f "$hash" >/dev/null 2>&1; then
    echo "  $d (still referenced by a running process - skipped)"
    continue
  fi
  echo "  $d"
  run rm -rf "$d"
done

echo "Done."
