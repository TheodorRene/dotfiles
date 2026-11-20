#!/usr/bin/env bash
# Toggle a floating herdr scratchpad terminal (app_id=scratch-herdr).
# First press launches it (placed/shown by the for_window rule in sway/config);
# later presses show/hide it.
set -uo pipefail

if swaymsg -t get_tree \
   | jq -e '[recurse(.nodes[]?, .floating_nodes[]?) | select(.app_id=="scratch-herdr")] | length > 0' \
   >/dev/null 2>&1; then
  swaymsg '[app_id="scratch-herdr"] scratchpad show'
else
  # Full path: sway's PATH has no ~/.local/bin, so a bare `herdr` is not found.
  exec alacritty --class scratch-herdr -e "$HOME/.local/bin/herdr"
fi
