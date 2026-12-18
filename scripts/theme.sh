#!/usr/bin/env bash
# Give a rendered page the look and the menu of nflverse.com: adds
# theme/head.html at the end of its <head> and theme/nav.html at the start of its
# <body>, uses the hub's icon, and copies theme/fonts/ next to the page. render.sh
# and todos.sh run it on their page.
#
#   scripts/theme.sh _site/index.html
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
page="$1"
tmp="$(mktemp)"
trap 'rm -f "$tmp"' EXIT

for tag in '</head>' '<body>'; do
  if [[ "$(grep -cxF "$tag" "$page")" -ne 1 ]]; then
    echo "theme.sh: expected one line with just $tag in $page" >&2
    exit 1
  fi
done

awk -v head="$root/theme/head.html" -v nav="$root/theme/nav.html" '
  function add(file,   line) { while ((getline line < file) > 0) print line; close(file) }
  !body && /^<link rel="icon"/ { next }
  $0 == "</head>" { print "<link rel=\"icon\" href=\"/images/favicon.png\">"; add(head) }
  { print }
  $0 == "<body>" { body = 1; add(nav) }
' "$page" > "$tmp"
cat "$tmp" > "$page"

mkdir -p "$(dirname "$page")/fonts"
cp "$root"/theme/fonts/* "$(dirname "$page")/fonts/"
