#!/usr/bin/env bash
# Lock the screen with hyprlock (config: hypr/hyprlock.conf) and return only
# once it really is locked, like `swaylock -f`. Used by $mod+b (sway/config)
# and by swayidle (scripts/swayidle-lock.sh).
#
# Why a wrapper: hyprlock has no -f. Run plainly, it blocks until you unlock, so
# swayidle -w would hang; run with `&`, it returns before the lock is up, so
# the laptop can suspend first and the desktop flashes on wake. Instead, wait
# for hyprlock's own "onLockLocked called" log line (the compositor confirming
# the session lock). stdbuf: line-buffered, or the line sits in a buffer.
#
# If hyprlock doesn't start (missing, bad config), fall back to swaylock rather
# than leave the screen unlocked.
set -uo pipefail

# Already locked (idle lock, then the lid closes): nothing to do.
pidof -q hyprlock && exit 0

log=${XDG_RUNTIME_DIR:-/tmp}/hyprlock.log
# 9>&-: don't hand hyprlock any fd a caller holds (same as smk-wallpaper.sh's swaybg).
stdbuf -oL -eL hyprlock >"$log" 2>&1 9>&- &
pid=$!
disown

for _ in {1..100}; do   # up to 5 s; it takes ~0.2 s
    grep -q 'onLockLocked called' "$log" 2>/dev/null && exit 0
    kill -0 "$pid" 2>/dev/null || break
    sleep 0.05
done

# Still running but no confirmation within 5 s: leave it be; it may just be slow.
kill -0 "$pid" 2>/dev/null && exit 0

echo "lock-screen: hyprlock failed, falling back to swaylock (see $log)" >&2
exec swaylock -f -i "$(~/dotfiles/scripts/smk-wallpaper.sh current)" --scaling fill
