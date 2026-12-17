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
  body { font: 16px/1.5 system-ui, sans-serif; max-width: 52rem; margin: 2rem auto; padding: 0 1rem; color: #1a1a1a; }
  h1 { font-size: 1.6rem; margin-bottom: .25rem; }
  h2 { font-size: 1.15rem; margin: 2rem 0 .5rem; }
  .lead { color: #555; margin-top: 0; }
  ul.todos { list-style: none; padding: 0; }
  ul.todos > li { border-left: 3px solid #d0d7de; padding: .25rem 0 .25rem .9rem; margin: .75rem 0; }
  ul.todos ul { margin: .25rem 0; padding-left: 1.2rem; }
  a.where { font-weight: 600; text-decoration: none; }
  a { color: #0b5cad; overflow-wrap: anywhere; }
  @media (prefers-color-scheme: dark) {
    body { background: #111; color: #e6e6e6; } .lead { color: #aaa; }
    ul.todos > li { border-color: #444; } a { color: #6cb6ff; }
  }
</style>
</head>
<body>
<p><a href=\"index.html\">← nflverse data dictionary</a></p>
<h1>Open todos</h1>
<p class=\"lead\">\($todos | length) open questions about the data, from the <code>todo</code>s in
<a href=\"https://github.com/nflverse/dictionary/blob/main/data-dict.yaml\">data-dict.yaml</a>.
Each links to its place in the dictionary and to the upstream issue, where one is reported.</p>
" + (($tables | map(select(. as $n | $order | index($n)))) + ($order - $tables)
     | map(. as $n | "<h2 id=\"\($n)\"><a href=\"index.html#\($n)\">\($n)</a></h2>\n<ul class=\"todos\">\n"
         + ([$todos[] | select(.table == $n) | .html] | join("\n")) + "\n</ul>")
     | join("\n"))
  + "\n</body>\n</html>"
' > "$out"

echo "wrote $out ($(grep -c '<li><a class="where"' "$out") todos)"
