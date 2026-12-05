#!/usr/bin/env bash
# Tests for plugins/toolkit/hooks/ensure-links. Run: bash tests/ensure-links.test.sh
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT="$HERE/../plugins/toolkit/hooks/ensure-links"
ROOT="$(mktemp -d)"
trap 'rm -rf "$ROOT"' EXIT

FAILED=0
OUT=""
RC=0
REPO=""

# Fresh git repo in a new temp dir; sets REPO. Optional $1 is a sub path.
new_repo() {
  local base
  base="$(mktemp -d "$ROOT/case.XXXXXX")"
  REPO="$base/${1:-repo}"
  mkdir -p "$REPO"
  git init -q "$REPO"
}

run_script() {
  OUT="$(bash "$SCRIPT" "$REPO" 2>&1)"
  RC=$?
}

check() { # name, condition-result
  if [ "$2" = 0 ]; then echo "PASS $1"; else echo "FAIL $1"; FAILED=1; fi
}

t_noop_without_import() {
  new_repo; run_script
  [ $RC = 0 ] && [ -z "$OUT" ] && [ ! -e "$REPO/.superpowers" ] && [ ! -L "$REPO/.superpowers" ]
}

t_noop_without_import_line() {
  new_repo; printf '# Project\nSee docs.\n' > "$REPO/CLAUDE.md"; run_script
  local dots; dots="$(ls -A "$REPO" | grep -v -x -e .git -e CLAUDE.md)"
  [ $RC = 0 ] && [ -z "$OUT" ] && [ -z "$dots" ] \
    && [ ! -e "$REPO/.superpowers" ] && [ ! -L "$REPO/.superpowers" ]
}

t_creates_link() {
  new_repo; printf '@.acme/settings.md\n' > "$REPO/CLAUDE.md"; run_script
  [ $RC = 0 ] && [ -z "$OUT" ] && [ -L "$REPO/.superpowers" ] && [ -d "$REPO/.acme/.superpowers" ] || return 1
  echo x > "$REPO/.superpowers/x"
  [ -f "$REPO/.acme/.superpowers/x" ]
}

t_detects_import_with_crlf() {
  new_repo; printf '# Title\r\n@.acme/settings.md\r\n' > "$REPO/CLAUDE.md"; run_script
  [ $RC = 0 ] && [ -L "$REPO/.superpowers" ] || return 1
  echo x > "$REPO/.superpowers/x"
  [ -f "$REPO/.acme/.superpowers/x" ]
}

t_idempotent() {
  new_repo; printf '@.acme/settings.md\n' > "$REPO/CLAUDE.md"; run_script
  local before; before="$(ls -ld "$REPO/.superpowers")"
  echo keep > "$REPO/.acme/.superpowers/keep"
  run_script
  [ $RC = 0 ] && [ -z "$OUT" ] && [ -L "$REPO/.superpowers" ] \
    && [ "$(ls -ld "$REPO/.superpowers")" = "$before" ] && [ -f "$REPO/.acme/.superpowers/keep" ]
}

t_real_folder_left_alone() {
  new_repo; printf '@.acme/settings.md\n' > "$REPO/CLAUDE.md"
  mkdir "$REPO/.superpowers"; echo k > "$REPO/.superpowers/keep"; run_script
  [ $RC = 0 ] && [[ "$OUT" == toolkit:* ]] && [ "$(printf '%s\n' "$OUT" | wc -l | tr -d ' ')" = 1 ] \
    && [ -f "$REPO/.superpowers/keep" ] && [ ! -L "$REPO/.superpowers" ]
}

t_recreates_missing_target() {
  new_repo; printf '@.acme/settings.md\n' > "$REPO/CLAUDE.md"; run_script
  rm -rf "$REPO/.acme/.superpowers"
  run_script
  [ $RC = 0 ] && [ -z "$OUT" ] && [ -d "$REPO/.acme/.superpowers" ] && [ -L "$REPO/.superpowers" ] \
    && [ -d "$REPO/.superpowers" ]
}

t_link_in_path_with_spaces() {
  new_repo "a b/repo"; printf '@.acme/settings.md\n' > "$REPO/CLAUDE.md"; run_script
  [ $RC = 0 ] && [ -z "$OUT" ] && [ -L "$REPO/.superpowers" ] || return 1
  echo x > "$REPO/.superpowers/x"
  [ -f "$REPO/.acme/.superpowers/x" ]
}

t_rejects_dotdot_name() {
  new_repo; printf '@../settings.md\n' > "$REPO/CLAUDE.md"; run_script
  local parent; parent="$(dirname "$REPO")"
  [ $RC = 0 ] && [ -z "$OUT" ] && [ ! -e "$REPO/.superpowers" ] && [ ! -L "$REPO/.superpowers" ] \
    && [ ! -e "$parent/.superpowers" ] && [ ! -L "$parent/.superpowers" ]
}

t_relinks_after_repo_move() {
  new_repo; printf '@.acme/settings.md
' > "$REPO/CLAUDE.md"; run_script
  [ -L "$REPO/.superpowers" ] || return 1
  local moved; moved="$(dirname "$REPO")/moved"
  mv "$REPO" "$moved" || return 1
  REPO="$moved"; run_script
  [ $RC = 0 ] && [ -z "$OUT" ] && [ -L "$REPO/.superpowers" ] || return 1
  echo y > "$REPO/.superpowers/y"
  [ -f "$REPO/.acme/.superpowers/y" ]
}

for name in noop_without_import noop_without_import_line creates_link detects_import_with_crlf idempotent \
            real_folder_left_alone recreates_missing_target link_in_path_with_spaces \
            rejects_dotdot_name relinks_after_repo_move; do
  "t_$name"; check "$name" $?
done

exit $FAILED
