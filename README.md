# nflverse data dictionary

One data dictionary for the nflverse datasets, written in
[data-dict.yaml](https://data-dict.tidyverse.org) and published at
<https://nflverse.github.io/dictionary/> (later `nflverse.com/dictionary/`).

It replaces the CSV and JSON dictionaries in
[`nflreadr/data-raw`](https://github.com/nflverse/nflreadr/tree/main/data-raw):
one language-neutral source that is updated and published independently of
any package release.

## What's in it

`data-dict.yaml` describes 24 tables: pbp, players, rosters, combine,
contracts, depth_charts, draft_picks, espn_qbr, ff_playerids, ff_rankings,
ff_opportunity, ftn_charting, injuries, ngs_passing, ngs_receiving,
ngs_rushing, officials, participation, pfr_passing, player_stats, team_stats,
schedules, snap_counts and trades. For each:

- a description with the grain (what a row is, with its key), the seasons
  covered and the source;
- every column described and typed: number measures (`id`, `ordinal`,
  `quantity`) with units where known, enums for fixed sets of values, ranges
  over all covered seasons;
- primary keys where the data has a clean one, and relationships: player IDs
  to `players.gsis_id` (checked), PFR IDs to `players.pfr_id` (documented
  only, see below), game IDs to `schedules.game_id`, participation and
  ftn_charting to pbp;
- `todo`s for open questions about the data itself (IDs missing from players,
  dirty values, tables without a clean key). data-dict reports each as an S31
  warning; that list is the remaining work.

The page shows each table's row count and value profiles from the data of
all covered seasons.

## Repo layout

- `data-dict.yaml`: the dictionary.
- `scripts/data.sh`: downloads the data and writes `data/<table>.parquet`,
  the dictionary's `source` paths.
- `scripts/migrate.R`: copies column descriptions from nflreadr's old
  dictionaries into a drafted table (used when adding a table).
- `.github/workflows/site.yaml`: builds and deploys the site.
- `.github/dependabot.yml`: monthly updates of the workflow's actions.

`data/`, `cache/` and `_site/` are git-ignored.

## How the site is built

`scripts/data.sh` lists each release's assets with the GitHub API and keeps
downloads in `cache/` with their `updated_at` and size, so it downloads only
new or changed assets, in parallel (`curl --parallel`). Datasets split by
season are bound into one parquet file per table with DuckDB
(`union_by_name`); a table is rebound only when one of its files changed.
From an empty cache this takes about 90 seconds (~670 MB), with nothing
changed about 30 seconds, mostly API calls.

The workflow runs on pushes to main (and by hand): it restores `cache/`, runs
`scripts/data.sh`, renders with `data-dict render` and deploys to GitHub
Pages. Pull requests run the same build without deploying, and main requires
that `build` check to pass before merging (admins can still push directly).

## Coverage

Datasets split by season are covered from 1999 onwards, with these
exceptions (`scripts/data.sh` sets them, the table descriptions say so):

- pbp, player_stats and team_stats start in 2001. The 1999 and 2000 seasons
  are still published, but nflfastR no longer supports them and their known
  bugs won't be fixed.
- depth_charts starts in 2025: earlier seasons have a different schema,
  which the dictionary doesn't describe.
- snap_counts starts in 2013: the 2012 file is empty (its data source
  moves next offseason).
- ff_playerids and ff_rankings are skipped until they are published as
  parquet (dynastyprocess only has `.rds` and `.csv`). Their sections have no
  profiles, and `validate-data` reports their missing source (M05).

Legacy data isn't documented (e.g. nflreadr's old `playerstats` dictionaries).

## Working on the dictionary

Needs the data-dict CLI (`uv tool install data-dict-yaml==0.0.3`), the DuckDB
CLI, `gh` (authenticated), `jq` and `curl`.

```sh
scripts/data.sh                        # all covered seasons -> data/<table>.parquet
scripts/data.sh --latest               # latest season only
scripts/data.sh pbp rosters            # only these tables
data-dict validate-spec data-dict.yaml # the YAML alone
data-dict validate-data data-dict.yaml # names, types, values, keys vs. data/
mkdir -p _site && data-dict render data-dict.yaml -o _site/index.html
```

Validate rules on the latest season (`--latest`): older seasons have known
quirks the rules don't hold for (e.g. empty `play_type` in 2001, column types
that change across rosters seasons). On the latest season `validate-data`
fails only on known data problems: GSIS IDs in contracts that players doesn't
have, and the two tables waiting for parquet.

To add a table: add it to `scripts/data.sh` and `scripts/migrate.R`, run
`scripts/data.sh --latest <table>` and `data-dict draft data/<table>.parquet
-o data-dict.yaml` (appends a table and leaves the rest of the file alone),
then `Rscript scripts/migrate.R` (needs R with jsonlite). Work through the new
table's `todo`s: descriptions, types, enums, constraints, keys and
relationships (`draft` adds none), and ranges over all seasons.

## Conventions

- **One file.** data-dict has no includes, and relationships need all tables
  in the same file. Tables are in a fixed order, relationships at the end.
- **`required`** only on identifying columns (IDs, season, week, team, game
  and season type) that have no nulls in any covered season. Other columns
  are left unconstrained, so one empty value upstream doesn't fail the check.
- **Enums** only for sets that don't grow (season and game types, play
  types, results, roof, weekday). Growing or dirty sets stay strings.
- **Keys.** Composite primary keys mark each column `primary_key` (e.g.
  `game_id` + `play_id` in pbp). A `foreign_key` can only reference a table's
  primary key, so PFR IDs join `players.pfr_id` (`unique`) through
  relationships without `foreign_key`: documented and drawn, but not
  checked. Multi-column joins are checked one column at a time, not as a pair.
- **No unique key:** contracts (several rows per player, by design),
  ff_opportunity (some rows have no `player_id`) and trades (several rows per
  trade).

## data-dict

- [tidyverse/data-dict](https://github.com/tidyverse/data-dict), docs at
  <https://data-dict.tidyverse.org>. Spec 0.1.0 and CLI 0.0.3 are pinned in
  the workflow; breaking changes are expected before 1.0.
- `source` takes one local parquet file: no URLs, and globs aren't supported
  yet despite the spec. Hence one bound file per table.
- `render -o <file>` needs the output folder to exist.
- Known bugs we hit:
  [#266](https://github.com/tidyverse/data-dict/issues/266) (dates written by
  DuckDB read as numbers; fix in
  [#267](https://github.com/tidyverse/data-dict/pull/267)), which makes
  rosters' `birth_date` profile as a number, and
  [#274](https://github.com/tidyverse/data-dict/issues/274) (narrow integer
  histograms put the two smallest values in one bin, e.g. pbp `week`).
- `render` has no theming yet; brand.yml support is planned in
  [#196](https://github.com/tidyverse/data-dict/issues/196).

## Not done yet

- **Scheduled validation:** a job that runs `scripts/data.sh --latest` and
  `data-dict validate-data` after data updates and reports to
  status.nflverse.com, replacing nflreadr's manual `dictionary_check.R`.
  Open: run it on a cron here, or dispatch it from Ben's droplet after the
  data workflows finish; failures should warn, not block.
- **Packages:** nflreadr and nflreadpy should read this repo's
  `data-dict export-spec` JSON instead of their own dictionary files, with the
  CLI version pinned and a test that parses the export.
- **Hub:** nflverse.com becomes a Quarto hub in `nflverse/nflverse.github.io`;
  its Data page links here. Then this site is served at
  `nflverse.com/dictionary/` with no change here.
