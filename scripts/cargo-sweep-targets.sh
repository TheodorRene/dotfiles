#!/usr/bin/env bash
# cargo-sweep-targets.sh — delete Rust build artifacts not used for DAYS days
# from the impero checkout (local `target`, Docker `target_docker`) and every
# worktree under ~/dev/worktrees. Incremental caches pile up on every branch
# switch and are never pruned by cargo itself.
#
# cargo-sweep goes by fingerprints and misses most of debug/incremental: on
# 2026-12-18 it found 13 GB to clean while 141 GB of incremental sessions
# hadn't been touched in a week. So session dirs older than DAYS are removed
# directly as well; cargo recreates one from scratch if it's ever needed.
#
# Usage: cargo-sweep-targets.sh [DAYS] [--dry-run]   # DAYS defaults to 14
set -uo pipefail

DAYS="${1:-14}"
shift || true
dry=
for arg; do [ "$arg" = --dry-run ] && dry=1; done
NIX=/nix/var/nix/profiles/default/bin/nix

for backend in "$HOME/dev/impero/backend" "$HOME"/dev/worktrees/*/backend; do
  [ -f "$backend/Cargo.toml" ] || continue
  for target in target target_docker; do
    [ -d "$backend/$target" ] || continue
    # cargo-sweep finds the dir through `cargo metadata`, which honours CARGO_TARGET_DIR
    CARGO_TARGET_DIR="$backend/$target" \
      "$NIX" shell nixpkgs#cargo-sweep nixpkgs#cargo \
      -c cargo-sweep sweep --time "$DAYS" "$@" "$backend"

    inc="$backend/$target/debug/incremental"
    [ -d "$inc" ] || continue
    mapfile -d '' old < <(find "$inc" -mindepth 2 -maxdepth 2 -type d -mtime +"$DAYS" -print0)
    [ ${#old[@]} -gt 0 ] || continue
    size=$(du -sch "${old[@]}" | tail -1 | cut -f1)
    if [ -n "$dry" ]; then
      echo "[INFO] Would remove: $size in ${#old[@]} incremental sessions from \"$inc\""
    else
      rm -rf "${old[@]}"
      find "$inc" -mindepth 1 -maxdepth 1 -type d -empty -delete
      echo "[INFO] Removed: $size in ${#old[@]} incremental sessions from \"$inc\""
    fi
  done
done
