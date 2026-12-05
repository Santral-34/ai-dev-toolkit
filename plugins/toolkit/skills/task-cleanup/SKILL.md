---
name: task-cleanup
description: After a task's development PR is merged, delete its local branch and the git worktree that holds it, if any. Refuses when the PR is not merged or local work would be lost.
argument-hint: "[branch-or-PR-number]"
disable-model-invocation: true
---

Clean up after a finished task: once its development PR is merged, remove the task's worktree (if it
has one) and delete its local branch. The owner typed this command, which is their go-ahead to delete
both. Do not ask along the way. Every safety check below runs BEFORE anything is deleted, and any
failed check STOPs with nothing deleted. End with one report.

Run each git/gh command on its own (never chained with `&&`). Quote every git argument that contains
`^`, `{` or `}` (PowerShell mangles them unquoted). Never use `--force` on `git worktree remove`, and
never delete a remote branch: this skill cleans up local state only.

## Step 1 — The target branch and PR

- BASE: `branches.integration` from `.<name>/toolkit/release.json` (where `<name>` is from the first
  `CLAUDE.md` line matching `^@\.([a-z0-9][a-z0-9._-]*)/settings\.md`), else the default branch
  (`gh repo view --json defaultBranchRef -q .defaultBranchRef.name`).
- Argument `$ARGUMENTS`:
  - a number (`212` or `#212`) → that PR:
    `gh pr view <n> --json number,headRefName,state,mergedAt,headRefOid,baseRefName,url`.
    BRANCH is its `headRefName`. Use this PR; do not look it up again by branch name.
  - anything else → BRANCH is the argument;
  - empty → BRANCH = `git branch --show-current` (empty, a detached HEAD → STOP: "Name the branch or PR").
- BRANCH equals BASE, the production branch from `release.json`, or the default branch → STOP: "Refusing
  to delete <BRANCH>."
- `git rev-parse --verify --quiet refs/heads/<BRANCH>` fails → there is no local branch. Still check
  Step 4 for a leftover worktree, then report.

## Step 2 — The PR is merged into BASE

Skip the lookup if Step 1 already has the PR. Otherwise:
`gh pr list --head <BRANCH> --state all --limit 10 --json number,state,mergedAt,headRefOid,baseRefName,url`

- No PR → STOP: "No PR found for <BRANCH>; nothing deleted."
- An open PR for the same branch → STOP: the branch is still in use.
- Take the merged one (`state == "MERGED"`); if there are several, the most recent `mergedAt`. None
  merged → STOP: "PR #<n> is <state>; nothing deleted."
- Its `baseRefName` is not BASE → STOP: "PR #<n> was merged into <base>, not <BASE>; nothing deleted."

→ PR_NUMBER, PR_URL, HEAD_OID (`headRefOid`, the last commit the PR carried).

## Step 3 — No local commit would be lost

The PR may have been squash-merged, so `git branch -d` would refuse even when everything shipped.
Check against the PR's own head instead (skip if there is no local branch):

- Make sure HEAD_OID is present: `git cat-file -e "<HEAD_OID>^{commit}"`. Missing →
  `git fetch origin "pull/<PR_NUMBER>/head"` (works on GitHub even after the remote branch is deleted),
  then check again. Still missing → STOP and report.
- `git merge-base --is-ancestor <BRANCH> <HEAD_OID>` must succeed: every local commit on BRANCH is in
  what the PR merged. Fails → STOP: list the extra commits with
  `git log --oneline "<HEAD_OID>..<BRANCH>"`; they were never part of the PR.

## Step 4 — The worktree: check everything first

`git worktree list --porcelain`. The first entry is the main checkout, MAIN. Look for a non-main entry
whose `branch` line is `refs/heads/<BRANCH>` → WT (its `worktree` path). Also note whether MAIN itself
has BRANCH checked out.

**WT found.** Run all of these checks before removing anything:

1. **Not from inside it.** If this session's folder is WT or inside it (compare `pwd` and
   `git rev-parse --show-toplevel` with WT) → STOP: "This session is running inside the worktree, which
   Windows will not let git delete cleanly. Run `/toolkit:task-cleanup <BRANCH>` from the main checkout
   (<MAIN>)." A half-removed worktree is worse than none.
2. **No uncommitted or untracked files:** `git -C <WT> status --porcelain`. Not empty → STOP and list them.
3. **No ignored files worth keeping:** `git -C <WT> status --porcelain --ignored`, lines starting `!!`.
   Build output and dependency folders are fine to lose: `bin/`, `obj/`, `node_modules/`, `dist/`,
   `build/`, `out/`, `target/`, `.vs/`, `.idea/`, `__pycache__/`, `.pytest_cache/`, `coverage/`,
   `*.log`, and the toolkit's own `.superpowers` link and `.<name>/.superpowers/` scratch folder. Anything
   else (local settings, `.env*`, `*.local.json`, `appsettings.Development.json`, keys, data files) →
   STOP and list it: the owner moves or deletes it, then runs this command again.
4. **Not locked:** the WT entry in `git worktree list --porcelain` has no `locked` line. Locked → STOP and
   report the reason; unlocking is the owner's call.
5. **Links inside it.** `find "<WT>" -type l -not -path "*/.git/*"` (Git Bash shows Windows junctions as
   links). `git worktree remove` follows them and empties their targets. For each link found, note it.

All checks pass → remove:
- Each link from check 5, the link itself only. On Windows, in Git Bash:
  `MSYS2_ARG_CONV_EXCL='*' cmd /c rmdir "$(cygpath -w "<link>")"` (the same form `hooks/ensure-links`
  uses; rmdir without `/s` removes the junction, never its target's contents). Elsewhere: `rm "<link>"`
  (no `-r`). Check it is gone (`[ -e "<link>" ]` is false) before going on; still there → STOP.
- `git -C <MAIN> worktree remove "<WT>"`
- It fails (common on Windows: an editor, terminal or running app holds a file) → check whether the
  folder still exists (`ls "<WT>"`) and whether git still lists the worktree. Report exactly what is
  left, ask the owner to close what holds it, delete the leftover folder by hand, then run
  `git worktree prune`. STOP before deleting the branch.
- `git -C <MAIN> worktree prune`

**BRANCH checked out in MAIN instead:**
- `git -C <MAIN> status --porcelain --untracked-files=no` not empty → STOP: uncommitted changes on the
  branch; nothing deleted.
- `git -C <MAIN> switch <BASE>`, then `git -C <MAIN> pull --ff-only`. The pull failing is not a reason
  to stop; report it.

## Step 5 — Delete the local branch

Skip if Step 1 found no local branch. Note its last SHA first: `git rev-parse <BRANCH>`.

`git -C <MAIN> branch -D <BRANCH>`

`-D` (instead of `-d`) is needed after a squash merge, and is safe here because Step 3 proved every
local commit is in the merged PR.

## Step 6 — Report

- Branch deleted, with its last SHA so it can be restored (`git branch <BRANCH> <sha>`), or why not.
- Worktree removed (path, and any links unlinked first), none found, or what is left and why.
- The merged PR: number and URL.
- Whether the remote branch still exists: `git ls-remote --heads origin <BRANCH>`. This skill leaves it
  alone; mention `git push origin --delete <BRANCH>` if the owner wants it gone.
- Where MAIN is now (branch), if this skill switched it.
