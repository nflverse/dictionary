#!/usr/bin/env bash
# Download the data the dictionary describes and write one parquet file per
# table to data/<table>.parquet, the dictionary's `source` paths.
#
#   scripts/data.sh                  # all seasons since 1999 (site build)
#   scripts/data.sh --latest         # latest season only (validation)
#   scripts/data.sh pbp rosters      # only these tables
#
# Downloaded files are kept in cache/ with a manifest of each release asset's
# `updated_at` and size (from the GitHub API). Only new or changed assets are
# downloaded, in parallel with `curl --parallel`, and a table is only rebound
# when one of its files changed. Datasets split by season are bound with
# DuckDB (`union_by_name`, so columns added in later seasons are kept).
#
# Needs: gh (authenticated, or GH_TOKEN), jq, curl >= 7.66 and the DuckDB CLI
# (`duckdb` on PATH, or set DUCKDB).
set -euo pipefail

min_season=1999
duckdb="${DUCKDB:-duckdb}"

# table | repo | release tag | file name ({season} marks files split by season)
# | first season, if not $min_season
# A tag `branch:<name>` takes the file from that branch of the repo instead of
# a release (file name = its path in the repo; no {season}).
tables="
pbp|nflverse/nflverse-data|pbp|play_by_play_{season}.parquet|2001
players|nflverse/nflverse-data|players|players.parquet
rosters|nflverse/nflverse-data|rosters|roster_{season}.parquet
combine|nflverse/nflverse-data|combine|combine.parquet
contracts|nflverse/nflverse-data|contracts|historical_contracts.parquet
depth_charts|nflverse/nflverse-data|depth_charts|depth_charts_{season}.parquet|2025
draft_picks|nflverse/nflverse-data|draft_picks|draft_picks.parquet
espn_qbr|nflverse/nflverse-data|espn_data|qbr_season_level.parquet
ff_rankings|dynastyprocess/data|branch:master|files/db_fpecr.parquet
ff_opportunity_weekly|ffverse/ffopportunity|latest-data|ep_weekly_{season}.parquet
ff_opportunity_pbp_pass|ffverse/ffopportunity|latest-data|ep_pbp_pass_{season}.parquet
ff_opportunity_pbp_rush|ffverse/ffopportunity|latest-data|ep_pbp_rush_{season}.parquet
ftn_charting|nflverse/nflverse-data|ftn_charting|ftn_charting_{season}.parquet
injuries|nflverse/nflverse-data|injuries|injuries_{season}.parquet
ngs_passing|nflverse/nflverse-data|nextgen_stats|ngs_passing.parquet
ngs_receiving|nflverse/nflverse-data|nextgen_stats|ngs_receiving.parquet
ngs_rushing|nflverse/nflverse-data|nextgen_stats|ngs_rushing.parquet
officials|nflverse/nflverse-data|officials|officials.parquet
participation|nflverse/nflverse-data|pbp_participation|pbp_participation_{season}.parquet
pfr_passing|nflverse/nflverse-data|pfr_advstats|advstats_season_pass.parquet
pfr_advstats_season_rush|nflverse/nflverse-data|pfr_advstats|advstats_season_rush.parquet
pfr_advstats_season_rec|nflverse/nflverse-data|pfr_advstats|advstats_season_rec.parquet
pfr_advstats_season_def|nflverse/nflverse-data|pfr_advstats|advstats_season_def.parquet
pfr_advstats_week_pass|nflverse/nflverse-data|pfr_advstats|advstats_week_pass_{season}.parquet|2018
pfr_advstats_week_rush|nflverse/nflverse-data|pfr_advstats|advstats_week_rush_{season}.parquet|2018
pfr_advstats_week_rec|nflverse/nflverse-data|pfr_advstats|advstats_week_rec_{season}.parquet|2018
pfr_advstats_week_def|nflverse/nflverse-data|pfr_advstats|advstats_week_def_{season}.parquet|2018
player_stats_week|nflverse/nflverse-data|stats_player|stats_player_week_{season}.parquet|2001
player_stats_reg|nflverse/nflverse-data|stats_player|stats_player_reg_{season}.parquet|2001
team_stats_week|nflverse/nflverse-data|stats_team|stats_team_week_{season}.parquet|2001
team_stats_reg|nflverse/nflverse-data|stats_team|stats_team_reg_{season}.parquet|2001
schedules|nflverse/nflverse-data|schedules|games.parquet
snap_counts|nflverse/nflverse-data|snap_counts|snap_counts_{season}.parquet|2013
trades|nflverse/nflverse-data|trades|trades.parquet
transactions|nflverse/nflverse-data|transactions|transactions_{season}.parquet|1990
"
# Described in the dictionary, but not published as parquet yet: dynastyprocess
# only has .rds and .csv. Skipped until the data pipeline publishes parquet.
pending="ff_playerids"

latest_only=false
wanted=()
for arg in "$@"; do
  if [ "$arg" = "--latest" ]; then latest_only=true; else wanted+=("$arg"); fi
done
if [ ${#wanted[@]} -gt 0 ]; then
  pattern="^($(IFS='|'; echo "${wanted[*]}"))\|"
  tables="$(echo "$tables" | grep -E "$pattern" || true)"
fi

root="$(cd "$(dirname "$0")/.." && pwd)"
cache="$root/cache"
data="$root/data"
mkdir -p "$cache" "$data"
assets_manifest="$cache/assets.tsv"   # path <TAB> updated_at size
outputs_manifest="$cache/outputs.tsv" # table <TAB> key of the files it was built from
touch "$assets_manifest" "$outputs_manifest"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

lookup() { awk -F'\t' -v k="$2" '$1 == k { print $2 }' "$1"; }
store() { # file key value
  awk -F'\t' -v k="$2" '$1 != k' "$1" > "$1.tmp"
  printf '%s\t%s\n' "$2" "$3" >> "$1.tmp"
  mv "$1.tmp" "$1"
}

# Release assets: name, updated_at, size, url (one API listing per release).
# For repo files: path, blob sha, size, raw url.
for release in $(echo "$tables" | awk -F'|' 'NF { print $2 "@" $3 }' | sort -u); do
  repo="${release%@*}"
  tag="${release#*@}"
  if [[ "$tag" == branch:* ]]; then
    branch="${tag#branch:}"
    echo "$tables" | awk -F'|' -v r="$repo" -v t="$tag" '$2 == r && $3 == t { print $4 }' |
      while read -r path; do
        gh api "repos/$repo/contents/$path?ref=$branch" \
          --jq '[.path, .sha, (.size | tostring), .download_url] | @tsv'
      done > "$work/${release//\//_}.tsv"
    continue
  fi
  id="$(gh api "repos/$repo/releases/tags/$tag" --jq .id)"
  gh api --paginate "repos/$repo/releases/$id/assets?per_page=100" \
    --jq '.[] | [.name, .updated_at, (.size | tostring), .browser_download_url] | @tsv' \
    > "$work/${release//\//_}.tsv"
done

# Files each table needs: table <TAB> path <TAB> stamp <TAB> url
: > "$work/files.tsv"
echo "$tables" | while IFS='|' read -r name repo tag file first; do
  [ -z "$name" ] && continue
  # depth_charts changed its schema in 2025, and nflfastR dropped 1999 and 2000
  # (pbp, player and team stats); the dictionary describes the seasons after
  first="${first:-$min_season}"
  listing="$work/${repo//\//_}@$tag.tsv"
  if [[ "$file" == *"{season}"* ]]; then
    regex="^${file//./[.]}$"
    regex="${regex/\{season\}/[0-9][0-9][0-9][0-9]}"
    selected="$(awk -F'\t' -v re="$regex" -v min="$first" '
      $1 ~ re { s = $1; gsub(/[^0-9]/, "", s); s = substr(s, length(s) - 3); if (s + 0 >= min) print s "\t" $0 }
    ' "$listing" | sort -n)"
    if $latest_only; then
      selected="$(echo "$selected" | tail -n 1)"
    fi
  else
    selected="$(awk -F'\t' -v f="$file" '$1 == f { print "0\t" $0 }' "$listing")"
  fi
  if [ -z "$selected" ]; then
    echo "No files for $name in $repo@$tag" >&2
    exit 1
  fi
  echo "$selected" | awk -F'\t' -v t="$name" -v dir="$cache/$name" \
    '{ print t "\t" dir "/" $2 "\t" $3 " " $4 "\t" $5 }' >> "$work/files.tsv"
done

# Download new or changed assets in parallel
: > "$work/curl.cfg"
n_all=0
n_new=0
while IFS=$'\t' read -r name path stamp url; do
  n_all=$((n_all + 1))
  if [ -f "$path" ] && [ "$(lookup "$assets_manifest" "$path")" = "$stamp" ]; then continue; fi
  n_new=$((n_new + 1))
  printf 'url = "%s"\noutput = "%s"\n' "$url" "$path" >> "$work/curl.cfg"
done < "$work/files.tsv"
echo "$n_all files, $n_new to download"
if [ "$n_new" -gt 0 ]; then
  curl --parallel --parallel-max 8 --fail --location --retry 3 --silent --show-error \
    --create-dirs --config "$work/curl.cfg"
  while IFS=$'\t' read -r name path stamp url; do
    store "$assets_manifest" "$path" "$stamp"
  done < "$work/files.tsv"
fi

# Write data/<table>.parquet
for name in $(cut -f1 "$work/files.tsv" | uniq); do
  out="$data/$name.parquet"
  awk -F'\t' -v t="$name" '$1 == t' "$work/files.tsv" > "$work/table.tsv"
  key="$(awk -F'\t' '{ n = split($2, p, "/"); printf "%s %s;", p[n], $3 }' "$work/table.tsv")"
  if [ -f "$out" ] && [ "$(lookup "$outputs_manifest" "$name")" = "$key" ]; then
    echo "$name: unchanged"
    continue
  fi
  n="$(wc -l < "$work/table.tsv" | tr -d ' ')"
  if [ "$n" -eq 1 ]; then
    cp "$(cut -f2 "$work/table.tsv")" "$out"
    echo "$name: 1 file"
  else
    list="$(cut -f2 "$work/table.tsv" | sed "s/.*/'&'/" | paste -sd, -)"
    "$duckdb" -c "COPY (SELECT * FROM read_parquet([$list], union_by_name = true)) TO '$out' (FORMAT parquet, COMPRESSION zstd)" > /dev/null
    echo "$name: $n files"
  fi
  store "$outputs_manifest" "$name" "$key"
done

for name in $pending; do
  echo "$name: skipped, no parquet published yet" >&2
done

# Tell GitHub Actions whether the cache should be saved again
if [ -n "${GITHUB_OUTPUT:-}" ]; then
  if [ "$n_new" -gt 0 ]; then echo "changed=true"; else echo "changed=false"; fi >> "$GITHUB_OUTPUT"
fi
