---
name: herdr
description: Show the user something in their herdr terminal workspace. Open a file (at a line) in nvim in a split, show a commit, range or working-tree diff in nvim Diffview or difftastic, reopen an earlier Claude session in a tab (or focus it if it is still open), or open a URL or file in the browser. Use for "open X in a split", "open that file here", "show me that diff", "open it in diffview", "use difftastic", "open that session/tab again", "open it in my browser". Not for starting a new session (spin-off), reviewing a PR (review-pr) or closing this one (close-session).
---

# herdr

Everything needed for these jobs is below, so don't run `herdr … --help`. For anything else,
run `herdr --skill` once (herdr's own agent guide) instead of exploring `--help`.

## Rules

- Check `test "${HERDR_ENV:-}" = 1` first. If it fails, say this session isn't running in herdr
  and give the command for the user to run.
- My pane, tab and workspace are `$HERDR_PANE_ID`, `$HERDR_TAB_ID` and `$HERDR_WORKSPACE_ID`.
  IDs look like `w1:p3Y`. Take them from the JSON with `jq`; never cut them with a regex
  (`w1:p3Y` cut to `w1:p3` once sent an nvim command as a prompt to another Claude session).
- Only `pane run` in a pane whose foreground process is a shell. Never send text to a pane running
  nvim, Claude or anything else. A new split is always safe; to reuse one, check first:
  `herdr pane process-info --pane <id> | jq -r '.result.process_info.foreground_processes[0].name'`
  must print `zsh`.
- Keep the user's focus where it is (`--no-focus`) unless they asked to go there. Don't close panes
  or tabs you didn't open.
- Commands return JSON on stdout; errors are JSON on stderr with exit status 1.

## Open something in a split

```bash
pane=$(herdr pane split --current --direction right --cwd "$PWD" --no-focus | jq -r '.result.pane.pane_id')
herdr pane run "$pane" "<command>"
```

Use `--direction down` if the user asks or the current pane is narrow
(`herdr pane layout --pane "$HERDR_PANE_ID"`). Then say which side it opened on.

| To show | Command |
| --- | --- |
| A file at a line | `nvim +<line> <path>` |
| One commit in Diffview | `nvim -c 'DiffviewOpen <sha>^!'` |
| A branch against `next` | `nvim -c 'DiffviewOpen origin/next...HEAD'` |
| Uncommitted changes | `nvim -c 'DiffviewOpen'` |
| A commit with difftastic | `GIT_EXTERNAL_DIFF=difft git show --ext-diff <sha> -- <path>` |
| Working tree with difftastic | `GIT_EXTERNAL_DIFF=difft git diff --ext-diff -- <path>` |

Use difftastic when a unified diff pairs the wrong lines, e.g. reordered `if`/`match` branches that
look like a replaced return (`difft` is `~/bin/difft`). For a file in `dotnet/` or another nested
repo, set `--cwd` to that repo.

## Reopen an earlier Claude session

1. Find the session id by its title (`/rename` titles win over generated ones):
   ```bash
   grep -h '"type":"\(ai\|custom\)-title"' ~/.claude/projects/*/*.jsonl \
     | jq -r 'select(.type=="ai-title" or .type=="custom-title") | "\(.sessionId)\t\(.customTitle // .aiTitle)"' \
     | sort -u | grep -i '<words>'
   ```
   If several match, list them and ask which one.
2. If it is still open in a pane, focus that tab and stop:
   ```bash
   herdr pane list --workspace "$HERDR_WORKSPACE_ID" \
     | jq -r --arg s <id> '.result.panes[] | select(.agent_session.value == $s) | .tab_id'
   herdr tab focus <tab_id>
   ```
3. Otherwise open it in a new tab in the folder it ran in:
   ```bash
   cwd=$(jq -r 'select(.cwd) | .cwd' ~/.claude/projects/*/<id>.jsonl | head -n1)
   root=$(herdr tab create --workspace "$HERDR_WORKSPACE_ID" --cwd "$cwd" --label "<short title>" --focus \
     | jq -r '.result.root_pane.pane_id')
   herdr agent start <kebab-name> --kind claude --pane "$root" --timeout 60000 -- --resume <id>
   ```
   If it reports `blocked` or `agent_not_ready`, the session is waiting on a prompt (folder trust,
   for example). Never answer it; tell the user to answer it in the tab.

## Open in the browser

`xdg-open '<url or file>' >/dev/null 2>&1`. For a PR, get the URL first
(`gh pr view <n> --json url -q .url`); `gh pr view --web` can hang.
