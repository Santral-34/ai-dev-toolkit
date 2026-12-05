---
description: Controlled release — readiness gate, version, release notes, changelog, open the integration→production PR, then stop
argument-hint: "[version]"
model: sonnet
allowed-tools: Read
disable-model-invocation: true
---

Run the CONTROLLED release path: prepare everything and OPEN the release PR (integration → production),
then STOP so a human merges it. Do NOT merge the release PR and do NOT tag. Merging the release PR
ships to production.

**Setup.** Read `${CLAUDE_PLUGIN_ROOT}/release/config.md`, then load and validate
`.<name>/toolkit/release.json` exactly as it says. Stop if the config is missing or invalid. Follow its
shared rules: one git/gh command at a time (never `&&`), compare `origin/*` refs, temp files in the OS
temp directory. Names: **I**, **P**, **TAG(v)** as `config.md` defines them.

Where this command says "read and execute" another file, read it and follow its steps. Do not
duplicate its logic here.

**Optional argument**, a target version: `$ARGUMENTS`. When non-empty and versioning is enabled,
validate it per `config.md` and use it in Step 2 instead of asking.

Two entries skip the normal flow. Check them first:

- **Resume an open release PR** (below): a prepared release PR is already open, for example after a
  stop in Step 5b, after `/toolkit:release-auto` stopped, or to re-confirm an irreversible change after
  a push to I removed the label.
- **Confirm a merged PR after a refused deploy** (at the end, only when `riskCheck` is set): the owner
  asks to recover from a production deploy refused by the project's risk gate, or to confirm a hotfix
  PR. It runs on its own; skip Steps 1–6.

## Resume an open release PR

Only when versioning is enabled, and no version argument was given (an argument means: start a
release for that version). Before Step 1, run `git fetch origin <P> <I> --tags`, then check all of
these:

- `gh pr list --base <P> --head <I> --state open --json number,title` → exactly one PR whose title
  matches the `releasePr.title` pattern (see "Reading the version from a release PR title" in
  `config.md`) → N and VERSION.
- Changelog style is not `none` → the changelog file on `origin/<I>` already documents VERSION (a
  `## [<VERSION>]` heading, or a `` `<TAG(VERSION)>` `` table cell): `git show origin/<I>:<file>`.
- `git tag -l "<TAG(VERSION)>"` is empty (not shipped yet).

All hold → this is a resume. Tell the owner "Resuming open release PR #<N> (<TAG(VERSION)>). To
release a different version, close that PR first." Run Step 1, **skip Steps 2–4** (the version, notes
and changelog entry already exist), run Step 5 to refresh the PR (and the risk report, when
`riskCheck` is set), then Step 5b, then Step 6. Any check fails → not a resume: run the normal flow
from Step 1.

If commits landed on I since the release notes were written, list them and say the notes do not
cover them; the owner can edit the PR body.

In Step 1, check 4 (open release PR) WARNs and check 7 may WARN; that is this state, not a problem. In
Step 5 there is no fresh release notes body: keep the one in the PR. Read the current body
(`gh pr view <N> --json body -q .body`); the release notes are everything after the
`<!-- toolkit:release-notes -->` line. If that marker is missing, show the body to the owner and ask
which part is the release notes.

## Step 1 — Readiness gate

Note where you are, so Step 4 can return: `git branch --show-current` → ORIG_BRANCH. Empty (a detached
HEAD) → note `git rev-parse HEAD` as ORIG_SHA instead, and return with `git switch --detach <ORIG_SHA>`.

Read and execute `${CLAUDE_PLUGIN_ROOT}/commands/release-check.md` (no version argument).

- Any FAIL → STOP and report. One exception: the only FAIL is check 14 with exit 2 (an irreversible
  change not yet confirmed). Then continue: the confirmation happens in Step 5b, once the release PR
  exists.
- WARN only (or that one FAIL plus WARNs) → show the warnings and ask whether to continue.
- All PASS/INFO → continue.

## Step 2 — Version

Skip this step when versioning is disabled.

- Find PREV_TAG with the "Previous tag" rule in `config.md`. None → this is the project's first
  versioned release: say so.
- Show the commits the release carries: `git log origin/<P>..origin/<I> --no-merges --oneline`.
- If the argument gave a version, use it. Otherwise AskUserQuestion "What kind of release?" with
  options computed from PREV_TAG: Patch (X.Y.Z+1), Minor (X.Y+1.0), Major (X+1.0.0), Custom. With no
  PREV_TAG, offer 1.0.0 and Custom. State the convention as guidance only: MAJOR = breaking or
  architectural, MINOR = feature, PATCH = fix. The human decides; do not auto-detect.
- Validate VERSION per `config.md`.
- Verify it is free, as release-check check 6 does: `git tag -l "<TAG(VERSION)>"` is empty, and the
  changelog on `origin/<I>` (`git show origin/<I>:<changelog.file>`) does not already document it. Tag exists → STOP. Documented but untagged → STOP and say
  the version collides with an existing changelog entry; pick a higher version.

## Step 3 — Release notes

Read and execute `${CLAUDE_PLUGIN_ROOT}/release/notes.md` with VERSION. Capture SUMMARY (A), the
release notes body NOTES (B) and the changelog entry (C, when produced). If the owner Skips, ask
whether to continue without notes; on yes, NOTES is empty and SUMMARY is written by you from the
commit list and shown to the owner.

## Step 4 — Changelog entry

Skip when `changelog.style` is `none`, versioning is disabled, or Step 3 produced no entry.

The entry must reach production WITH the release, so it lands on I first.

**`changelog.delivery: "pr"`** (default):

`git fetch origin <I>`
`git switch -c docs/changelog-<TAG(VERSION)> origin/<I>`

Edit `changelog.file`:
- `keep-a-changelog`: insert the new section directly below `## [Unreleased]` (keep that heading, now
  emptied of the entries you moved), and add or update the compare links at the bottom if the file
  uses them.
- `table-row`: add the row as the LAST row of the table. If the table is malformed (a blank line
  splitting it, rows out of order), normalise it: remove the stray blank line, order rows by version
  ascending.

`git add <changelog.file>`
`git commit -m "docs: changelog for <TAG(VERSION)>"` (follow the project's commit rules in `CLAUDE.md`)
`git push -u origin docs/changelog-<TAG(VERSION)>`

Write a one-line body to a temp file, then:
`gh pr create --base <I> --head docs/changelog-<TAG(VERSION)> --title "docs: changelog for <TAG(VERSION)>" --body-file <file>`

Return to where you started (ORIG_BRANCH or ORIG_SHA), so the merge below can delete the docs branch.

Wait for its checks: `gh pr checks <docs-PR> --watch`. Checks can take a few seconds to register; if
none are reported yet, wait briefly and retry a few times. If the watch is cut off, poll
`gh pr checks <docs-PR>` with pauses. No checks configured → continue. Any check fails → STOP and
report.

Merging needs the owner's go (`config.md`): AskUserQuestion "Merge changelog PR #<docs-PR> into
<I> and delete its branch?" — Merge / Stop. On Merge:
`gh pr merge <docs-PR> --squash --delete-branch` (a one-commit PR, so squash and merge give the same
change; use `--merge` instead if the project's `CLAUDE.md` asks for merge commits into <I>). On Stop:
STOP and report; the release PR is not opened.

**`changelog.delivery: "commit"`**: commit on a detached HEAD and push it to I, so this works even
when I is checked out in another worktree:

`git fetch origin <I>`
`git switch --detach origin/<I>`

Edit the file as above, then:
`git add <changelog.file>`
`git commit -m "docs: changelog for <TAG(VERSION)>"`
`git push origin HEAD:<I>`

A rejected push (branch protection, non-fast-forward) → return to where you started and STOP; never
force-push.

**Both:** return to where you started (ORIG_BRANCH or ORIG_SHA), then `git fetch origin <I>`. If a
local branch I exists and is behind, say so; do not reset it.

## Step 5 — Open the release PR

`git fetch origin <P> <I>`

**Risk report** (only when `riskCheck` is set): re-run it on the range the PR will carry (Step 4 moved
I). Resolve the range exactly as release-check check 14 does (LAST_OK, the same refs and flags, the
same RANGE NOTE), but pass `--markdown` instead of `--staging`. Its stdout, verbatim → RISK_MD; its
exit code → RISK_EXIT. Exit 1 → STOP and report. Exit 0 or 2 → continue.

**Title**: `releasePr.title` with `{tag}` → TAG(VERSION), `{version}` → VERSION, `{summary}` → SUMMARY.
Keep it plain ASCII (no em dashes or smart quotes): some Windows shells corrupt non-ASCII command-line
arguments.

**Body**, written to a temp file outside the repo (it may contain backticks; never pass it with a
double-quoted `--body`):

```
<RISK_MD, when riskCheck is set>
<RANGE NOTE on its own line, if any>

<!-- toolkit:release-notes -->
<NOTES>
```

The marker line is always present: `/toolkit:release-tag` reads the release notes from below it.

Check for an open release PR: `gh pr list --base <P> --head <I> --state open --json number,url`.
- One exists → `gh pr edit <N> --title "<title>" --body-file <file>`.
- Otherwise → `gh pr create --base <P> --head <I> --title "<title>" --body-file <file>`.

Capture N and its URL. The PR tracks the I ref, so a changelog entry merged in Step 4 is included.

## Step 5b — Confirm irreversible changes

Only when RISK_EXIT is 2. Otherwise skip to Step 6.

1. Show the owner RISK_MD's `## Risk:` and `Irreversible:` lines and every irreversible finding,
   verbatim.
2. If `irreversible.backupReminder` is set, show it. An irreversible change is not undone by rolling
   the app back.
3. Ask them to type exactly `confirm <TAG(VERSION)> irreversible` (versioning disabled:
   `confirm PR #<N> irreversible`), with the values substituted. Ask as a plain message and wait for
   the reply. Never offer the phrase as a selectable option, never accept Y/N. Only an exact,
   character-for-character match counts.
4. Anything else → STOP without labelling: "Confirmation did not match — no label added. The risk check
   will refuse PR #<N> until you run `/toolkit:release` again and confirm." (That re-run takes the
   Resume an open release PR entry.)
5. On a match:
   - If `riskCheck.prWorkflow` is set, first let any pending label revocation finish, or it strips the
     new label: `gh pr view <N> --json headRefOid` → HEAD_SHA, then poll
     `gh run list --workflow <prWorkflow> --commit <HEAD_SHA> --json databaseId,status` until every run
     is `completed` (none yet → wait briefly and retry a few times).
   - `gh pr edit <N> --add-label <riskCheck.approvalLabel>`
   - Verify: `gh pr view <N> --json labels` lists it. If not → STOP and report.
   - Tell the owner: any later push to I (the release PR's head), or closing and reopening the PR, may
     remove the label (if the project's workflow revokes it), and `/toolkit:release` must then be run
     again to re-confirm. Never add the label by hand.

## Step 6 — STOP

Print:
> Release PR #<N> is open: <url>
> Review it, then merge with a **merge commit, not squash** (GitHub may default to squash from daily
> PRs; squashing a release corrupts the <P>↔<I> history).

Versioning enabled, also print:
> After the production deploy succeeds, run `/toolkit:release-tag <TAG(VERSION)>`.

Versioning disabled, print instead:
> Versioning is off: there is nothing to tag after the merge.

If Step 5b added the label, also print:
> Irreversible change confirmed: `<approvalLabel>` is on the PR. A push to <I> before the merge may
> remove it — run `/toolkit:release` again to re-confirm.

Do NOT merge the release PR. Do NOT tag.

## Confirm a merged PR after a refused deploy

A standalone entry: skip Steps 1–6. Only when `riskCheck` is set and `workflows.production` is set.
Use it when a production deploy run failed at the project's risk gate step, and for a **hotfix PR**
(no VERSION, so its irreversible change is confirmed by PR number). This is the one place the label is
added outside the release flow. Never add it any other way.

1. **Find the refused run and read its report.**
   - `git fetch origin <P>`
   - `gh run list --workflow <workflows.production> --branch <P> --status failure --limit 1 --json databaseId,headSha,url`
     → RUN_ID, RUN_SHA.
   - RUN_SHA must equal `git rev-parse origin/<P>`. If not, a newer push exists: check
     `gh run list --workflow <workflows.production> --branch <P> --limit 1 --json databaseId,headSha,status,conclusion`,
     and STOP if that newest run is not a failure on `origin/<P>`.
   - `gh run view <RUN_ID> --json jobs` → find the failed step. If it is not a risk or irreversible-change
     gate step → STOP: this is not a refused change, and no label helps.
   - Read the failed step's log: `gh run view <RUN_ID> --log-failed`. Show the owner the `Risk:` and
     `Irreversible:` lines, every irreversible finding verbatim, and the verdict.
   - The verdict names the PR that lacks the label → continue with that N. No merged PR for the commit
     (a direct push) → STOP: the change must reach P through a PR. A failure no label unlocks, or a
     refusal about the diff base → STOP; re-running the workflow (`gh run rerun <RUN_ID>`) may be all
     that is needed.
   - For a hotfix PR that is still open, skip this step: N is the hotfix PR.
2. **Backup.** If `irreversible.backupReminder` is set, show it.
3. **Ask for the phrase** `confirm PR #<N> irreversible`, with N substituted, as a plain message. Only an
   exact match counts. Anything else → STOP without labelling: "Confirmation did not match — no label
   added. The production deploy will keep refusing."
4. **Label the PR.** For a still-open hotfix PR, first wait for pending label revocation as Step 5b
   does. Then `gh pr edit <N> --add-label <riskCheck.approvalLabel>`. Verify with
   `gh pr view <N> --json labels`. Not listed → STOP and report.
5. **Re-run the refused deploy:** `gh run rerun <RUN_ID>`. Watch it as `/toolkit:release-auto` Step 5
   does, and report the conclusion. For a still-open hotfix PR there is no run yet: stop after step 4.
