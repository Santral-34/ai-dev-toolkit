---
description: After a release PR is merged, verify the production deploy succeeded, tag the shipped commit, publish the GitHub release, and offer to close the shipped issues
argument-hint: "[version]"
model: sonnet
allowed-tools: Read
disable-model-invocation: true
---

Tag a MERGED release. Runs after the integration→production release PR is merged, by a human or by
`/toolkit:release-auto`. Safe to run in a fresh session.

**Setup.** Read `${CLAUDE_PLUGIN_ROOT}/release/config.md`, then load and validate
`.<name>/toolkit/release.json` exactly as it says. Stop if the config is missing or invalid. Follow its
shared rules (one git/gh command at a time, never `&&`). Names: **I**, **P**, **TAG(v)**. Quote git
arguments that contain `^` (PowerShell mangles them unquoted).

Versioning disabled → STOP: "Versioning is off for this project: releases are not tagged."

## Step 1 — Find the release PR and VERSION

Argument: `$ARGUMENTS`.

- **Given:** validate it per `config.md` → VERSION. Find its PR:
  `gh pr list --base <P> --head <I> --state merged --limit 20 --json number,title,mergeCommit`, and pick
  the one whose title, read with the title pattern from `config.md`, gives VERSION. None → STOP: "No
  merged release PR titled for <TAG(VERSION)>."
- **Empty:** take the most recent merged release PR:
  `gh pr list --base <P> --head <I> --state merged --limit 1 --json number,title,mergeCommit`.
  The `--head <I>` filter skips hotfix PRs merged straight to P. Read VERSION from its title with the
  title pattern. The title does not match → STOP and show it.

→ N and VERSION.

## Step 2 — The exact merge commit

`gh pr view <N> --json mergeCommit,state,body`

`state` must be `MERGED` (else STOP: nothing shipped). Use `mergeCommit.oid` → MERGE_SHA. Never tag
`origin/<P>` HEAD: it races with anything merged after the release.

`git fetch origin <P> --tags`

MERGE_SHA must now exist locally (`git cat-file -e "<MERGE_SHA>^{commit}"`); missing → STOP and report.

`git rev-list --parents -n 1 <MERGE_SHA>` should list two parents (a merge commit). One parent → WARN:
"The release PR was squashed or rebased, not merged with a merge commit. The <P>↔<I> history is now out
of step; the next release range will show already-shipped commits." Continue: the tag is still right.

## Step 3 — Verify the production deploy succeeded

Skip when `deploy.verify` is false; say "deploy not verified (deploy.verify is false)".

`gh run list --workflow <workflows.production> --commit <MERGE_SHA> --json databaseId,headSha,conclusion,status,url`

A commit may have several runs (for example a failed manual run beside the push run):

- **Any** run with `conclusion == "success"` → the deploy shipped; continue.
- Runs exist, none succeeded, one still running → STOP: "Deploy still running; run
  `/toolkit:release-tag <TAG(VERSION)>` again once it completes."
- Runs exist, all finished, none succeeded → STOP: do not tag a broken deploy. Report each run's URL.
- **No run**: read the workflow's `on:` block
  (`git show origin/<P>:.github/workflows/<workflows.production>`). If it has a `paths:` filter, check
  whether the release touched a matching path: `git diff --name-only "<MERGE_SHA>^1" <MERGE_SHA>`.
  Untouched → INFO "no deploy ran: none of the workflow's paths changed"; continue. Touched, or no
  `paths:` filter → the run may not have registered yet: wait briefly and retry a few times, then STOP
  if still none.

## Step 4 — Tag

`git tag -l "<TAG(VERSION)>"` must be empty. If the tag exists and points at MERGE_SHA
(`git rev-list -n 1 <TAG(VERSION)>`), say it is already tagged and skip to Step 5. If it points
elsewhere → STOP.

`git tag -a "<TAG(VERSION)>" <MERGE_SHA> -m "Release <TAG(VERSION)>"`
`git push origin "<TAG(VERSION)>"`

If any workflow in `.github/workflows/` on `origin/<P>` triggers on tag pushes (`on: push: tags:`, or
`on: release:` for the next step), say which: pushing the tag or publishing the release starts it.

## Step 5 — GitHub release

Skip when `githubRelease` is false.

`gh release view "<TAG(VERSION)>"` succeeds → a release already exists: report its URL and go to
Step 6.

Release notes, first match wins:
1. The release PR body from Step 2: everything after the `<!-- toolkit:release-notes -->` line, if the
   marker exists and the text after it is not empty.
2. Otherwise, draft them: read and execute `${CLAUDE_PLUGIN_ROOT}/release/notes.md` with VERSION, over
   the range `"<MERGE_SHA>^1..<MERGE_SHA>"` (exactly what the release merged; no previous tag needed),
   and use output B. The owner may Skip.
3. Skipped, or nothing to draft from → GitHub's generated notes.

Write the notes to a temp file and run:
`gh release create "<TAG(VERSION)>" --title "<TAG(VERSION)>" --verify-tag --notes-file <file>`

For generated notes instead:
`gh release create "<TAG(VERSION)>" --title "<TAG(VERSION)>" --verify-tag --generate-notes`
(add `--notes-start-tag <PREV_TAG>` when a previous tag exists; PREV_TAG per `config.md`, ignoring the
tag just made).

The changelog entry already shipped with the release (`/toolkit:release` Step 4). Do not write it here.

## Step 6 — Close the shipped issues

The issues this release shipped are the `#NNN` references in its commit subjects:
`git log --no-merges --format=%s "<MERGE_SHA>^1..<MERGE_SHA>"`. Collect the distinct numbers, then keep
only open issues: `gh issue view <n> --json number,title,state,url` with `url` containing `/issues/`
(`gh issue view` also returns PRs) and `state == "OPEN"`.

None → say "no open issues referenced" and finish.

Otherwise list them (number and title) and AskUserQuestion: "Close these issues as shipped in
<TAG(VERSION)>?" — Close all / Let me pick / Skip. "Let me pick" → ask which, as a plain message.

For each issue to close:
- `gh issue close <n> --comment "Shipped in <TAG(VERSION)>."` (add the release URL when Step 5 made one)
- Move its project Status to the first option named like "Done" (any case), only forward, using the
  same GraphQL query and `gh project item-edit` call as Step 6 of
  `${CLAUDE_PLUGIN_ROOT}/skills/task-completed/SKILL.md` (read it for the exact query). No such
  option, not on a board, or no `project` token scope → skip and say so.

**Final report:** VERSION, merge commit (short SHA), deploy conclusion, tag pushed, GitHub release URL,
issues closed (and status moves), and any WARN from Step 2.
