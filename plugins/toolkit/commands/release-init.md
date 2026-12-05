---
description: Draft this project's .<name>/toolkit/release.json for the toolkit release commands, from what the repo already does
model: sonnet
allowed-tools: Read
disable-model-invocation: true
---

Draft `.<name>/toolkit/release.json`, the config every `/toolkit:release*` command needs. Inspect the repo,
propose values, and write the file only after the owner approves it. This command never commits,
pushes, or changes anything other than that one file (and its `toolkit/` folder, if missing).

First read `${CLAUDE_PLUGIN_ROOT}/release/config.md`. It defines the schema and validation rules.
Follow its shared rules (one command at a time, never `&&`).

## Step 1 — Locate and existing config

Find `<name>` as `config.md` describes: the first line of the root `CLAUDE.md` matching
`^@\.([a-z0-9][a-z0-9._-]*)/settings\.md`. None → STOP. Say: "Run `/toolkit:init` first." Nothing
is written without that import line.

If `.<name>/toolkit/release.json` already exists, show it and ask whether to revise it or stop. Revising
means drafting again with its values as the starting point.

## Step 2 — Inspect (read-only)

Gather all of these before proposing anything:

1. **Branches.** Default branch: `gh repo view --json defaultBranchRef -q .defaultBranchRef.name`.
   Remote branches: `git ls-remote --heads origin`. Look for an integration branch (`develop`, `dev`,
   `staging`) beside the production branch (`main`, `master`).
2. **Release PR history.** `gh pr list --base <production> --state merged --limit 10 --json number,title,headRefName,mergeCommit`.
   Do the release PRs come from the integration branch? What do their titles look like? Merged as a
   merge commit (`git log -1 --format=%P <mergeCommit>` shows two parents) or squashed?
3. **Tags.** `git tag -l --sort=-v:refname | head -20`. Are there semver tags, and with what prefix?
4. **Changelog.** Look for `CHANGELOG.md`, `CHANGES.md`, `HISTORY.md` and any `*version-history*.md`.
   Read the top of each: Keep a Changelog (`## [Unreleased]`, `## [1.2.0] - date`), a Markdown table
   with one row per version, or something else. Note when it was last changed:
   `git log -1 --format=%ad --date=short -- <file>`.
5. **Workflows.** List `.github/workflows/`. For each file, read its `on:` block. Find the one that
   deploys on push to the production branch, and any that deploys on push to the integration branch.
   Note `paths:` filters: a release that touches none of those paths gets no deploy run.
6. **i18n.** Look for locale JSON files, for example `**/locales/*.json` or `**/i18n/*.json`
   (skip `node_modules`, `bin`, `obj`).
7. **Risk script.** Look for a release-risk script, for example a `release:risk` entry in
   `package.json`. Only propose `riskCheck` if it follows the contract in `config.md`; otherwise leave it `null`.

## Step 3 — Propose

Present one table: Key | Proposed value | Evidence (what you saw). Then ask with AskUserQuestion
about anything the evidence can't decide:

- **No semver tags yet:** ask whether to start versioning (`versioning.enabled: true`, first release
  suggested as `1.0.0`) or stay versionless.
- **Release PR title:** keep the project's existing wording and add the version, for example
  `Release {tag}: {summary}` when past titles were `Release: <summary>`.
- **Changelog:** if the file looks unmaintained (last changed long before the latest release PR),
  say so and ask whether to revive it, switch to `table-row`, or set `style: "none"`.
- **Changelog delivery:** `pr` (a short PR into the integration branch, the default) or `commit`
  (pushed straight to it). Recommend `pr` when the project's rules forbid direct commits to the
  integration branch. Check its `CLAUDE.md`.

## Step 4 — Write

Show the final JSON in full and ask for approval. On approval, write `.<name>/toolkit/release.json`, creating `.<name>/toolkit/` if it is missing
(2-space indent, keys in schema order, no comments, because the file is plain JSON). Then run the
validation from `config.md` against it and report the result.

Finish with:
> `.<name>/toolkit/release.json` is written but not committed. Commit it through your normal flow, then run
> `/toolkit:release-check`.
