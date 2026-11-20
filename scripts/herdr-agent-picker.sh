#!/usr/bin/env bash
# Pick an agent with fzf and jump to it. Runs in a herdr popup
# ([[keys.command]] type = "popup" in herdr/config.toml); the popup closes when
# this exits. Agents that need you (anything not idle/working) sort first.
set -euo pipefail

herdr=${HERDR_BIN_PATH:-herdr}

pick=$(
    "$herdr" agent list | jq -r '
        .result.agents
        | sort_by(
            (if .agent_status == "idle" then 2 elif .agent_status == "working" then 1 else 0 end),
            .tab_id)
        | .[]
        | [.pane_id, .agent_status, .tab_id, .agent,
           (.terminal_title_stripped // "" | .[0:70]),
           (.cwd | sub("^" + env.HOME; "~"))]
        | @tsv' \
    | column -t -s $'\t' \
    | fzf --reverse --no-sort --prompt 'agent> ' \
        --header 'enter: jump · esc: close' \
        --preview "$herdr pane read {1} --source recent | tail -40" \
        --preview-window 'down,60%,wrap'
) || exit 0

exec "$herdr" agent focus "${pick%% *}"
