#!/usr/bin/env bash
set -u
script="$(dirname "$0")/gitbutler-guard.sh"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
fail=0
git init -q -b main "$tmp/plain"
git init -q -b gitbutler/workspace "$tmp/gb"
mkdir "$tmp/gb/.git/gitbutler"

expect() {
  local code
  jq -n --arg c "$2" --arg d "$1" '{tool_input:{command:$c},cwd:$d}' | bash "$script" 2>/dev/null
  code=$?
  if [ "$code" = "$3" ]; then echo "ok   $4"; else echo "FAIL $4: exit $code, want $3"; fail=1; fi
}

expect "$tmp/gb" "git commit -m x" 2 "blocks commit in gitbutler"
expect "$tmp/gb" "cd sub && git -C . checkout main" 2 "blocks checkout with -C after &&"
expect "$tmp/gb" "git --no-pager pull" 2 "blocks pull with global flag"
expect "$tmp/gb" "git status && git diff" 0 "allows read-only git"
expect "$tmp/gb" "but commit -m x" 0 "allows but"
expect "$tmp/gb" "git log --grep=commit" 0 "allows subcommand word as an argument"
expect "$tmp/plain" "git commit -m x" 0 "allows commit in plain git"
expect "$tmp" "git commit -m x" 0 "outside a repo is allowed"
exit $fail
