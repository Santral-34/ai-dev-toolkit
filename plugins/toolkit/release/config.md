# Release config reference

Every `/toolkit:release*` command reads this file first. It defines the project's config file, how to
load and validate it, and the rules all release commands share.

## The release commands

| Command | Role |
|---|---|
| `/toolkit:release-init` | Drafts `release.json`. The only command that inspects the repo to infer values. |
| `/toolkit:release-check [version]` | Read-only readiness gate. |
| `/toolkit:release [version]` | Controlled path: gate, version, notes, changelog entry, opens the release PR, then stops. |
| `/toolkit:release-tag [version]` | After the release PR is merged: verifies the deploy, tags, publishes the GitHub release, offers to close the shipped issues. |
| `/toolkit:release-auto [version]` | Autonomous path: `release`, one typed gate, merge, deploy watch, `release-tag`. |

Release notes are drafted by the shared steps in [`notes.md`](notes.md), not by a command.

## Where the config lives

`.<name>/toolkit/release.json` at the repository root (`git rev-parse --show-toplevel`). It is committed
with the project, so everyone who releases the project uses the same values.

Find `<name>` in the root `CLAUDE.md`: the first line matching `^@\.([a-z0-9][a-z0-9._-]*)/settings\.md`
(trailing whitespace or a CR is allowed). That is the import line `/toolkit:init` writes.

- **No `CLAUDE.md`, or no such line → STOP.** Say: "This project has no tooling folder import line in
  `CLAUDE.md`. Run `/toolkit:init` first."
- **Import line found but `.<name>/toolkit/release.json` is missing → STOP.** Say: "This project has no
  `.<name>/toolkit/release.json`. Run `/toolkit:release-init`."

Never infer branches, workflows or a changelog file from the repo in any command other
than `release-init`, and never fall back to defaults for a required key.

## Schema

```jsonc
{
  "branches": {
    "integration": "develop",       // required: where finished work lands
    "production": "main"            // required: merging into it ships to production
  },
  "versioning": {
    "enabled": true,                // required. false = releases have no version and no tag (UNTESTED path)
    "tagPrefix": "v",               // default "v"; tag = tagPrefix + X.Y.Z
    "untaggedHistorical": []        // versions documented in the changelog that were never tagged, on purpose
  },
  "releasePr": {
    "title": "Release {tag}: {summary}"   // required. Placeholders: {tag}, {version}, {summary}
  },
  "changelog": {
    "style": "keep-a-changelog",    // required: "keep-a-changelog" | "table-row" | "none"
    "file": "CHANGELOG.md",         // required unless style is "none"
    "delivery": "pr",               // "pr" (default) | "commit"
    "language": "en"                // default "en"
  },
  "githubRelease": true,            // default = versioning.enabled. Requires versioning.enabled
  "workflows": {
    "staging": null,                // workflow file that deploys the integration branch, or null
    "production": "deploy.yml"      // workflow file that deploys the production branch, or null
  },
  "deploy": {
    "verify": true                  // default true. true requires workflows.production
  },
  "riskCheck": null,                // optional module, see below (UNTESTED outside its origin project)
  "irreversible": {
    "backupReminder": null          // text shown before confirming an irreversible change
  },
  "i18n": null,                     // optional: { "files": ["src/locales/*.json"] }, JSON files only
  "extraChecks": []                 // optional: [{ "name": "...", "command": "..." }], exit 0 = pass
}
```

`riskCheck`, when set:

```jsonc
{
  "command": "npm run -s release:risk --",        // required
  "prWorkflow": "release-risk.yml",                // workflow that re-runs the check on the release PR, or null
  "approvalLabel": "release:irreversible-approved", // required
  "backMerge": true                                // pass --back-merge when widening the range
}
```

The command must follow this contract, or the risk module gives wrong answers:
- **Flags:** `--base <ref>`, `--head <ref>`, `--staging "<text>"`, `--markdown`, `--back-merge`.
- **Exit codes:** `0` no irreversible finding · `1` failure that no label can unlock (or a tool error,
  with stdout empty and the reason on stderr) · `2` an irreversible finding that needs typed confirmation.
- **Output:** a `Risk: <Low|Medium|High>` line and an `Irreversible: …` line (`## Risk:` in markdown).

## Validation (run on every load)

Read the file and check each rule. Any failure → STOP, list every failing rule, and point to
`/toolkit:release-init`.

1. It parses as JSON.
2. `branches.integration` and `branches.production` are non-empty and different, and both exist on
   `origin` (`git ls-remote --heads origin <name>`).
3. `versioning.enabled` is a boolean.
4. `releasePr.title`:
   - versioning enabled → contains `{tag}` or `{version}`, because later commands read the version
     back from the title;
   - versioning disabled → contains neither, and contains `{summary}`.
5. `changelog.style` is one of the three values; `changelog.file` is set unless the style is `none`.
6. `githubRelease: true` requires `versioning.enabled: true`.
7. `deploy.verify: true` requires `workflows.production`.
8. Each workflow named exists at `.github/workflows/<file>` on `origin/<production>` (production
   workflow) or `origin/<integration>` (staging workflow): `git cat-file -e origin/<branch>:.github/workflows/<file>`.
9. `riskCheck`, if set, has `command` and `approvalLabel`.

Apply defaults for omitted optional keys exactly as the schema states. Then refer to values by name:
**I** = `branches.integration`, **P** = `branches.production`, **TAG(v)** = `tagPrefix` + v.

## Shared rules for every release command

- **Run each git/gh command as its own command, never chained with `&&`.** PowerShell on Windows
  doesn't support it the same way.
- **Compare `origin/*` refs, never local ones.** Fetch first: `git fetch origin <P> <I> --tags`.
- **The release range is `origin/<P>..origin/<I>`**, the commits the release PR carries. Use
  `--no-merges` when listing them. It never depends on a previous tag existing.
- **Previous tag:** `git tag -l '<tagPrefix>*' --sort=-v:refname`, first line matching
  `^<tagPrefix>[0-9]+\.[0-9]+\.[0-9]+$`. Never `git describe`. None found → this is the project's first
  versioned release: say so, and suggest `1.0.0` when asking for the version.
- **Version format:** strip a leading `tagPrefix`, then require `^[0-9]+\.[0-9]+\.[0-9]+$`.
- **Reading the version from a release PR title:** turn `releasePr.title` into a pattern. `{tag}`
  matches `<tagPrefix>X.Y.Z`, `{version}` matches `X.Y.Z`, `{summary}` matches anything, and every
  other character is literal.
- **Release PRs are merged with a merge commit, never squash.** Squashing breaks the
  production↔integration history that every range and ahead-count relies on. Never pass
  `--delete-branch`: the PR's head is the integration branch.
- **Temporary files** go in the OS temp directory (`mktemp`, or `$env:TEMP` in PowerShell), never
  in the repo and never as a fixed `/tmp/...` name.
- **Never add `riskCheck.approvalLabel` by hand.** Only the typed-confirmation steps in
  `/toolkit:release` add it.
- **Release notes live in the release PR body**, below a `<!-- toolkit:release-notes -->` line that
  `/toolkit:release` always writes. `/toolkit:release-tag` reads them from there, so tagging works in a
  fresh session.
- **Merges need the owner's explicit go.** The only merge any command makes without asking is the
  one `/toolkit:release-auto` makes after its typed version gate.
