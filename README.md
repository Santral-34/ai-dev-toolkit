# ai-dev-toolkit

Shared Claude Code skills and commands, kept in one place and installed into any project as a plugin.
This repo is a Claude Code **plugin marketplace** named `ai-dev-toolkit`.

## Plugins

| Plugin | Skills | Purpose |
|---|---|---|
| `devtools` | `/devtools:grilling` | Interview you one question at a time to stress-test a plan or design. Claude may also start it on its own when you ask to be grilled. |
| | `/devtools:grill-me` | Starts a grilling session. It runs only when you type it. |
| | `/devtools:handoff [focus]` | Writes a handoff document to the OS temp directory so a fresh session can continue. It runs only when you type it. |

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
    "devtools@ai-dev-toolkit": true
  }
}
```

Or let the CLI write that for you, run from the project's root folder:

```
claude plugin marketplace add Santral-34/ai-dev-toolkit
claude plugin install devtools@ai-dev-toolkit --scope project
```

The CLI's default scope is `user`, so never leave out `--scope project`. In the in-app `/plugin` menu,
pick **project** when it asks for the scope.

The repo is public, so no GitHub access is needed. If the `owner/repo` form fails on a machine
without a GitHub SSH key, use the full URL instead:
`/plugin marketplace add https://github.com/Santral-34/ai-dev-toolkit.git`

## Maintain

1. Edit or add a skill under `plugins/devtools/skills/<name>/SKILL.md`. The folder name is the
   skill name.
2. **Bump `version` in `plugins/devtools/.claude-plugin/plugin.json`.** Installed copies are cached
   per version, so other machines don't pick up a change made without a bump.
3. Validate, then commit and push:
   ```
   claude plugin validate .
   claude plugin validate plugins/devtools
   ```
4. On each machine: `/plugin marketplace update ai-dev-toolkit`. You can also turn on auto-update
   for this marketplace in `/plugin` → Marketplaces.

`devtools` is the one plugin in this repo and ships as a complete set: add new skills and commands
to it, not to a second plugin.

## What belongs here

Only project-agnostic skills. A skill that hardcodes one project's branches, paths or release
process stays in that project's own `.claude/skills/`.
