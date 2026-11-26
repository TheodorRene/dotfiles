#!/usr/bin/env bash
# ctrl+b m: jump to the tab labelled "main" (the main chat), and from there
# back to wherever you were. Bound by a [[keys.command]] in herdr/config.toml.
#
# Found by tab label, not ID, so it survives a restore that renumbers things.
# Returns to the *tab*; herdr remembers each tab's focused pane, so you land in
# the pane you left.
set -euo pipefail

herdr=${HERDR_BIN_PATH:-herdr}
here=${HERDR_ACTIVE_TAB_ID:?not run from a herdr key command}
state=${XDG_RUNTIME_DIR:-/tmp}/herdr-main-return

main=$("$herdr" tab list | jq -r '[.result.tabs[] | select(.label == "main")][0].tab_id // empty')
if [[ -z $main ]]; then
    "$herdr" notification show 'No tab labelled "main" (rename one with ctrl+b T)' >/dev/null 2>&1 || true
    exit 0
fi

if [[ $here != "$main" ]]; then
    echo "$here" >"$state"
    exec "$herdr" tab focus "$main"
fi

# Already on main: go back, if the saved tab still exists.
back=$(cat "$state" 2>/dev/null || true)
if [[ -n $back ]] && "$herdr" tab get "$back" >/dev/null 2>&1; then
    exec "$herdr" tab focus "$back"
fi
