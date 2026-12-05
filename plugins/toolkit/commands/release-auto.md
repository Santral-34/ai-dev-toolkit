---
description: Autonomous release — prepare, one typed gate, watch checks, merge, watch the production deploy, tag. Ships to production.
argument-hint: "[version]"
model: sonnet
allowed-tools: Read
disable-model-invocation: true
---

Run the AUTONOMOUS release path end to end. This is the one path that reaches production without a
human merging the release PR: Step 2's typed gate replaces that merge. Compose the other release
commands; do not duplicate their logic.

**Setup.** Read `${CLAUDE_PLUGIN_ROOT}/release/config.md`, then load and validate
`.<name>/toolkit/release.json` exactly as it says. Stop if the config is missing or invalid. Follow its
shared rules (one git/gh command at a time, never `&&`). Names: **I**, **P**, **TAG(v)**.

**Optional argument**, a target version: `$ARGUMENTS`. Passed through to `/toolkit:release`.

## Step 1 — Prepare (through the open release PR)

Read and execute `${CLAUDE_PLUGIN_ROOT}/commands/release.md` Steps 1 to 5b, with the argument. Its
**Resume an open release PR** entry applies here too, so a re-run after a stop picks up the open PR. Do not run its Step 6 (STOP); continue here instead.
Capture N (the release PR), its URL, VERSION (when versioning is enabled), the commit count, and, when
`riskCheck` is set, the `Risk:` and `Irreversible:` lines from Step 5's report plus any RANGE NOTE.

Step 5b's typed confirmation is mandatory in this path too. It is the one human gate for an
irreversible change, and nothing here skips or replaces it, not even Step 2's gate. A mismatch STOPs
the whole run without labelling.

The changelog PR merge in `release.md` Step 4 still asks the owner: only the release merge in Step 4
below is made without a separate question.

## Step 2 — Typed gate

This is the last gate before production. First pin what is being approved:
`gh pr view <N> --json headRefOid -q .headRefOid` → GATE_SHA. The gate approves exactly this commit.

Show:
- the release: `<TAG(VERSION)>` (or "versionless release");
- the `Risk:` and `Irreversible:` lines and RANGE NOTE, when `riskCheck` is set;
- the number of commits in `origin/<P>..origin/<I>` (`--no-merges`);
- the release PR URL and GATE_SHA (short);
- the production deploy workflow (`workflows.production`), or "none configured".

Then ask the owner, as a plain message, to TYPE the version string back: `<VERSION>` (with or without
the tag prefix). Versioning disabled: `release #<N>`. Never offer it as a selectable option, never
accept Y/N. Anything other than an exact match → STOP: "Gate not passed. Release PR #<N> stays open;
merge it by hand or run `/toolkit:release-auto` again."

## Step 3 — Watch the PR checks

Nothing else blocks a red merge, so enforce it here:
`gh pr checks <N> --watch`

Checks can take a few seconds to register; if none are reported yet, wait briefly and retry a few
times. When `riskCheck.prWorkflow` is set, its check is included: after a Step 5b confirmation the
`labeled` event re-runs it, and if the watch started before that run registered, run the watch again.

A check run can outlast one command. If the watch is cut off, poll `gh pr checks <N>` with pauses
between polls until no check is pending.

No checks configured → say so and continue. Any check fails → STOP and report. Do not merge on red.

Then confirm the PR still points at what the gate approved:
`gh pr view <N> --json headRefOid -q .headRefOid` must equal GATE_SHA. It moved (something was merged
into <I> after the gate) → STOP: "Release PR #<N> changed after the gate (<GATE_SHA short> →
<new short>). Run `/toolkit:release-auto` again to review and approve the new contents."

## Step 4 — Merge (merge commit, never squash)

`gh pr merge <N> --merge --match-head-commit <GATE_SHA>`

`--match-head-commit` makes GitHub refuse the merge if the head moved in the last seconds.

Then capture the merge commit: `gh pr view <N> --json mergeCommit` → MERGE_SHA. Do not use
`origin/<P>` HEAD: it can race with later merges.

Never `--squash` (it breaks the <P>↔<I> history every range relies on). Never `--delete-branch` (the
PR's head is <I>). A refused merge (head moved, branch protection, review required, conflicts) → STOP
and report.

## Step 5 — Watch the production deploy

Skip when `deploy.verify` is false; say "deploy not watched (deploy.verify is false)" and go to Step 6.

`git fetch origin <P>`

Find the run for MERGE_SHA. It may not exist for a few seconds after the merge: query, and if there is
no match yet, wait briefly and retry (about 5 times):
`gh run list --workflow <workflows.production> --commit <MERGE_SHA> --json databaseId,headSha,conclusion,status,url`

Still none: if the workflow has a `paths:` filter and the release
touched none of its paths (release-check check 12 warned about this), say "no deploy ran: none of the
workflow's paths changed" and go to Step 6. Otherwise STOP and report.

A deploy can take longer than one command may block. Poll `gh run view <databaseId> --json status,conclusion`
until `status == "completed"`, pausing between polls. If the environment can wait on a background
command, `gh run watch <databaseId> --exit-status` run in the background works too. Do not walk away
from a running production deploy.

- `conclusion == "success"` → continue to Step 6.
- Failed at a risk or irreversible-change gate step → the deploy refused before applying anything.
  STOP and report. Recovery is `/toolkit:release` § "Confirm a merged PR after a refused deploy" (the
  phrase `confirm PR #<N> irreversible`, the label on the merged PR, then `gh run rerun`), never the
  label by hand. After that re-run succeeds, run `/toolkit:release-tag <TAG(VERSION)>`.
- Any other failure → STOP and report the run URL. Do not tag.

## Step 6 — Tag

Versioning disabled → skip; there is nothing to tag.

Read and execute `${CLAUDE_PLUGIN_ROOT}/commands/release-tag.md` with `<TAG(VERSION)>`. It verifies the
deploy again on its own before tagging.

**Final report:** release (TAG or versionless), release PR URL, merge commit (short SHA), deploy
conclusion and run URL, tag, GitHub release URL.
