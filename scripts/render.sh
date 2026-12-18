#!/usr/bin/env bash
# Render the dictionary page, then drop the profile charts that say nothing:
# those of identifiers, names and free text, whose bars are only the values
# that happen to be most frequent (e.g. pbp's game_id, the games with the
# most plays). data-dict has no option to hide a column's chart, so this
# edits the dictionary JSON the page embeds.
#
#   scripts/render.sh                  # writes _site/index.html
#   scripts/render.sh path/to/out.html
#
# A chart is dropped for
# - bar charts of common values (strings, booleans, enums) whose bars, the 20
#   most common values, cover less than half of the non-missing rows: IDs,
#   names, coaches, colleges, dates, clock times, descriptions. Categories
#   keep theirs, also long-tailed ones such as injuries or personnel.
# - number(id) histograms whose observed range spans more than 100: play_id,
#   trade_id, the game IDs of other sites. Jersey numbers keep theirs.
# The sample values and the missing meter stay.
#
# Needs: the data-dict CLI and jq.
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
out="${1:-$root/_site/index.html}"
mkdir -p "$(dirname "$out")"

# render reports every todo as a warning on stderr: show that only if it fails.
log="$(mktemp)"
tmp="$(mktemp -d)"
trap 'rm -rf "$log" "$tmp"' EXIT
if ! data-dict render "$root/data-dict.yaml" -o "$out" > /dev/null 2> "$log"; then
  cat "$log" >&2
  exit 1
fi

# The page embeds the dictionary on one line:
# <script type="application/json" id="dict">{...}</script>
open='<script type="application/json" id="dict">'
close='</script>'
n="$(grep -nF "$open" "$out" | cut -d: -f1)"
if [[ "$(wc -l <<< "$n")" -ne 1 || -z "$n" ]]; then
  echo "render.sh: expected one embedded dictionary in $out" >&2
  exit 1
fi
line="$(sed -n "${n}p" "$out")"
json="${line#"$open"}"
json="${json%"$close"}"
if [[ "$open$json$close" != "$line" ]]; then
  echo "render.sh: line $n of $out isn't just the embedded dictionary" >&2
  exit 1
fi
printf '%s' "$json" > "$tmp/json"

# The columns whose chart goes (see the top of this file); $rows is the
# table's row count.
nochart='def nochart($rows):
  .profile as $p
  | if $p.common_values != null then
      ($rows - ($p.missing // 0)) as $present
      | $present > 0
        and ([$p.common_values.values[].count] | add) < $present / 2
    elif .type == "number(id)" and $p.histogram != null then
      $p.range.max - $p.range.min > 100
    else false end;'

# data-dict escapes `<` as \u003c inside the embedded JSON; jq writes it
# back literally, so escape it again (JSON syntax itself has no `<`).
jq -c "$nochart"'
  .tables[] |= (.rows as $rows | .columns[] |= (
    if .profile != null and nochart($rows)
    then del(.profile.common_values, .profile.histogram) else . end))
' "$tmp/json" | sed 's/</\\u003c/g' > "$tmp/json.new"

{
  sed -n "1,$((n - 1))p" "$out"
  printf '%s%s%s\n' "$open" "$(cat "$tmp/json.new")" "$close"
  sed -n "$((n + 1)),\$p" "$out"
} > "$tmp/page"
mv "$tmp/page" "$out"

# The look and the menu of nflverse.com
"$root/scripts/theme.sh" "$out"

dropped="$(jq "$nochart"'
  [.tables[] | .rows as $rows | .columns[]
   | select(.profile != null and nochart($rows))] | length
' "$tmp/json")"
echo "wrote $out (charts dropped for $dropped columns)"
