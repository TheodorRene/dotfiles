---
name: spin-off
description: Start a separate Claude session in its own herdr tab for a task that shouldn't block this one, and return straight away. Use when the user says "spin off a session for …", "start a new session in ~/dotfiles to look at …", "open a tab and investigate …", "have another agent check …", or reports a side problem (a crash, a broken tool) they want looked at elsewhere. Not for PR reviews; that is review-pr.
---

# Spin off

This session only launches the new one. The new session does the work and answers follow-up
questions in its own tab.

## Steps

1. **Check herdr.** `test "${HERDR_ENV:-}" = 1`. If it fails, say this session is not running in
   herdr and stop.

2. **Work out these** from the user's message, and ask only if one is missing:
   - **Folder** for the new session (e.g. `~/dotfiles`). Default to `$PWD` when the task is about
     this repo.
   - **Name**: two or three words for the tab label ("waybar crash"). The agent name is the same in
     kebab case (`waybar-crash`).
   - **Task**: what the new session should find out or do.
   - **Model**, only if the user names one ("a Fable session"): the alias for Claude's `--model`
     (`fable`, `opus`, `sonnet`).

3. **Check for an existing session.** `herdr agent list`. If an agent with that name is live, focus
   it (`herdr agent focus <name>`), tell the user and stop.

4. **Write the brief.** The new session knows nothing about this conversation, so the prompt has to
   stand on its own:
   - The task, with what is already known: times, error messages, what was tried, file paths.
   - What to report back, e.g. the cause and a proposed fix.
   - Ground rules that fit the task: explain before changing anything, ask before restarting
     services or running anything destructive, don't commit or push unless asked. In
     `~/dotfiles`, add that the repo is public.
   - Don't restate rules the new session loads anyway from AGENTS.md, CLAUDE.md files and memory
     (e.g. "dotnet/ is gitignored", "big picture first", "never `just test` with the stack up").
     Only rules specific to this task.

   Keep it to a few sentences. Don't pass on conclusions as facts; say what is a guess.

5. **Open a tab, start Claude, then send the brief.** Keep the user's focus where it is; do not split
   the current pane. Put the brief in a variable through a quoted heredoc so quotes in it survive.
   ```bash
   brief=$(cat <<'EOF'
   <brief>
   EOF
   )
   herdr tab create --workspace "$HERDR_WORKSPACE_ID" --cwd <folder> --label "<Name>" --no-focus
   herdr agent start <name> --kind claude --pane <.result.root_pane.pane_id> --timeout 60000 [-- --model <alias>]
   herdr agent prompt <name> "$brief" --wait --until working --until blocked --timeout 15000
   ```
   Pass only `--model` after `--`, never the brief: start then waits until the session is ready
   again, i.e. until the task is finished, and this session is stuck meanwhile.

   If either command reports `blocked` (or `agent_not_ready … blocked`), the new session is waiting
   on a question in the tab, such as the folder trust prompt or a permission prompt. Never answer
   it; tell the user to answer it in the tab.

   Start in a folder the user has already trusted (a project folder such as `~/dotfiles` or a repo).
   Claude Code asks the trust question every time in the home directory, so don't use `~` itself.

6. **Reply in one or two lines**: the tab label and what the session is doing. Do not poll the agent
   or wait for its result.
