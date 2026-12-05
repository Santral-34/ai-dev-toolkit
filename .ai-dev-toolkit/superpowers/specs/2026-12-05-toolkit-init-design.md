# `/toolkit:init` — project tooling folder — design

Approved 2026-12-05.

## Intent

Every project keeps the files that support it but aren't product code in one hidden folder named
after the project (`.carexport360/`, `.medguide/`). Both existing projects set this up by hand: rules
in `CLAUDE.md` for plugins that accept a location preference, and a link for the one path superpowers
hardcodes. `/toolkit:init` automates that pattern for any project, and commits the result so every
machine and every person working on the project uses the same settings.

## Goals

- One command, run after installing the toolkit, that sets up `.<name>/` and routes plugin output into it.
- One settings file, `.<name>/settings.md`, for everything related to plugin settings, with locations
  as one section. Loaded into every session.
- Committed, so a fresh clone on any machine behaves the same.
- The toolkit's own files live under `.<name>/toolkit/`.

## Non-goals

- Forcing plugins that neither accept a location preference nor have a path a link can redirect.
  Those are listed in a manual section of `settings.md` and handled by hand.
- Migrating MedGuide. It stays on its own commands and setup.

## Anti-goals

- Anything that silently rewrites the project's existing rules in `CLAUDE.md`. Overlaps are reported,
  and removal needs the owner's yes.
- Pushing or opening a PR without asking.

## Approaches considered

1. **Rules written straight into `CLAUDE.md`.** This is how both projects do it today. Rejected:
   re-running init would have to edit an important committed file every time.
2. **A separate settings file imported by one `@` line in `CLAUDE.md`. Chosen.** `@` imports load into
   every session exactly like `CLAUDE.md` text, while a plain Markdown link would not. Init adds the
   line once, then rewrites `settings.md` freely.
3. **A pointer file in `.claude/` naming the folder.** Rejected: an extra file, and `.claude/` is
   reserved for what Claude Code itself reads.

## Decided design

**Split.** `.claude/` holds only what Claude Code reads (`settings.json`, the project's own commands
and skills). `.<name>/` holds everything plugins produce, with one subfolder per plugin.

**`/toolkit:init`** (user-only, safe to re-run):
1. Folder name. Ask. If none is given, use the project name: the GitHub repo name in lowercase, or the
   folder name when there is no GitHub remote. If an existing tooling folder is found (a hidden root
   folder holding `superpowers/` or `scripts/`), propose it instead.
2. Create `.<name>/` and write `.<name>/settings.md` with:
   - a locations section: superpowers specs, plans and brainstorm output → `.<name>/superpowers/`;
     toolkit → `.<name>/toolkit/`; any other plugin that accepts a location → `.<name>/<plugin>/`;
     no new top-level folders at the repo root;
   - a manual-overrides section for plugins redirected by hand;
   - a pointer to `toolkit/release.json`.
3. Add `@.<name>/settings.md` to `CLAUDE.md`, creating it if missing, with no confirmation (the owner
   ran init). Skip it if the line is already there. Add `/.superpowers/` to `.gitignore`.
4. Create the link `.superpowers` → `.<name>/.superpowers/` (a junction on Windows, a symlink elsewhere).
   If a real `.superpowers/` folder exists, move its contents into the target first.
5. If `CLAUDE.md` already states these locations, report the overlap and ask whether to remove the
   inline copy.
6. Commit everything init created or changed, including `.claude/settings.json`, on a new branch
   `chore/toolkit-init`. Then ask before pushing and before opening a PR.

**Startup hook.** A link can't be stored in git, so the plugin ships a `SessionStart` hook. In a project
whose `CLAUDE.md` imports a `.<name>/settings.md`, it recreates a missing `.superpowers` link. In any
other project it does nothing. It never touches a real folder: it reports one and leaves it alone.

**Release commands.** Config moves from `.claude/release.json` to `.<name>/toolkit/release.json`. The
folder is found from the `@.<name>/settings.md` line in `CLAUDE.md`. No line → "run `/toolkit:init`".
`release-init` requires init to have run.

## Left to the builder

- The exact wording of `settings.md`.
- How the hook detects the folder (a regex over `CLAUDE.md`) and creates the link per platform.
- Whether the hook is bash or PowerShell. It must work in Git Bash on Windows and on macOS.
