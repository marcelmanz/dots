# AGENTS.md

## Comments

- Don't add comments unless asked. Keep the ones already there.
- Write for the developer reading the code later: the non-obvious fact,
  constraint or contract. Never narrate what the code does.
- No implementation details either, unless they help understanding: skip
  mechanism, and skip what the code deliberately doesn't do.
- One line whenever possible.
- If a name can carry the meaning, name it instead of commenting it.
- Comments are for what the code can't say: a link to an external schema,
  spec or API doc the code must match, a workaround with the upstream issue
  link, or a constraint from outside the codebase.

Bad:

```ts
// Loop over the devices and keep only the online ones
const result = devices.filter((d) => d.status === "online");
```

Good:

```ts
const onlineDevices = devices.filter((device) => device.status === "online");
```

Good, the comment links what the code must match:

```ts
// https://docs.github.com/en/rest/pulls/pulls#list-pull-requests
type PullRequest = { number: number; head: { ref: string } };
```

## Code

- Minimal diffs. No drive-by refactors.
- Don't rename identifiers unless asked.
- Descriptive names.
- Match the formatting and idiom of the surrounding code.
- No emojis in code or docs.
- If the project has a flake.nix, use `nix develop` to run commands.
- Check for a Makefile, Justfile or variants to see if there are already
  commands set up.

## Writing

- In Markdown and other prose files, hard-wrap lines at 80 characters.
- Keep paragraphs short, one or two sentences, with a blank line between
  them. Don't pack several ideas into one long paragraph.
- Don't break URLs or table rows to fit the limit.

## Responses

- Lead with the answer or the result. No recap of the steps taken.
- Only what I need to understand the change or learn something new. Leave out
  session history ("first I tried X, then Y").
- Short sentences, plain words. No headers or tables for short answers.

## Changelog, commits, PRs

- Write for the next developer: what changed and why, in one line.
- No file names, function names or mechanism unless the reader needs them.
- Nothing about the session or how the change was found.
- Commit subjects: `scope: lowercase summary`, e.g.
  `ironbar: add keyboard and headset battery modules`.

Bad:

```markdown
- Refactored `useDeviceQuery` to memoize the selector via `useCallback` and
  added a `staleTime` of 30s so the dashboard no longer refetches on every
  render, which was discovered while debugging the flicker issue.
```

Good:

```markdown
- Dashboard no longer refetches device data on every render.
```

## Git

- Never commit. Leave changes staged or in the working tree and let me commit.
- Write the commit message when asked, but don't run `git commit`.
