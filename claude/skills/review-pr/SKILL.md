---
name: review-pr
description: Start a review of someone's pull request in its own herdr tab. Opens a new tab, starts a Claude session there (optionally on another model, e.g. "a Fable session") and has it run /smart-review on the PR, or a plain review that replies with a verdict and a list of issues, then returns straight away. Use when the user says "review this PR", "review #4560", "review <GitHub PR link>", "review sc-12345", "spin off a review", "normal review, not the skill", "what's your take, merge or not" or similar. Do not use for reviewing the user's own uncommitted changes or current branch; that is /smart-review in this session.
---

# Review PR

This session only launches the review. The new session in the new tab does the review and answers
follow-up questions about it.

## Steps

1. **Check herdr.** `test "${HERDR_ENV:-}" = 1`. If it fails, say this session is not running in
   herdr and stop.

2. **Resolve the PR** from whatever the user gave (link, `#123`, `123`, branch name):
   ```bash
   gh pr view <ref> --json number,title,url,author,isDraft
   ```
   For a Shortcut reference (`sc-12345`), find the PR with
   `gh pr list --state open --search "sc-12345" --json number,title,url,author`. If that finds
   none or several, ask which one. For an `impero_legacy` PR, run the new session in `dotnet/`.

3. **Pick the mode, model and posting** from the user's words. Don't ask; use the defaults.
   - **Mode.** Default **smart**: the `/smart-review` HTML page. **Plain** when the user says
     "normal", "plain" or "local review", "not the skill", "your take" or "list of issues".
   - **Model.** Default: none (the session's default). If the user names one ("a Fable session"),
     pass the alias to Claude: `-- --model fable` (also `opus`, `sonnet`).
   - **Post.** Only when the user asks for a comment on the PR. Plain mode only; in smart mode,
     tell the user to ask the review tab to post.

4. **Check for an existing review.** `herdr agent list`. If an agent named `pr-<number>` is live,
   focus it (`herdr agent focus pr-<number>`), tell the user and stop.

5. **Open a tab and start Claude in it.** Keep the user's focus where it is.
   ```bash
   root=$(herdr tab create --workspace "$HERDR_WORKSPACE_ID" --cwd "$PWD" --label "#<number> <author login>" --no-focus \
     | jq -r '.result.root_pane.pane_id')
   herdr agent start pr-<number> --kind claude --pane "$root" --timeout 60000 [-- --model <alias>]
   ```
   Do not split the current pane.

6. **Send the review prompt** and wait only until the agent starts working, not until it finishes.
   Smart mode:
   ```bash
   herdr agent prompt pr-<number> "/smart-review --pr <url>" --wait --until working --until blocked --timeout 15000
   ```
   Plain mode: put the prompt in a variable through a quoted heredoc, then send `"$prompt"` the
   same way. Leave out the last paragraph unless the user asked for a comment.
   ```bash
   prompt=$(cat <<'EOF'
   Review PR <url> (<title>, by <author>). Read the description, the diff (`gh pr diff <n>`) and
   enough surrounding code to judge it; for more than the diff, use a plain `git worktree add` of the
   PR head under ~/dev/worktrees, and remove it when done. Don't use the smart-review skill and
   don't produce HTML.

   Reply in the terminal: a one-line verdict (merge / don't merge / needs a closer look), then
   numbered findings as `file:line`, each marked blocking or nit, with one or two sentences on
   what goes wrong. Only findings you would defend to the author; if nothing blocks, say so. Don't
   pad the list.

   Then post the review as one comment with `gh pr comment <n> --body-file <file>`. Start it with
   "Automated review by Theodor's Claude agent, not by Theodor." Show me the comment's URL.
   EOF
   )
   ```
   If it reports `blocked`, the new session is waiting on a prompt (folder trust, permissions);
   tell the user to answer it in the tab.

7. **Reply in one or two lines**: the PR (number, title, author), the tab label, and the mode and
   model if not the defaults. Do not poll the agent or wait for the review; in smart mode the new
   session opens the page in the browser when it is done.
