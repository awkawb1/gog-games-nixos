#!/usr/bin/env bash
# Removes cached erosanix mkWindowsApp Wine layers under
# ~/.cache/mkWindowsApp that are no longer referenced by:
#   1. Any package exposed by this repo's flake.nix
#   2. Any launcher installed in the system/user Nix profiles
#   3. Any currently running unionfs/wine process
#
# Upstream `mkwindowsapp-tools` only drops layers whose old /nix/store
# launcher has already been garbage-collected by `nix-collect-garbage`,
# so iterating on package.nix can leave hundreds of GB of superseded
# layers behind. This script compares directly against the active flake
# and installed profiles instead.
#
# Leaves *.incomplete layers alone - use `just cleanup`
# (scripts/cleanup-failed-runs.sh) for interrupted/orphaned runs.
#
# Usage: scripts/clean-unused-layers.sh [-n|--dry-run]

set -euo pipefail

CACHE_DIR="${HOME}/.cache/mkWindowsApp"
REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DRY_RUN=0

case "${1:-}" in
  "") ;;
  -n|--dry-run) DRY_RUN=1 ;;
  -h|--help)
    cat <<'EOF'
Usage: clean-unused-layers.sh [-n|--dry-run]

Removes cached ~/.cache/mkWindowsApp layers that are not used by any
current package in this flake, any installed Nix profile launcher, or
any currently running process.

Options:
  -n, --dry-run   Show which layers would be kept/deleted without deleting
  -h, --help      Show this help message
EOF
    exit 0
    ;;
  *)
    echo "error: unknown argument '$1' (use -n/--dry-run or -h/--help)" >&2
    exit 1
    ;;
esac

if [ ! -d "$CACHE_DIR" ]; then
  echo "No cache directory at $CACHE_DIR - nothing to clean."
  exit 0
fi

declare -A KEEP_REASON=()

mark_keep () {
  local hash=$1
  local reason=$2
  [ -z "$hash" ] && return 0
  if [ -z "${KEEP_REASON[$hash]:-}" ]; then
    KEEP_REASON["$hash"]="$reason"
  else
    case ",${KEEP_REASON[$hash]}," in
      *,"$reason",*) ;;
      *) KEEP_REASON["$hash"]="${KEEP_REASON[$hash]},$reason" ;;
    esac
  fi
}

extract_launcher_hashes () {
  local launcher=$1
  local label=$2
  [ -r "$launcher" ] || return 0
  local line key val
  while IFS= read -r line; do
    key="${line%%=*}"
    val="${line#*=}"
    val="${val%\"}"
    val="${val#\"}"
    case "$key" in
      WIN_LAYER_HASH|APP_LAYER_HASH|RUN_LAYER_HASH)
        [ -n "$val" ] && mark_keep "$val" "$label"
        ;;
    esac
  done < <(grep -E '^(WIN|APP|RUN)_LAYER_HASH=' "$launcher" 2>/dev/null || true)
}

echo "Resolving layer hashes used by current flake packages..."
SYSTEM="$(nix eval --impure --raw --expr 'builtins.currentSystem')"
mapfile -t PKG_NAMES < <(
  nix eval --raw "$REPO_ROOT#packages.$SYSTEM" \
    --apply 'p: builtins.concatStringsSep "\n" (builtins.filter (n: n != "default") (builtins.attrNames p))'
)

if [ "${#PKG_NAMES[@]}" -eq 0 ]; then
  echo "error: no packages found in $REPO_ROOT#packages.$SYSTEM - aborting without deleting anything." >&2
  exit 1
fi

BUILD_TARGETS=()
for name in "${PKG_NAMES[@]}"; do
  BUILD_TARGETS+=("$REPO_ROOT#packages.$SYSTEM.$name")
done

# Build/realize all flake packages in one pass (aborts via set -e if any
# package fails to evaluate/build, preventing accidental deletion).
mapfile -t OUT_PATHS < <(nix build --no-link --print-out-paths "${BUILD_TARGETS[@]}")

for i in "${!PKG_NAMES[@]}"; do
  name="${PKG_NAMES[$i]}"
  out="${OUT_PATHS[$i]:-}"
  if [ -n "$out" ] && [ -f "$out/bin/.launcher" ]; then
    extract_launcher_hashes "$out/bin/.launcher" "flake:$name"
  fi
done

# Also protect layers used by any launcher installed in system/user Nix
# profiles (e.g. an older flake revision or unrelated erosanix apps).
PROFILE_BINS=(
  "/run/current-system/sw/bin"
  "/etc/profiles/per-user/${USER:-}/bin"
  "$HOME/.nix-profile/bin"
  "$HOME/.local/state/nix/profiles/profile/bin"
)
for pbin in "${PROFILE_BINS[@]}"; do
  [ -d "$pbin" ] || continue
  for entry in "$pbin"/*; do
    [ -L "$entry" ] || continue
    target="$(readlink -f "$entry" 2>/dev/null || true)"
    [ -n "$target" ] || continue
    case "$target" in
      /nix/store/*/bin/.launcher)
        extract_launcher_hashes "$target" "profile:$(basename "$entry")"
        ;;
    esac
  done
done

# Protect any layer currently referenced by a running unionfs/wine process.
while IFS= read -r proc_cmd; do
  for layer_dir in "$CACHE_DIR"/*/; do
    [ -d "$layer_dir" ] || continue
    h="$(basename "$layer_dir")"
    case "$proc_cmd" in
      *"$CACHE_DIR/$h"*) mark_keep "$h" "active-run" ;;
    esac
  done
done < <(ps -eo args= 2>/dev/null | grep -F "$CACHE_DIR/" || true)

format_bytes () {
  local bytes=$1
  if command -v numfmt >/dev/null 2>&1; then
    numfmt --to=iec-i --suffix=B "$bytes"
  else
    awk -v b="$bytes" 'BEGIN {
      u="B KiB MiB GiB TiB"; split(u, a, " "); i=1;
      while (b >= 1024 && i < 5) { b /= 1024; i++ }
      printf "%.1f%s\n", b, a[i]
    }'
  fi
}

layer_apps () {
  local refs_file=$1
  if [ ! -f "$refs_file" ]; then
    printf '%s' "unknown"
    return 0
  fi
  awk '
    NF {
      sub(/^\/nix\/store\/[^-]+-/, "")
      sub(/\/.*$/, "")
      if (!seen[$0]++) out = (out ? out ", " : "") $0
    }
    END { print (out ? out : "unknown") }
  ' "$refs_file"
}

kept_count=0
kept_bytes=0
del_count=0
del_bytes=0
incomplete_count=0

echo
printf "%-10s %-14s %9s  %-28s %s\n" "ACTION" "LAYER" "SIZE" "REASON" "APPS"
printf "%-10s %-14s %9s  %-28s %s\n" "------" "-----" "----" "------" "----"

shopt -s nullglob
for layer_dir in "$CACHE_DIR"/*; do
  [ -d "$layer_dir" ] || continue
  name="$(basename "$layer_dir")"

  if [[ "$name" == *.incomplete ]]; then
    incomplete_count=$((incomplete_count + 1))
    continue
  fi

  # Skip unexpected non-layer directories
  [ -f "$layer_dir/api" ] || continue

  bytes="$(du -sb "$layer_dir" | cut -f1)"
  human="$(format_bytes "$bytes")"
  apps="$(layer_apps "$layer_dir/refs")"

  if [ -n "${KEEP_REASON[$name]:-}" ]; then
    kept_count=$((kept_count + 1))
    kept_bytes=$((kept_bytes + bytes))
    printf "%-10s %-14s %9s  %-28s %s\n" "keep" "${name:0:12}" "$human" "${KEEP_REASON[$name]}" "$apps"
  else
    del_count=$((del_count + 1))
    del_bytes=$((del_bytes + bytes))
    action="delete"
    [ "$DRY_RUN" = "1" ] && action="would-del"
    printf "%-10s %-14s %9s  %-28s %s\n" "$action" "${name:0:12}" "$human" "unused" "$apps"
    if [ "$DRY_RUN" = "0" ]; then
      rm -rf "$layer_dir"
    fi
  fi
done

echo
if [ "$DRY_RUN" = "1" ]; then
  echo "Dry run: would keep $kept_count layer(s) ($(format_bytes "$kept_bytes")), would delete $del_count unused layer(s) ($(format_bytes "$del_bytes"))."
else
  echo "Done: kept $kept_count layer(s) ($(format_bytes "$kept_bytes")), deleted $del_count unused layer(s) ($(format_bytes "$del_bytes") freed)."
fi

if [ "$incomplete_count" -gt 0 ]; then
  echo "Note: skipped $incomplete_count *.incomplete dir(s) - run 'just cleanup' for interrupted runs."
fi
