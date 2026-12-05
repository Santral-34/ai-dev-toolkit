---
name: task-completed
description: Finish a task branch - commit the work in logical commits, push the branch, open the development PR, and bring the GitHub issue up to date (comment and project status).
argument-hint: "[issue-number]"
disable-model-invocation: true
---

Finish the task on the current branch: commit, push, open the development PR, and update its GitHub
issue. The owner typed this command, which is their go-ahead to push and open the PR. Do not ask for
confirmation along the way; stop only where a step below says STOP. End with one report.

Run each git/gh command on its own (never chained with `&&`). Put temp files in the OS temp directory,
never in the repo. Follow the project's own rules in `CLAUDE.md` (and anything it imports) for commit
messages, attribution lines, PR text and branch targets; where they conflict with this skill, they win.

## Step 1 — Where we are

- Repo root: `git rev-parse --show-toplevel`. Work from there (this may be a worktree; that is fine).
- BRANCH = `git branch --show-current`. Empty (detached HEAD) → STOP.
- BASE, the branch development PRs target:
  1. `branches.integration` from `.<name>/toolkit/release.json`, where `<name>` comes from the first
     `CLAUDE.md` line matching `^@\.([a-z0-9][a-z0-9._-]*)/settings\.md`, if both exist;
  2. otherwise a target branch the project's `CLAUDE.md` names for PRs;
  3. otherwise the default branch: `gh repo view --json defaultBranchRef -q .defaultBranchRef.name`.
- BRANCH equals BASE, the production branch from `release.json`, or the default branch → STOP: "You
  are on <BRANCH>. Move the work to a task branch first." Do not commit there.
- `git fetch origin <BASE>` so later steps compare against an up-to-date `origin/<BASE>`.

## Step 2 — The issue

ISSUE, first match wins:
1. The argument, if given (`123` or `#123`).
2. The first number in BRANCH right after the start or a `/` and followed by `-` or `_`, for example
   `feat/139-whatsapp-login` → 139.
3. A `#NNN` reference in this branch's commit subjects: `git log origin/<BASE>..HEAD --format=%s`.
4. None → no issue. Step 6 is skipped; the report says so.

When found, check it really is an issue:
`gh issue view <ISSUE> --json number,title,state,url,body,comments`.
- `gh issue view` also returns pull requests: the `url` must contain `/issues/`. A `/pull/` URL → not an
  issue.
- For a number found by rule 2 or 3 (a guess, not the argument), the issue must also be `OPEN`.
- Either check fails, or the command fails → treat as no issue and say why in the report.

## Step 3 — Commit

`git status --porcelain`. Nothing to commit → say so and go to Step 4.

Otherwise read the changes (`git diff`, `git diff --cached`, and the untracked files) and group them into
logical commits, one concern each: feature code with its tests, a separate docs change, a separate
config change, and so on. For each group, stage the paths with their own `git add` commands and commit.

- Messages follow the repo's style (`git log -10 --format=%s`, usually conventional commits) and
  mention `#<ISSUE>` when there is one, the way past commits do.
- Never stage files that likely hold secrets (`.env*`, `*.pem`, `*.key`, `credentials*.json`,
  `*settings.local.json`, `appsettings.*.local.json` and the like) or build output. Leave them
  unstaged and list them in the report.
- Untracked files: stage only those that clearly belong to the task (new code, tests or docs that go
  with the changed files, or that the changes reference). Leave stray ones unstaged and list them:
  scratch scripts, screenshots, logs, temp output, editor files.
- Never stage files the project ignores; never use `git add -A` or `git add .`.
- **Secret scan before each commit.** Read the added lines of the staged diff (`git diff --cached -U0`,
  lines starting with `+`) for secret-like content: private key blocks (`-----BEGIN ... PRIVATE KEY`),
  passwords or keys in connection strings (`Password=`, `Pwd=`, `AccountKey=`, `SharedAccessKey=`), and
  tokens such as `ghp_`, `github_pat_`, `sk_live_`, `xox[bp]-`, `AKIA…`, `AIza…`, or a long random value
  assigned to a name containing `secret`, `token`, `password` or `apikey`. A hit → unstage everything
  from that commit (`git restore --staged <paths>`) and STOP before any commit or push, listing file and
  line. A false positive is the owner's call, made by committing that file by hand.

## Step 4 — Push

The branch has no commits beyond BASE (`git rev-list --count origin/<BASE>..HEAD` is 0) → STOP: "No
commits to open a PR for."

`git push -u origin <BRANCH>`

Rejected as non-fast-forward → STOP and report: the remote branch has commits this one lacks. Never
force-push. Any other failure → STOP and report the error.

## Step 5 — Development PR

Existing PR for this branch: `gh pr list --head <BRANCH> --state open --json number,url,baseRefName`.

- One exists → reuse it. If its base is not BASE, say so in the report; do not retarget it.
- None → create it. Title: in the style of recent PRs (`gh pr list --state merged --limit 5 --json title`),
  usually `<type>(<scope>): <summary> (#<ISSUE>)`. Keep the title plain ASCII (no em dashes or smart
  quotes): some Windows shells corrupt non-ASCII command-line arguments. The body goes through a file, so
  it may use any characters. Body, written to a temp file:
  - `## Summary`: two to five bullets on what changed and why, from the commits and the issue;
  - `## Testing`: what was run or checked, as far as this session knows; say plainly when nothing was;
  - `Refs #<ISSUE>` when there is an issue. Use `Closes #<ISSUE>` only if BASE is the default branch
    and the project closes issues on merge; otherwise `Refs`, because closing keywords only act on
    the default branch.
  - Any attribution line the project's rules require.

  `gh pr create --base <BASE> --head <BRANCH> --title "<title>" --body-file <file>`

Capture PR_NUMBER and PR_URL.

## Step 6 — Update the issue

Skip when there is no issue.

**Comment.** Look through the issue's comments (from Step 2) for one that already covers this work: it
contains PR_URL, `#<PR_NUMBER>` not followed by another digit (so `#21` does not match `#213`), or
BRANCH as a whole word. Found → do not add another. Otherwise post one comment,
written to a temp file and posted with `gh issue comment <ISSUE> --body-file <file>`:

```
Development PR: #<PR_NUMBER> (`<BRANCH>` → `<BASE>`)

<two to five bullets: what was done, from the commits>

<one line on what is left, if anything: open questions, follow-ups, manual checks>
```

Do not close the issue: it closes when the work ships. `/toolkit:release-tag` offers to close the
issues a release shipped and move them to Done.

**Project status.** Find the issue's project items and their Status field with GraphQL. Write the query
to a temp file and run
`gh api graphql -f owner=<owner> -f repo=<repo> -F num=<ISSUE> -F query=@<file>`
(`-f` sends a string as is; `-F` converts types, which `num` needs as an integer)
(`<owner>/<repo>` from `gh repo view --json owner,name`):

```graphql
query($owner:String!,$repo:String!,$num:Int!){repository(owner:$owner,name:$repo){issue(number:$num){
  projectItems(first:10){nodes{id
    project{id title field(name:"Status"){... on ProjectV2SingleSelectField{id options{id name}}}}
    fieldValueByName(name:"Status"){... on ProjectV2ItemFieldSingleSelectValue{name optionId}}}}}}}
```

For each project item that has a Status field:
- TARGET = the first option whose name contains "review" (any case). None → leave it and say so.
- Only move forward: options are listed in board order. If the current status is TARGET or comes
  after it (for example Done), leave it.
- Otherwise:
  `gh project item-edit --id <item id> --project-id <project id> --field-id <field id> --single-select-option-id <TARGET id>`

No project items → say "issue is not on a project board". A permissions error (the token lacks the
`project` scope) → do not stop; report it with the fix: `gh auth refresh -s project`.

## Step 7 — Report

One short report:
- Branch and BASE.
- Commits made (short SHA and subject), or "nothing to commit".
- Push result.
- PR: number, URL, and whether it was created or reused.
- Issue: number, comment added or already present, status before → after per project (or why not).
- Files left unstaged on purpose, and anything that stopped or failed.
