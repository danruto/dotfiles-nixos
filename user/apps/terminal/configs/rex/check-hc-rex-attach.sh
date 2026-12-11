#!/bin/sh
# sh ~/dotfiles-nixos/user/apps/terminal/configs/rex/check-hc-rex-attach.sh
# A pane whose terminal is removed or finished must end, not wait forever.
dir=$(dirname "$0")
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
fake() {
  printf '#!/bin/sh\n%s\n' "$1" > "$tmp/hc"
  chmod +x "$tmp/hc"
  timeout 3 sh "$dir/hc-rex-attach" "$tmp/hc" t1 || { echo "FAIL: $2"; exit 1; }
}
fake 'echo "{\"error\":{\"kind\":\"not_found\"}}" >&2; exit 3' "removed terminal (error on stderr)"
fake 'echo "{\"state\":\"finished\"}"' "finished terminal"
echo ok
