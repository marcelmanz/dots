---
name: prq-review
description: Fetch a pull request's title, description, comments and diff via the prq MCP server (any forge), then review or explain it. Use when the user says "review pr", "explain pr", "what does pr N do", "prq", or gives a PR number or URL and asks what it changes.
---

# PR review

Fetch the PR with the `prq` MCP tools and analyse it. All of them take
`repo` and `id` (the PR number). `repo` is `workspace/repo`, or
`forge:workspace/repo` to pick a forge from the prq config.

## Process

1. **Extract PR number and repo from the input.**
   - If the user pastes a PR URL, parse out the repo path and number directly,
     no need to ask. Examples:
     - Bitbucket: `https://bitbucket.org/WORKSPACE/REPO/pull-requests/123`
     - GitHub: `https://github.com/OWNER/REPO/pull/123`
     - GitLab: `https://gitlab.com/GROUP/REPO/-/merge_requests/123`
   - Otherwise accept a bare PR number. If inside a git repo, derive the repo
     from `git remote get-url origin`.
   - If several forges are configured and the repo is ambiguous, prefix it
     with the forge name (`forge:workspace/repo`).
   - If the user has no PR in mind, `list_pull_requests` (with
     `involving_me: true` for "my reviews") shows the open ones.

2. **Fetch the PR.**
   - `get_pull_request` for title, description, branches, reviewers and the
     changed files with line counts.
   - `get_diff` for the diff with existing comment threads inline. Each line
     starts with its `new:N` or `old:N` anchor. It pages at 2000 lines; keep
     calling with the returned offset, or pass `path` to fetch one file.
   - `get_comments` when the discussion matters (e.g. "what's left to
     address").
   - `prepare_worktree` when the diff isn't enough and you need the full
     files, to run tests, or to grep the codebase. Read from the returned path.

3. **Answer the user's question:**
   - **"what does this PR do / explain it"** — summarise purpose, changed
     files, and key logic changes in plain language. Lead with the why (from
     the description), then the what (from the diff).
   - **"review this PR"** — check for correctness bugs, missing edge cases,
     security issues, and obvious simplifications. One finding per line:
     `file:line — issue`. Skip style nits unless glaring. Don't repeat
     points already raised in existing comment threads.
   - **"understand / walk me through"** — explain file by file what changed
     and why each change matters.

4. **Publishing the review (only when asked).**
   - Comments and approvals are visible to the team, so show the findings
     first and post only when the user says to.
   - `post_comments` with `path`, `line` and `side` taken from the diff
     anchors (`new:N` → `side: new`, `old:N` → `side: old`). Use `reply_to`
     to answer an existing thread.
   - `set_review` with `approved` or `changes_requested` only on explicit
     request.

## Notes

- If a prq tool fails with an auth error, tell the user to check the prq
  config and the forge credentials.
- If the repo can't be derived, ask the user for it in the form
  `workspace/repo` (e.g. `worldsensing/network-manager`).
- Keep the response proportional to the diff size: small diff → short answer,
  large diff → section per file or concern.
