# Release notes reference

Shared by `/toolkit:release` (Step 3) and `/toolkit:release-tag` (Step 5). It DRAFTS ONLY: it writes no
files and commits nothing. The caller decides where each output goes.

Inputs: the loaded config (see `config.md`), the release range `origin/<P>..origin/<I>`, and VERSION
when versioning is enabled.

## Step 1 — Gather commits

`git log origin/<P>..origin/<I> --no-merges --pretty=format:"%h %s"`

Count them and state the count up front. When called from `/toolkit:release-tag` after the merge, the
range is `"<MERGE_SHA>^1..<MERGE_SHA>"` instead: exactly what the release merged, with no previous tag
needed (quote it; PowerShell mangles `^` unquoted).

If the range is large (more than 40 commits), do not write one bullet per commit: group by area,
summarise each group in one or two lines.

## Step 2 — Categorise

By conventional-commit prefix:

- `feat!`, `fix!` or a `BREAKING CHANGE` footer → **Breaking Changes**
- `feat` → **Features**
- `fix` → **Fixes**
- `perf`, `refactor`, `docs` → **Improvements**
- no recognised prefix → **Other**
- leave out `chore`, `ci`, `build`, `test` and `style` unless clearly user-facing

Take PR and issue numbers from the `(#NNN)` already in commit subjects. Do not call `gh pr list` for them.

## Step 3 — Produce the outputs

Write in `changelog.language`. Order items by significance, not by date.

**A. Summary**, one line for the `{summary}` placeholder of `releasePr.title`: the two or three most
significant changes, with their issue numbers, under about 100 characters. Match the wording of past
release PR titles (`gh pr list --base <P> --state merged --limit 5 --json title`).

**B. Release notes body**: Markdown sections in the order Breaking Changes, Features, Fixes,
Improvements, Other. Leave out empty sections. One line per item, `(#NNN)` plain (GitHub links it).

**C. Changelog entry**, by `changelog.style` (date = today, `YYYY-MM-DD`):

- `keep-a-changelog`: a `## [<VERSION>] - <date>` section with `### Added`, `### Changed`,
  `### Fixed`, `### Removed` subsections as needed (Features → Added, Fixes → Fixed, Breaking Changes and
  Improvements → Changed or Removed). If the file's `## [Unreleased]` section has entries, fold the
  ones that describe changes in this range into the new section and say which ones you moved.
- `table-row`: read the file's table header and write one row in the same column order, with the tag
  cell as `` `<TAG(VERSION)>` ``, the date, and a one-paragraph summary.
- `none`: no changelog entry.

With versioning disabled, there is no VERSION: skip C (the changelog needs a version to key on) and
say so.

## Step 4 — Approve

Present A, B and C (when produced). Then AskUserQuestion: Approve / Edit (revise and present again) /
Skip. Skip means: no changelog entry, and the release notes body falls back to GitHub's generated
notes when the release is published.
