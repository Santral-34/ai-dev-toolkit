---
description: Release readiness gate for an integration→production release, driven by the project's release config
argument-hint: "[version]"
model: sonnet
allowed-tools: Read
disable-model-invocation: true
---

Run a release readiness gate. Gather ALL checks first, then present ONE table. Do not stop at the
first failure. This gate only checks release readiness. It does not re-run lint, type checks or
tests; the project's PR checks and deploy workflow do that.

**Setup.** Read `${CLAUDE_PLUGIN_ROOT}/release/config.md`, then load and validate
`.<name>/toolkit/release.json` exactly as it says. Stop if the config is missing or invalid. Names below:
**I** = integration branch, **P** = production branch, **TAG(v)** = tag prefix + v.

**Optional argument**, a target version: `$ARGUMENTS`. If it is non-empty (`1.8.0` or with the tag
prefix), validate it per `config.md` and enable check 6. If it is empty, check 6 is INFO.

## Step 0 — Fetch (mandatory)

`git fetch origin <P> <I> --tags`

## Checks (run all, then tabulate)

1. **Clean working tree.**
   - `git status --porcelain --untracked-files=no` non-empty → FAIL (uncommitted changes to tracked files).
   - Else `git status --porcelain` non-empty → WARN (untracked files only; list up to 5).
   - Both empty → PASS.
2. **Something to release.** `git rev-list --count --no-merges origin/<P>..origin/<I>`. > 0 → PASS
   (report N commits). 0 → FAIL (nothing to release).
3. **Local integration branch in sync.** Only if a local branch named I exists
   (`git rev-parse --verify --quiet refs/heads/<I>`):
   `git rev-list --left-right --count origin/<I>...<I>`. Both 0 → PASS. Otherwise → WARN (stale or
   unpushed local commits). No local branch → INFO.
4. **No open release PR.** `gh pr list --base <P> --head <I> --state open --json number,title,url`.
   Empty → PASS. Non-empty → WARN (one is already open; `/toolkit:release` reuses it).
5. **Staging deploy green on the integration tip.** Only if `workflows.staging` is set:
   `gh run list --branch <I> --workflow <staging> -L 1 --json conclusion,headSha,status`.
   `conclusion == "success"` and `headSha == $(git rev-parse origin/<I>)` → PASS. A run on an older
   commit, a failure, or still running → WARN. Not configured → INFO "no staging workflow configured".
6. **Target version free.** Versioning disabled → INFO "versioning off". No argument → INFO "no target
   version supplied". Otherwise check BOTH:
   - `git tag -l "<TAG(version)>"` is empty;
   - the changelog doesn't already document it: for `keep-a-changelog`, no `## [<version>]` heading;
     for `table-row`, no `` `<TAG(version)>` `` cell; for `none`, skip this half.
   Both clear → PASS. Tag exists → FAIL. Documented but untagged → FAIL (pick a higher version).
7. **Documented but untagged versions.** Only if versioning is enabled and the changelog style is not
   `none`. Versions documented in the changelog file (`## [X.Y.Z]` headings, or the tag cells of a
   table) minus real tags minus `versioning.untaggedHistorical`. Any left → WARN (a released version
   was never tagged). None → PASS.
8. **Fixes on production missing from integration.** `git cherry origin/<I> origin/<P>`. Lines starting
   with `+` are commits whose change is not in I, usually a hotfix that was never merged back. Ignore
   merge commits (`git rev-list --merges` membership). Any left → WARN, listing each
   `git log -1 --format='%h %s' <sha>`. None → PASS. This deliberately ignores how many merge commits
   P has that I lacks: release merges don't need to flow back.
9. **i18n key parity.** Only if `i18n` is set. Expand its globs. For each file, list leaf keys with
   `jq -r 'paths(scalars) | join(".")' <file> | sort -u` into a temp file. Build the union of all
   files' keys, then `comm -23 <union> <file-keys>` per file. Nothing missing → PASS. Any missing →
   FAIL, listing the missing keys per file. `jq` not installed → WARN "jq missing, parity not checked".
   Not configured → INFO.
10. **Extra checks.** For each `extraChecks` entry, run its `command`. Exit 0 → PASS. Otherwise → FAIL,
    with the last 10 lines of output. Each entry gets its own row, named by its `name`.
11. **gh auth.** `gh auth status`. Authenticated → PASS. Otherwise → FAIL.
12. **Production deploy workflow.** If `workflows.production` is set, read its `on:` block from
    `git show origin/<P>:.github/workflows/<file>` and report as INFO how it triggers. If it has a
    `paths:` filter, check whether the release range touches any matching path
    (`git diff --name-only origin/<P>...origin/<I>`). Touched → INFO "deploy will run". Untouched →
    WARN "no deploy will run for this release: none of the workflow's paths changed". Not configured →
    INFO "no production deploy workflow configured".
13. **Latest tags.** `git tag -l '<tagPrefix>*' --sort=-v:refname`, first 5 lines (no `| head`: it does
    not exist in PowerShell) → INFO. None → INFO
    "no tags yet: the next release is the first versioned one".
14. **Release risk.** Only if `riskCheck` is set; otherwise INFO "no risk check configured".
    - Resolve the base. If `workflows.production` is set:
      `gh run list --workflow <production> --branch <P> --status success --limit 1 --json headSha -q '.[0].headSha'`
      → LAST_OK.
    - LAST_OK non-empty and different from `git rev-parse origin/<P>` (production is behind P, for
      example after a refused deploy) → run
      `<riskCheck.command> --base "<LAST_OK>" --head origin/<I> [--back-merge if riskCheck.backMerge] --staging "<check 5 result>"`,
      with the RANGE NOTE "Production is behind <P>: last successful deploy <LAST_OK sha7> ≠ origin/<P> <sha7>. The range is widened to include the undeployed changes."
    - Otherwise run `<riskCheck.command> --base origin/<P> --head origin/<I> --staging "<check 5 result>"`.
    - The `gh` call fails → use the default range, with the RANGE NOTE "could not read the last deploy;
      range is origin/<P>..origin/<I>".

    `<check 5 result>` is check 5's status and detail as one short string. In Details, start with
    `exit <code>`, then the RANGE NOTE if any, then the report's stdout verbatim. Don't re-rate or
    summarise it; the risk level is the script's. Map the exit code:
    - **0** → PASS when the report says `Risk: Low`, otherwise WARN.
    - **1** → FAIL. A failure no label unlocks, or a tool error (stdout empty: put its stderr line in Details).
    - **2** → `gh pr list --base <P> --head <I> --state open --json number,labels`. An open release PR
      carrying `riskCheck.approvalLabel` → WARN "irreversible change confirmed (PR #<N>)". Otherwise →
      FAIL "irreversible change needs confirmation", which `/toolkit:release` Step 5b gives.

## Output

A markdown table: Check | Status | Details. Statuses: PASS / FAIL / WARN / INFO.

Verdict:
- Any FAIL → "**Not ready to release.** Fix the FAIL items above." If the only FAIL is check 14 with
  exit 2, add: "The irreversible change is confirmed in `/toolkit:release` Step 5b, once the release PR is open."
- WARN, no FAIL → "**Ready with warnings.** Review the WARN items."
- All PASS/INFO → "**Ready to release.** Run `/toolkit:release`."

If check 14 ran, print its `Risk:` and `Irreversible:` lines under the verdict exactly as the report
printed them (or `Risk: unknown — the risk check failed (see check 14)`), then its RANGE NOTE if any.
