# ai-dev-toolkit

Shared Claude Code skills and commands, kept in one place and installed into any project as a plugin.
This repo is a Claude Code **plugin marketplace** named `ai-dev-toolkit`.

## The `toolkit` plugin

One plugin, shipped as a complete set.

### Workflow skills

| Skill | Purpose |
|---|---|
| `/toolkit:grilling` | Interview you one question at a time to stress-test a plan or design. Claude may also start it on its own when you ask to be grilled. |
| `/toolkit:grill-me` | Starts a grilling session. It runs only when you type it. |
| `/toolkit:handoff [focus]` | Writes a handoff document to the OS temp directory so a fresh session can continue. It runs only when you type it. |

### Task skills

Both run only when you type them; typing one is the go-ahead for what it does, so neither asks along
the way. Each stops where a safety check fails and reports what it did up to that point.

| Skill | What it does |
|---|---|
| `/toolkit:task-completed [issue]` | Finishes the task on the current branch: commits the work in logical commits, pushes the branch, opens the development PR into the integration branch (from `release.json`, else the default branch), comments on the GitHub issue unless a comment already covers the PR, and moves the issue's project Status forward to the "review" column. The issue comes from the argument, the branch name (`feat/139-…`) or the commit subjects. Leaves likely-secret and stray files unstaged, stops before committing when the diff looks like it holds a secret, never force-pushes, never closes the issue. |
| `/toolkit:task-cleanup [branch or PR]` | After the development PR is merged into the integration branch: removes the task's git worktree, if it has one, and deletes the local branch. Every check runs before anything is deleted: it refuses when the PR is not merged, when the branch has commits the PR never carried, when the worktree has uncommitted, untracked or non-build ignored files, or when run from inside the worktree. Unlinks junctions first so their targets survive. Works with squash merges (`git branch -D` after proving nothing is lost). Never deletes the remote branch, never forces a worktree removal. |

### Project setup

| Command | What it does |
|---|---|
| `/toolkit:init [folder-name]` | Sets up the project's tooling folder `.<name>/`, the one hidden folder for everything plugins produce. Writes `.<name>/settings.md`, imports it from `CLAUDE.md`, ignores `/.superpowers` and `/.<name>/.superpowers/`, links `.superpowers` to `.<name>/.superpowers/`, and commits the result on branch `chore/toolkit-init`. It asks before pushing or opening a PR. Safe to re-run. |

A SessionStart hook keeps the link alive: in a project whose `CLAUDE.md` imports `.<name>/settings.md`,
it recreates a missing `.superpowers` link (a junction on Windows, a symlink elsewhere). In any other
project it does nothing, and it never touches a real `.superpowers/` folder.

### Release commands

For projects that release by merging an integration branch (for example `develop`) into a
production branch (for example `main`). Run `/toolkit:init` first. Each project then describes itself
in `.<name>/toolkit/release.json`, found through the `CLAUDE.md` import line; the reference is
[`plugins/toolkit/release/config.md`](plugins/toolkit/release/config.md). Without that import line,
or without the file, every release command stops. Only you can start these commands: Claude never
runs them on its own. The commands read and run each other's steps (and the shared notes steps in
[`plugins/toolkit/release/notes.md`](plugins/toolkit/release/notes.md)) instead of copying them.

| Command | What it does |
|---|---|
| `/toolkit:release-init` | Inspects the repo and drafts `.<name>/toolkit/release.json`. Needs `/toolkit:init` to have run. Writes it only after you approve. |
| `/toolkit:release-check [version]` | Read-only readiness gate: one table of PASS / WARN / FAIL checks. |
| `/toolkit:release [version]` | Controlled path: runs the gate, asks for the version, drafts the release notes and changelog entry, ships the entry to the integration branch, opens (or updates) the release PR, then stops. You merge it, with a merge commit. |
| `/toolkit:release-tag [version]` | After the release PR is merged: checks the production deploy succeeded, tags the merge commit, publishes the GitHub release with the notes saved in the release PR body, and offers to close the issues the release shipped (moving them to Done). Safe in a fresh session. |
| `/toolkit:release-auto [version]` | Autonomous path: everything `/toolkit:release` does, then one typed gate (you type the version back), waits for the PR checks, merges with a merge commit pinned to the commit you approved, watches the production deploy and runs `/toolkit:release-tag`. |

Every merge into an integration or production branch waits for your go, except the release merge in
`/toolkit:release-auto`, which the typed gate covers.

**Status: in testing.** `release-init` and `release-check` are being tested on a project with semver
tags, a Keep a Changelog file and a production deploy workflow. `release`, `release-tag` and
`release-auto` are new in 1.3.0 and not yet run end to end. The versionless path
(`versioning.enabled: false`) and the `riskCheck` module have not been run on any project yet.

## Install (per project)

The plugin is installed **per project, never at user scope**. Each project opts in through its own
`.claude/settings.json`, so it is active only in the repos that chose it.

Add this to the project's `.claude/settings.json` and commit it. Anyone who opens the repo, you on
another machine or a teammate, is prompted to add the marketplace and install the plugin:

```json
{
  "extraKnownMarketplaces": {
    "ai-dev-toolkit": {
      "source": { "source": "github", "repo": "Santral-34/ai-dev-toolkit" }
    }
  },
  "enabledPlugins": {
    "toolkit@ai-dev-toolkit": true
  }
}
```

Or let the CLI write that for you, run from the project's root folder:

```
claude plugin marketplace add Santral-34/ai-dev-toolkit --scope project
claude plugin install toolkit@ai-dev-toolkit --scope project
```

The CLI's default scope is `user` for both commands, so never leave out `--scope project`. In the in-app `/plugin` menu,
pick **project** when it asks for the scope.

Install, then run `/toolkit:init`.

The repo is public, so no GitHub access is needed. If the `owner/repo` form fails on a machine
without a GitHub SSH key, use the full URL instead:
`/plugin marketplace add https://github.com/Santral-34/ai-dev-toolkit.git`

## Maintain

1. Edit or add a skill under `plugins/toolkit/skills/<name>/SKILL.md`. The folder name is the
   skill name.
2. **Bump `version` in `plugins/toolkit/.claude-plugin/plugin.json`.** Installed copies are cached
   per version, so other machines don't pick up a change made without a bump.
3. Validate, then commit and push:
   ```
   claude plugin validate .
   claude plugin validate plugins/toolkit
   ```
4. On each machine: `/plugin marketplace update ai-dev-toolkit`. You can also turn on auto-update
   for this marketplace in `/plugin` → Marketplaces.

`toolkit` is the one plugin in this repo and ships as a complete set: add new skills and commands
to it, not to a second plugin.

## What belongs here

Only project-agnostic skills. A skill that hardcodes one project's branches, paths or release
process stays in that project's own `.claude/skills/`.
