---
description: Set up this project's tooling folder (.<name>/), route plugin output into it, and commit the result on a branch
argument-hint: "[folder-name]"
model: sonnet
allowed-tools: Read
disable-model-invocation: true
---

Set up the project's tooling folder `.<name>/`, the one hidden folder that holds everything plugins
produce for this project. Safe to re-run. Run one command at a time, never chain with `&&`.

The folder name is `$ARGUMENTS` when given. Ask the owner with AskUserQuestion wherever a step says ask.

Never silently rewrite existing `CLAUDE.md` rules, and never push or open a PR without asking.

## Step 1 — Repo root and existing setup

Find the repo root: `git rev-parse --show-toplevel`. Work from there for every step.

If `CLAUDE.md` already has a line matching `^@\.([a-z0-9][a-z0-9._-]*)/settings\.md[[:space:]]*$`
(ignore a trailing CR), this is a re-run: the name is that folder, skip Step 2, and later steps change
only what is missing.

## Step 2 — Name

1. If `$ARGUMENTS` is given, that is the name. Do not ask.
2. Otherwise pick a default, in this order:
   - an existing hidden folder at the repo root that holds `superpowers/` or `scripts/`;
   - the GitHub repo name in lowercase: `gh repo view --json name -q .name`;
   - the repo folder name in lowercase.
3. Ask once for the folder name, offering the default. An empty answer takes the default.

Strip a leading dot from the answer. Validate it against `^[a-z0-9][a-z0-9._-]*$`. If it fails, say
why and ask again. The folder is `.<name>/`.

## Step 3 — Branch

1. Run `git status --porcelain --untracked-files=no`. Any tracked change other than
   `.claude/settings.json` means STOP and tell the owner to commit or stash first. That one file is
   expected: installing the plugin at project scope just modified it, and init commits it.
2. Get the current branch: `git branch --show-current`.
   - Already `chore/toolkit-init`: continue on it without asking.
   - Otherwise, if `chore/toolkit-init` exists (`git branch --list chore/toolkit-init`): ask whether to
     switch to it or stop.
   - Otherwise: `git switch -c chore/toolkit-init`.

## Step 4 — Settings file

Read `${CLAUDE_PLUGIN_ROOT}/init/settings.template.md`. Replace every `{{FOLDER}}` with the name.

- If `.<name>/settings.md` does not exist, create the folder and write the file.
- If it exists, show a diff between it and what the template would produce. Write only on approval.
  If they are identical, say so and move on.

## Step 5 — Import line

Make sure `CLAUDE.md` contains the line `@.<name>/settings.md` on its own line, exactly once.

- No `CLAUDE.md`: create one containing a `# <repo folder name>` heading, a blank line, then the line.
- Line already present: skip.
- Otherwise append it after the first heading block (the first heading and the paragraph under it),
  with a blank line either side. Do not ask. The owner ran init.

## Step 6 — Ignore entry

Add `/.superpowers/` to `.gitignore` (create the file if missing) when no line equals it. Keep the
file's existing line endings.

## Step 7 — Link

1. If `.superpowers` is a real folder, not a link (`[ -L .superpowers ]` is false and
   `[ -d .superpowers ]` is true), move its contents into `.<name>/.superpowers/`. Create the target
   first, move entries one at a time, never overwrite an existing target entry (report conflicts and
   stop), then remove the emptied folder.
2. Run `bash "${CLAUDE_PLUGIN_ROOT}/hooks/ensure-links" "<repo root>"`. Empty output means success. A
   line starting `toolkit:` is a problem: show it to the owner.
3. Check `[ -L .superpowers ]`. If it is not a link, report that plainly.

## Step 8 — Overlap

Search `CLAUDE.md` for existing location rules: `docs/superpowers`, `superpowers/specs`,
`superpowers/plans`, `.superpowers`. Ignore the import line itself. Quote each hit with its line
number. If there are hits, ask whether to remove the inline copy now that `settings.md` covers it.
Remove only what the owner approves. With no hits, say so.

## Step 9 — Commit

1. Stage only what init created or changed: `.<name>/settings.md`, `CLAUDE.md`, `.gitignore`, and
   `.claude/settings.json` if modified. Add each path in its own `git add`. Include the moved files
   under `.<name>/.superpowers/` only if Step 7 moved any.
2. Run `git status --porcelain`. If nothing is staged, say "nothing to commit" and skip to the
   questions. Otherwise commit with a one-line message in the project's style (check `git log -5
   --format=%s`), for example `chore: set up .<name> tooling folder`.
3. Ask, separately, whether to push the branch and whether to open a PR into the project's integration
   branch. Do neither without a yes.

Finish with a short summary: the folder, what was written or skipped, the link status, and the commit.
