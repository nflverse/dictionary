#!/usr/bin/env bash
# Download the data the dictionary is validated against into data/.
# Datasets split by season: the latest season only (schemas don't change
# between seasons). If that season isn't released yet, the one before it.
# Each file is saved as data/<table>.parquet, so the dictionary's `source`
# paths don't change from year to year. (data-dict 0.0.3 doesn't support
# globs in `source` yet, despite the spec.) .rds files are converted to
# parquet with R and arrow.
# Usage: scripts/download.sh [table ...]   (default: all)
set -euo pipefail

nflverse="https://github.com/nflverse/nflverse-data/releases/download"
root="$(cd "$(dirname "$0")/.." && pwd)/data"

# The NFL season starts in September; before that the latest season is last year's.
year=$(date +%Y)
month=$(date +%-m)
latest=$(( month >= 9 ? year : year - 1 ))

# table | URL ({season} is replaced)
datasets="
pbp|$nflverse/pbp/play_by_play_{season}.parquet
players|$nflverse/players/players.parquet
rosters|$nflverse/rosters/roster_{season}.parquet
combine|$nflverse/combine/combine.parquet
contracts|$nflverse/contracts/historical_contracts.parquet
depth_charts|$nflverse/depth_charts/depth_charts_{season}.parquet
draft_picks|$nflverse/draft_picks/draft_picks.parquet
espn_qbr|$nflverse/espn_data/qbr_season_level.parquet
ff_playerids|https://github.com/dynastyprocess/data/raw/master/files/db_playerids.rds
ff_rankings|https://github.com/dynastyprocess/data/raw/master/files/db_fpecr_latest.rds
ff_opportunity|https://github.com/ffverse/ffopportunity/releases/download/latest-data/ep_weekly_{season}.parquet
ftn_charting|$nflverse/ftn_charting/ftn_charting_{season}.parquet
injuries|$nflverse/injuries/injuries_{season}.parquet
ngs_passing|$nflverse/nextgen_stats/ngs_passing.parquet
ngs_receiving|$nflverse/nextgen_stats/ngs_receiving.parquet
ngs_rushing|$nflverse/nextgen_stats/ngs_rushing.parquet
officials|$nflverse/officials/officials.parquet
participation|$nflverse/pbp_participation/pbp_participation_{season}.parquet
pfr_passing|$nflverse/pfr_advstats/advstats_season_pass.parquet
player_stats|$nflverse/stats_player/stats_player_week_{season}.parquet
team_stats|$nflverse/stats_team/stats_team_week_{season}.parquet
schedules|$nflverse/schedules/games.parquet
snap_counts|$nflverse/snap_counts/snap_counts_{season}.parquet
trades|$nflverse/trades/trades.parquet
"

fetch() {
  local name="$1" url="$2"
  local out="$root/$name.parquet"
  mkdir -p "$root"
  if [[ "$url" == *.rds ]]; then
    local tmp
    tmp="$(mktemp)"
    curl -fsSL --retry 3 -o "$tmp" "$url" || { rm -f "$tmp"; return 1; }
    Rscript -e 'arrow::write_parquet(readRDS(commandArgs(TRUE)[1]), commandArgs(TRUE)[2])' \
      "$tmp" "$out" || { rm -f "$tmp"; return 1; }
    rm -f "$tmp"
  else
    # `|| return` is needed: set -e is off inside the caller's `||` fallback
    curl -fsSL --retry 3 -o "$out" "$url" || return 1
  fi
  echo "data/$name.parquet <- $url"
}

wanted="${*:-all}"
echo "$datasets" | while IFS='|' read -r name url; do
  [ -z "$name" ] && continue
  if [ "$wanted" != "all" ] && ! [[ " $wanted " == *" $name "* ]]; then continue; fi
  if [[ "$url" == *"{season}"* ]]; then
    fetch "$name" "${url//\{season\}/$latest}" 2>/dev/null ||
      fetch "$name" "${url//\{season\}/$((latest - 1))}"
  else
    fetch "$name" "$url"
  fi
done
