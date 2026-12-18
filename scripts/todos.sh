#!/usr/bin/env bash
# Write every `todo` in data-dict.yaml to one HTML page, grouped by table,
# with links to the table, column or relationship on the dictionary page and
# to the upstream issues they mention.
#
#   scripts/todos.sh                  # writes _site/todos.html
#   scripts/todos.sh path/to/out.html
#
# Needs: the data-dict CLI and jq.
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
out="${1:-$root/_site/todos.html}"
mkdir -p "$(dirname "$out")"

# export-spec resolves the YAML to JSON; each todo is already HTML (<ul><li>).
# It reports every todo as a warning on stderr: show that only if it fails.
log="$(mktemp)"
trap 'rm -f "$log"' EXIT
if ! spec="$(data-dict export-spec "$root/data-dict.yaml" 2> "$log")"; then
  cat "$log" >&2
  exit 1
fi
echo "$spec" | jq -r '
  def esc: gsub("&"; "&amp;") | gsub("<"; "&lt;") | gsub(">"; "&gt;");
  # bare URLs in todos become links (they are never inside an <a> already)
  def links: gsub("(?<u>https?://[^\\s<>\"]*[^\\s<>\".,;:)])"; "<a href=\"\(.u)\">\(.u)</a>");
  def item($href; $label): "<li><a class=\"where\" href=\"index.html#\($href)\"><code>\($label | esc)</code></a>\(.todo | links)</li>";
  [ (.tables[] | . as $t
      | (select(.todo) | {table: $t.name, html: item($t.name; $t.name)}),
        (.columns[]? | select(.todo) | {table: $t.name, html: item("\($t.name).\(.name)"; .name)})),
    (.relationships[]? | select(.todo)
      | (.join | capture("^(?<t>[a-z0-9_]+)\\.").t) as $t
      | {table: $t, html: item($t; .join)}) ] as $todos
  | ($todos | map(.table) | unique) as $order
  | [.tables[].name] as $tables
  | "<!DOCTYPE html>
<html lang=\"en\">
<head>
<meta charset=\"utf-8\">
<meta name=\"viewport\" content=\"width=device-width, initial-scale=1\">
<title>Open todos · nflverse data dictionary</title>
<style>
  body { margin: 0; color: var(--ink); font: 1.05rem/1.55 var(--font-sans); }
  main > * { max-width: 50rem; }
  h1 { font-size: 2.6rem; line-height: 1.2; margin: .5rem 0 .25rem; }
  h2 { font-size: 1.3rem; font-weight: 600; margin: 2.2rem 0 .5rem; }
  .lead { color: var(--ink-soft); margin-top: 0; }
  code { font-family: var(--font-mono); font-size: .9em; }
  ul.todos { list-style: none; padding: 0; }
  ul.todos > li { border-left: 3px solid var(--rule); padding: .25rem 0 .25rem .9rem; margin: .75rem 0; }
  ul.todos ul { margin: .25rem 0; padding-left: 1.2rem; }
  a.where { font-weight: 600; text-decoration: none; }
  main a { color: var(--accent1); overflow-wrap: anywhere; }
</style>
</head>
<body>
<main>
<p><a href=\"index.html\">← Data dictionary</a></p>
<h1>Open todos</h1>
<p class=\"lead\">\($todos | length) open questions about the data, from the <code>todo</code>s in
<a href=\"https://github.com/nflverse/dictionary/blob/main/data-dict.yaml\">data-dict.yaml</a>.
Each links to its place in the dictionary and to the upstream issue, where one is reported.</p>
" + (($tables | map(select(. as $n | $order | index($n)))) + ($order - $tables)
     | map(. as $n | "<h2 id=\"\($n)\"><a href=\"index.html#\($n)\">\($n)</a></h2>\n<ul class=\"todos\">\n"
         + ([$todos[] | select(.table == $n) | .html] | join("\n")) + "\n</ul>")
     | join("\n"))
  + "\n</main>\n</body>\n</html>"
' > "$out"

"$root/scripts/theme.sh" "$out"

echo "wrote $out ($(grep -c '<li><a class="where"' "$out") todos)"
