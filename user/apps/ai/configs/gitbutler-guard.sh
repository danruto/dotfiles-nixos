#!/usr/bin/env bash
# PreToolUse hook for Bash: in a GitButler repo, block git subcommands that
# rewrite branch state behind GitButler's back. Exit 2 feeds stderr to Claude.
input=$(cat)
cmd=$(jq -r '.tool_input.command // empty' <<<"$input")
dir=$(jq -r '.cwd // empty' <<<"$input")
[ -n "$cmd" ] || exit 0
common=$(git -C "${dir:-$PWD}" rev-parse --path-format=absolute --git-common-dir 2>/dev/null) || exit 0
[ -d "$common/gitbutler" ] || exit 0

re='(^|[;&|(`[:space:]])git([[:space:]]+-[Cc][[:space:]]+[^[:space:]]+|[[:space:]]+--?[^[:space:]]+)*[[:space:]]+(commit|switch|checkout|rebase|pull|reset)([[:space:]]|$)'
if [[ $cmd =~ $re ]]; then
  echo "gitbutler-guard: this repo is managed by GitButler; use \`but\` instead of \`git ${BASH_REMATCH[3]}\` (see \`but --help\`)." >&2
  exit 2
fi
exit 0
