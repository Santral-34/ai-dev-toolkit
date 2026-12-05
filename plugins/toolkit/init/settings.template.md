# Project tooling settings

This file is loaded into every session through the `@.{{FOLDER}}/settings.md` line in `CLAUDE.md`.
It is written by `/toolkit:init`. Everything that supports the project but is not product code lives
in `.{{FOLDER}}/`, one subfolder per plugin.

## Locations

These rules override the default locations the skills and plugins would otherwise use.

- **Superpowers specs** go to `.{{FOLDER}}/superpowers/specs/YYYY-MM-DD-<topic>-design.md`.
- **Superpowers plans** go to `.{{FOLDER}}/superpowers/plans/YYYY-MM-DD-<feature>.md`.
  These two paths override the skills' `docs/superpowers/` default. Never write to `docs/superpowers/`.
- **Brainstorm visual companion**: start it with `--project-dir <repo-root>/.{{FOLDER}}`.
- **Subagent-driven-development scratch** goes through the `.superpowers` link at the repo root. It
  points into `.{{FOLDER}}/.superpowers/` and is kept in place by the toolkit's startup hook.
- **Any other plugin** that accepts an output location: use `.{{FOLDER}}/<plugin>/`.
- **No new top-level folders** at the repo root for tooling. Use `.{{FOLDER}}/`.

## Manual overrides

Plugins that neither accept a location nor can be redirected by a link, and are handled by hand.

<!-- Add one bullet per plugin: what it writes, where, and how it is redirected. -->

## Toolkit

- Release config: `.{{FOLDER}}/toolkit/release.json`, created by `/toolkit:release-init`.
- The toolkit's other files live under `.{{FOLDER}}/toolkit/`.
