#!/usr/bin/env bash
# Download the release assets the dictionary is validated against into data/.
# Datasets split by season: the latest season only (schemas don't change
# between seasons). Each file is saved as data/<dataset>.parquet, so the
# dictionary's `source` paths don't change from year to year. (data-dict
# 0.0.3 doesn't support globs in `source` yet, despite the spec.)
# Usage: scripts/download.sh [dataset ...]   (default: all)
set -euo pipefail

base="https://github.com/nflverse/nflverse-data/releases/download"
root="$(cd "$(dirname "$0")/.." && pwd)/data"

# The NFL season starts in September; before that the latest season is last year's.
year=$(date +%Y)
month=$(date +%-m)
latest=$(( month >= 9 ? year : year - 1 ))

# dataset | release tag | file pattern ({season} is replaced)
datasets="
pbp|pbp|play_by_play_{season}.parquet
players|players|players.parquet
rosters|rosters|roster_{season}.parquet
"

fetch() {
  local name="$1" tag="$2" file="$3"
  mkdir -p "$root"
  echo "Downloading $tag/$file to data/$name.parquet"
  curl -fsSL --retry 3 -o "$root/$name.parquet" "$base/$tag/$file"
}

wanted="${*:-all}"
echo "$datasets" | while IFS='|' read -r name tag pattern; do
  [ -z "$name" ] && continue
  if [ "$wanted" != "all" ] && ! [[ " $wanted " == *" $name "* ]]; then continue; fi
  fetch "$name" "$tag" "${pattern//\{season\}/$latest}"
done
