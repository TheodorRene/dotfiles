---
name: close-session
description: Archive this Claude session as a note in the Obsidian vault, remove the git worktrees it used when nothing in them would be lost, and close its own herdr tab. Use when the user says "close this session", "archive and close", "we're done here, close it", "wrap up and close", or similar. Only for ending the current session; to start one, use spin-off.
---

# Close session

Writes a short note about this session to the vault, removes the git worktrees it used that hold
nothing unsaved, then closes the herdr tab it runs in. Closing the tab ends this Claude process, so
it is the very last step: nothing printed after it is seen.

## Steps

1. **Check for unfinished work** in the session's folder and anything the session created:
   uncommitted changes (`git status --short`), a server or background command it started. If there
   is any, list it and ask whether to close anyway. Don't stop or discard anything without asking.

2. **Find the session id.** In herdr:
   ```bash
   herdr agent list | jq -r --arg p "$HERDR_PANE_ID" '.result.agents[] | select(.pane_id == $p) | .agent_session.value'
   ```
   Also note the tab label (`herdr tab get "$HERDR_TAB_ID"`) and the folder (`$PWD`).

3. **Remove the session's worktrees** when nothing in them would be lost.
   - Candidates: the worktree holding the session's folder (`git rev-parse --show-toplevel`), and
     any worktree the conversation shows it adding, entering or editing files in (usually under
     `~/dev/worktrees/`, or a smart review's `~/Documents/smart-review/<timestamp>/worktree`).
     Only consider paths that `git worktree list` shows, in `~/dev/impero` and in
     `~/dev/impero/dotnet` (a separate repo: `git -C ~/dev/impero/dotnet worktree list`).
   - Never touch a main checkout (the first line of `git worktree list`: `~/dev/impero`,
     `~/dev/impero/dotnet`) or the harness's `.claude/worktrees/agent-*`.
   - Remove one only if both hold:
     - `git -C <wt> status --porcelain --ignored` shows nothing, or only `!!` lines for build output
       and dependencies (removal deletes ignored files too).
     - `git -C <wt> log --oneline HEAD --not --remotes` is empty, or HEAD is the head commit of a PR
       (`headRefOid` from `gh pr view <branch>`, or from the smart review's `pr.json`). Git itself
       doesn't protect commits on a detached HEAD.
   - Remove with `git -C <repo> worktree remove <wt>`, then `git -C <repo> worktree prune`. Never
     `--force`; if git refuses, keep the worktree. Delete its branch with `git branch -d` only if
     its PR is merged (`gh pr view <branch> --json state`): `-d` alone also deletes a branch that
     is merely pushed.
   - If the session's folder is in a worktree to remove, leave that one for step 6; nothing can run
     from a deleted folder.
   - Note each kept worktree with its branch (or detached commit) and the reason: uncommitted
     changes, unpushed commits, commits on no branch.

4. **Write the note** to `~/Documents/inner-sanctum/claude-sessions/<YYYY-MM-DD>-<short-name>.md`
   (create the folder if needed; add `-2` and so on if the name exists). Match the vault style:
   ```markdown
   ---
   id: <YYYY-MM-DD>-<short-name>
   aliases: []
   tags: [claude-session]
   ---

   # <Tab label or topic>

   - Date: <YYYY-MM-DD>, folder: `<folder>`
   - Resume: `cd <folder> && claude --resume <session-id>` (transcripts are deleted after 30 days
     unless `cleanupPeriodDays` is raised)

   ## Outcome
   <two to four plain sentences: what was asked, what was found or done, decisions made>

   ## Worktrees kept
   - `<path>` (`<branch>` or detached at `<sha>`): <reason>

   ## Follow-ups
   - [ ] <open items, if any>
   ```
   Write it for the user reading it weeks later: facts and results, no tool names or agent jargon.
   Leave out secrets and tokens. Drop the worktrees section if none were kept. If step 3 removes
   the session's folder, start the resume line with
   `git -C <repo> worktree add <folder> <branch or commit> &&`.

5. **Say goodbye briefly**, before closing; the user can't see anything after the next step. Give
   the note's path, the worktrees removed (including the one step 6 removes) and branches deleted,
   and the worktrees kept with the reason.

6. **Close the tab:**
   ```bash
   herdr tab close "$HERDR_TAB_ID"
   ```
   If step 3 left the session's own worktree for now, remove it in the same command, from outside
   it, so a failed removal leaves the tab open with the error:
   ```bash
   cd ~ && git -C <repo> worktree remove <wt> && git -C <repo> worktree prune && herdr tab close "$HERDR_TAB_ID"
   ```
   Put `git -C <repo> branch -d <branch> &&` before `herdr` if step 3 said its branch goes too.
   If `HERDR_ENV` is not `1`, the session isn't running in herdr: leave out `herdr tab close` and
   tell the user to close the terminal themselves.
