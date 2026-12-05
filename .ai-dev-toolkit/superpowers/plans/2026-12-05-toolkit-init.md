# `/toolkit:init` Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A `/toolkit:init` command that sets up a project's tooling folder `.<name>/`, a startup hook that keeps the `.superpowers` link in place on every machine, and release commands that read their config from `.<name>/toolkit/release.json`.

**Architecture:** One bash script, `hooks/ensure-links`, owns link creation. The SessionStart hook runs it on every session, and init runs it once directly. `init.md` is a prompt command that writes `settings.md` from a template, adds the `@` import to `CLAUDE.md`, and commits on a branch. The release commands find the folder from that `@` line.

**Tech Stack:** Claude Code plugin (Markdown commands, `hooks/hooks.json`), bash (Git Bash on Windows, bash/zsh-hosted bash on macOS), git, gh.

**Spec:** `.ai-dev-toolkit/superpowers/specs/2026-12-05-toolkit-init-design.md`

## Global Constraints

- Plugin root: `plugins/toolkit/`. Every new command has `disable-model-invocation: true`.
- Reading plugin files from a command needs `allowed-tools: Read` in its frontmatter (Phase 0 finding).
- Positional args are zero-based; use `$ARGUMENTS`, never `$1`.
- Settings file: `.<name>/settings.md`. Import line in `CLAUDE.md`, exactly: `@.<name>/settings.md`.
- Link: `<repo>/.superpowers` → `<repo>/.<name>/.superpowers/`. A junction on Windows, a symlink elsewhere. `.gitignore` entry: `/.superpowers/`.
- Release config: `.<name>/toolkit/release.json`.
- Init branch: `chore/toolkit-init`. Init never pushes or opens a PR without asking.
- Nothing project-specific in the toolkit (public repo). Run the leak scan before every push:
  `grep -rniE "medguide|carex|azure|supabase|lidya|deniz|railway|vercel" . --exclude-dir=.git --exclude-dir=.ai-dev-toolkit` → no output.
- Bump `plugins/toolkit/.claude-plugin/plugin.json` `version` to `1.2.0` before pushing.

## Review Focus

1. **A repo path containing spaces** (for example `@S34Pay - Copy`): the link must still be created. Test: `link_in_path_with_spaces` (Task 1).
2. **`CLAUDE.md` with CRLF line endings:** the import line must still be detected. Test: `detects_import_with_crlf` (Task 1).
3. **A `.superpowers` link whose target folder was deleted:** the target is recreated, not reported as an error. Test: `recreates_missing_target` (Task 1).
4. **The hook running in a project without the toolkit**, with no `CLAUDE.md` or no import line: silent, exit 0, nothing created. Test: `noop_without_import` (Task 1).
5. **A real `.superpowers/` folder already present:** the hook never moves or deletes it; it prints one notice and exits 0. Test: `real_folder_left_alone` (Task 1).

---

### Task 1: `ensure-links` script and SessionStart hook

**Files:**
- Create: `plugins/toolkit/hooks/ensure-links` (bash, extensionless so Windows doesn't auto-prefix `.sh` handling)
- Create: `plugins/toolkit/hooks/hooks.json`
- Test: `tests/ensure-links.test.sh`

**Interfaces:**
- Produces: `bash ensure-links [project_dir]`. `project_dir` defaults to `$CLAUDE_PROJECT_DIR`, then `git rev-parse --show-toplevel`, then `pwd`. Always exits 0. Stdout is empty on success and on no-op; one line starting `toolkit:` when it reports a problem. Folder detection: the first line of `<project_dir>/CLAUDE.md` matching `^@\.([A-Za-z0-9._-]+)/settings\.md[[:space:]]*\r?$`.
- Produces: `hooks.json`, a `SessionStart` entry, matcher `startup|clear|compact`, `"shell": "bash"`, command `bash "${CLAUDE_PLUGIN_ROOT}/hooks/ensure-links"`.

- [ ] **Step 1: Write the failing tests.** `tests/ensure-links.test.sh` builds a fresh temp git repo per case (`mktemp -d`), runs the script with the repo path as `$1`, and asserts:
  - `noop_without_import`: no `CLAUDE.md` → exit 0, empty stdout, no `.superpowers`.
  - `creates_link`: `CLAUDE.md` contains `@.acme/settings.md` → `.superpowers` is a link (`[ -L ]`) and `.acme/.superpowers/` exists. Writing `x` through the link creates `.acme/.superpowers/x`.
  - `detects_import_with_crlf`: the same, with `CLAUDE.md` written using `\r\n`.
  - `idempotent`: running twice → second run exits 0, empty stdout, link unchanged.
  - `real_folder_left_alone`: a real `.superpowers/` holding a file `keep` → exit 0, stdout starts `toolkit:`, `.superpowers/keep` still exists, not a link.
  - `recreates_missing_target`: link created, then `.acme/.superpowers` deleted, run again → target exists again.
  - `link_in_path_with_spaces`: the repo lives at `<tmp>/a b/repo` → link created.
  Print `PASS <name>` / `FAIL <name>` per case. Exit non-zero if any failed.

- [ ] **Step 2: Run, verify they fail.** Run `bash tests/ensure-links.test.sh`. Expected: all FAIL (script missing).

- [ ] **Step 3: Implement `plugins/toolkit/hooks/ensure-links`.** On Windows (`uname -s` matching `MINGW*|MSYS*|CYGWIN*`), create the junction with `cmd //c mklink /J "$(cygpath -w "$link")" "$(cygpath -w "$target")"` and send the output to `/dev/null`. Elsewhere use `ln -s ".<name>/.superpowers" "$link"`, a relative target so the repo can move. `mkdir -p` the target before linking.

- [ ] **Step 4: Run, verify all pass.** Run `bash tests/ensure-links.test.sh`. Expected: 7 × PASS, exit 0.

- [ ] **Step 5: Write `hooks.json`** per the Interfaces block, then run `claude plugin validate plugins/toolkit`. Expected: `✔ Validation passed`, with the hook listed.

- [ ] **Step 6: Commit.** `git add plugins/toolkit/hooks tests/ensure-links.test.sh`, then `git commit -m "feat: ensure-links script and SessionStart hook for the .superpowers link"`.

### Task 2: `/toolkit:init` command and settings template

**Files:**
- Create: `plugins/toolkit/commands/init.md`
- Create: `plugins/toolkit/init/settings.template.md`

**Interfaces:**
- Consumes: `ensure-links` (Task 1), invoked as `bash "${CLAUDE_PLUGIN_ROOT}/hooks/ensure-links" "<repo root>"`.
- Produces: `/toolkit:init [folder-name]`. With an argument, it skips the name question. It writes `.<name>/settings.md`, the import line, the `.gitignore` entry and the link, then commits on `chore/toolkit-init`.
- Produces: in the template, the placeholder `{{FOLDER}}` (the folder name without the dot) and three `##` sections: `Locations`, `Manual overrides`, `Toolkit`.

- [ ] **Step 1: Write `settings.template.md`.**
  - Its `Locations` section states:
    - superpowers specs → `.{{FOLDER}}/superpowers/specs/YYYY-MM-DD-<topic>-design.md`, and plans → `.{{FOLDER}}/superpowers/plans/YYYY-MM-DD-<feature>.md`. Say plainly that this overrides the skills' `docs/superpowers/` default.
    - brainstorm visual companion → `--project-dir <repo-root>/.{{FOLDER}}`.
    - SDD scratch → the `.superpowers` link (kept by the toolkit hook).
    - any other plugin that accepts a location → `.{{FOLDER}}/<plugin>/`.
    - no new top-level folders at the repo root for tooling.
  - `Manual overrides`: an empty list with a one-line instruction.
  - `Toolkit`: release config at `.{{FOLDER}}/toolkit/release.json` (created by `/toolkit:release-init`).

- [ ] **Step 2: Write `init.md`.** Frontmatter: `description`, `argument-hint: "[folder-name]"`, `model: sonnet`, `allowed-tools: Read`, `disable-model-invocation: true`. Steps, in order:
  1. **Repo root and existing setup.** If `CLAUDE.md` already has an `@.<x>/settings.md` line → re-run mode: name = x, and regenerate only the sections that are missing.
  2. **Name.** `$ARGUMENTS` if given. Otherwise propose an existing hidden root folder that holds `superpowers/` or `scripts/`, else the GitHub repo name in lowercase (`gh repo view --json name -q .name`), else the folder name. Ask once. An empty answer takes the default. Validate `^[a-z0-9][a-z0-9._-]*$`.
  3. **Branch.** If the tree has tracked changes other than `.claude/settings.json` (`git status --porcelain --untracked-files=no`), STOP. That one file is expected: the project-scope install just modified it, and init commits it. Otherwise `git switch -c chore/toolkit-init`. If that branch exists, ask.
  4. **Write `.<name>/settings.md`** from the template, unless it already exists. If it exists, show the diff of what the template would change, and write only on approval.
  5. **Import line.** Add `@.<name>/settings.md` to `CLAUDE.md`, creating it if missing, with no confirmation. Append it after the first heading block. Skip if it's present.
  6. **Ignore entry.** Add `/.superpowers/` to `.gitignore` if absent.
  7. **Link.** If a real `.superpowers/` folder exists, move its contents into `.<name>/.superpowers/`, then remove it. Then run `ensure-links`.
  8. **Overlap.** Search `CLAUDE.md` for existing location rules (`docs/superpowers`, `superpowers/specs`, `superpowers/plans`, `.superpowers`). Quote each hit, and ask whether to remove the inline copy now that `settings.md` covers it.
  9. **Commit.** Stage what init created or changed: `.<name>/settings.md`, `CLAUDE.md`, `.gitignore`, `.claude/settings.json` if modified. Commit with a one-line message in the project's commit style. Then ask, separately, whether to push and whether to open a PR into the project's integration branch.

- [ ] **Step 3: Verify in a scratch repo.** Create a temp git repo with one commit and a `CLAUDE.md` containing `# Scratch`. Install the toolkit there from the local working copy at local scope, under the marketplace name `toolkit-dev` so the real cache stays untouched. Run `claude -p "/toolkit:init scratchy" --allowedTools "Read" "Write" "Edit" "Bash"`. Expected:
  - `.scratchy/settings.md` exists, with no `{{FOLDER}}` left in it;
  - `CLAUDE.md` contains `@.scratchy/settings.md` exactly once;
  - `.gitignore` contains `/.superpowers/`;
  - `.superpowers` is a link;
  - `git log -1 --format=%s` on branch `chore/toolkit-init` shows the init commit.

  Run it again on that branch. Expected: no duplicate import line, and no new commit unless something changed. Afterwards uninstall, remove the marketplace and delete the scratch dirs and cache.

- [ ] **Step 4: Commit.** `git add plugins/toolkit/commands/init.md plugins/toolkit/init`, then `git commit -m "feat: /toolkit:init sets up the project tooling folder"`.

### Task 3: Release commands read config from `.<name>/toolkit/release.json`

**Files:**
- Modify: `plugins/toolkit/release/config.md` (the "Where the config lives" section and the STOP message)
- Modify: `plugins/toolkit/commands/release-init.md` (Steps 1 and 4, and the final message)
- Modify: `plugins/toolkit/commands/release-check.md` (the setup line only, if it names `.claude/release.json`)

**Interfaces:**
- Consumes: the import line (Task 2).
- Produces: one rule in `config.md`. Find the folder as the first `CLAUDE.md` line matching `^@\.([A-Za-z0-9._-]+)/settings\.md`. Config = `.<name>/toolkit/release.json`. No import line → STOP "Run `/toolkit:init` first." Import present but no config → STOP "Run `/toolkit:release-init`."

- [ ] **Step 1: Edit `config.md`** to that rule, and replace every `.claude/release.json` in the plugin: `grep -rn "\.claude/release\.json" plugins/` → no output afterwards.
- [ ] **Step 2: Edit `release-init.md`.** It requires the import line (otherwise STOP and point to `/toolkit:init`), and writes to `.<name>/toolkit/release.json`. Its final message says to commit it through the normal flow.
- [ ] **Step 3: Verify** with `claude plugin validate plugins/toolkit`. Expected: passes, and lists `toolkit:init`, `toolkit:release-init` and `toolkit:release-check`.
- [ ] **Step 4: Commit.** `git commit -am "refactor: release config lives in the project tooling folder"`.

### Task 4: README, version, push

**Files:**
- Modify: `README.md` (add `/toolkit:init` to the commands; an "Install, then run `/toolkit:init`" line; the hook's behaviour in two sentences)
- Modify: `plugins/toolkit/.claude-plugin/plugin.json` (`version` → `1.2.0`)

- [ ] **Step 1: Update the README** as listed above.
- [ ] **Step 2: Bump the version, validate both manifests, and run the leak scan** from Global Constraints. Expected: two `✔ Validation passed`, and no output from the leak scan.
- [ ] **Step 3: Commit and push.** `git commit -am "docs: /toolkit:init and the startup hook; v1.2.0"`, then `git push`.
