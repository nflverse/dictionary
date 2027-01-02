# nflverse data dictionary

One data dictionary for the nflverse datasets, written in
[data-dict.yaml](https://data-dict.tidyverse.org) and published at
<https://nflverse.com/dictionary/>.

It replaces the CSV and JSON dictionaries in
[`nflreadr/data-raw`](https://github.com/nflverse/nflreadr/tree/main/data-raw):
one language-neutral source that is updated and published independently of
any package release.

## What's in it

`data-dict.yaml` describes 36 tables: pbp, players, rosters, combine,
contracts, depth_charts, draft_picks, espn_qbr, ff_playerids, ff_rankings,
ff_opportunity_weekly, ff_opportunity_pbp_pass, ff_opportunity_pbp_rush,
ftn_charting, injuries, ngs_passing, ngs_receiving, ngs_rushing, officials,
participation, pfr_passing, pfr_advstats_season_rush, _season_rec and
_season_def, pfr_advstats_week_pass, _week_rush, _week_rec and _week_def,
player_stats_week, player_stats_reg,
team_stats_week, team_stats_reg, schedules, snap_counts, trades and
transactions. For each:

- a description with the grain (what a row is, with its key), the seasons
  covered and the source;
- every column described and typed: number measures (`id`, `ordinal`,
  `quantity`) with units where known, enums for fixed sets of values, ranges
  over all covered seasons;
- primary keys where the data has a clean one, and relationships: player IDs
  to `players.gsis_id` (checked), PFR IDs to `players.pfr_id` and the ESB IDs
  of transactions to `players.esb_id` (documented only, see below), game IDs
  to `schedules.game_id`, participation, ftn_charting and the ff_opportunity
  pbp tables to pbp;
- `todo`s for open questions about the data itself (IDs missing from players,
  dirty values, tables without a clean key). data-dict reports each as an S31
  warning; that list is the remaining work. All of them are on one page,
  [todos.html](https://nflverse.com/dictionary/todos.html), linked
  from the dictionary's description.

The page shows each table's row count and value profiles from the data of
all covered seasons.

## Repo layout

- `data-dict.yaml`: the dictionary.
- `scripts/data.sh`: downloads the data and writes `data/<table>.parquet`,
  the dictionary's `source` paths.
- `scripts/render.sh`: renders the dictionary to `_site/index.html` and
  drops the profile charts that say nothing (IDs, names, free text; the
  rule is at the top of the script).
- `scripts/todos.sh`: writes every `todo` to `_site/todos.html`, grouped
  by table, with links to the dictionary page and the upstream issues.
- `theme/`, `scripts/theme.sh`: the look and the menu of the hub
  ([nflverse.github.io](https://github.com/nflverse/nflverse.github.io)), added
  to both pages after rendering. The fonts are in `theme/fonts/`, so that
  browsers don't load them from Google.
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
`scripts/data.sh`, renders with `scripts/render.sh` and deploys to GitHub
Pages. Pull requests run the same build without deploying, and main requires
that `build` check to pass before merging (admins can still push directly).

## Coverage

Datasets split by season are covered from 1999 onwards, with these
exceptions (`scripts/data.sh` sets them, the table descriptions say so):

- pbp and the player and team stats start in 2001. The 1999 and 2000 seasons
  are still published, but nflfastR no longer supports them and their known
  bugs won't be fixed.
- depth_charts starts in 2025: earlier seasons have a different schema,
  which the dictionary doesn't describe.
- snap_counts starts in 2013: the 2012 file is empty (its data source
  moves next offseason).
- The weekly and season PFR advanced stats start in 2018.
- transactions starts in 1990.
- ff_rankings is `load_ff_rankings("all")`, the full history from
  `files/db_fpecr.parquet` on dynastyprocess/data's `master` branch (not a
  release: `scripts/data.sh` takes it with a `branch:master` tag and uses
  the file's blob sha to tell when it changed). `"draft"` is its latest
  scrape plus `bye`. `"week"` is a different dataset and isn't described
  until it's published as parquet.
- ff_playerids is skipped until it's published as parquet (dynastyprocess
  only has `.rds` and `.csv`). Its section has no profiles, and
  `validate-data` reports its missing source (M05).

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
scripts/render.sh                      # _site/index.html
scripts/todos.sh                       # _site/todos.html
```

Validate rules on the latest season (`--latest`): older seasons have known
quirks the rules don't hold for (e.g. empty `play_type` in 2001, column types
that change across rosters seasons). On the latest season `validate-data`
fails only on known data problems: GSIS IDs in contracts of people who never
made a roster (players doesn't cover them), and ff_playerids, which is
waiting for parquet.

To add a table: add it to `scripts/data.sh` and `scripts/migrate.R`, run
`scripts/data.sh --latest <table>` and `data-dict draft data/<table>.parquet
-o data-dict.yaml` (appends a table and leaves the rest of the file alone),
then `Rscript scripts/migrate.R` (needs R with jsonlite). Work through the new
table's `todo`s: descriptions, types, enums, constraints, keys and
relationships (`draft` adds none), and ranges over all seasons.

`draft` into this file puts the new tables right after the `relationships:`
line, so move them to their place in `tables:` by hand. Drafting into a
separate file (`-o /tmp/draft.yaml`) and copying the tables over is easier;
`source` then needs fixing to `data/<table>.parquet`, because `draft` writes
the path relative to the output file.

A dataset that nflreadr loads with a type argument (`stat_type`,
`summary_level`, `type`) is one table per file pattern when the columns
differ, named `<dataset>_<type>`: ff_opportunity_weekly / _pbp_pass /
_pbp_rush, player_stats_week / _reg, team_stats_week / _reg. A type that is
a subset of another isn't described separately (ff_rankings "draft" is the
latest scrape of "all").

Ranges are rounded outward to the precision already used (at most 3
decimals) and leave out Inf; a `todo` says where Inf occurs.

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
  primary key, so PFR IDs join `players.pfr_id` (`unique`), and the ESB IDs of
  transactions join `players.esb_id` (`unique`), through relationships without
  `foreign_key`: documented and drawn, but not checked. Multi-column joins are checked one column at a time, not as a pair.
- **No unique key:** contracts (several rows per player, by design),
  ff_opportunity_weekly (some rows have no `player_id`),
  ff_opportunity_pbp_pass (two duplicated 2013 plays, see its `todo`),
  ff_rankings (one scrape stored twice), pfr_advstats_season_def (missing
  and misassigned PFR IDs), trades (several rows per trade) and transactions
  (seven rows stored twice).
- **ff_opportunity** is three tables, one per `stat_type` of
  `nflreadr::load_ff_opportunity()` (weekly, pbp_pass, pbp_rush), from the
  `latest-data` release only (not `v1.0.0-data`). nflreadr's
  `dictionary_ffopps.csv` described all three in one file; `migrate.R`
  splits it by its `Dataframe` column.
- **Player and team stats** are split the same way by nflreadr's
  `summary_level`: `_week` (one row per game) and `_reg` (regular season
  totals, which drop `week`, `game_id` and `opponent_team` and add `games`).
  The `post` and `reg+post` levels aren't described yet.

## data-dict

- [tidyverse/data-dict](https://github.com/tidyverse/data-dict), docs at
  <https://data-dict.tidyverse.org>. Spec 0.1.0 and CLI 0.0.3 are pinned in
  the workflow; breaking changes are expected before 1.0.
- `source` takes one local parquet file: no URLs, and globs aren't supported
  yet despite the spec. Hence one bound file per table.
- `render -o <file>` needs the output folder to exist.
- `render` draws a chart for every profiled column and has no option to hide
  one, so `scripts/render.sh` edits the page's embedded JSON afterwards.
- Known bugs we hit:
  [#266](https://github.com/tidyverse/data-dict/issues/266) (dates written by
  DuckDB read as numbers; fix in
  [#267](https://github.com/tidyverse/data-dict/pull/267)), which makes
  rosters' `birth_date` and transactions' `date` profile as a number, and
  [#274](https://github.com/tidyverse/data-dict/issues/274) (narrow integer
  histograms put the two smallest values in one bin, e.g. pbp `week`).
  `draft -o` into an existing file with `relationships` puts the new tables
  after the `relationships:` line (not reported yet).
- `render` has no theming yet, so `theme/head.html` overrides the page's CSS
  variables; brand.yml support is planned in
  [#196](https://github.com/tidyverse/data-dict/issues/196).

## Upstream data problems

The `todo`s hold the details; these are the issues they link to. After an
upstream fix and rebuild, run `scripts/data.sh <tables>` and check the data
before dropping a `todo` (nflfastR#675 and #677 were fixed this way: the
player stats got their keys, then correct season shares).

- [ffopportunity#28](https://github.com/ffverse/ffopportunity/issues/28):
  the `latest-data` files of older seasons are never rebuilt, so 2006-2022
  `yards_after_catch` still holds `xpass` (#19 was fixed from 2023), 2013 has
  duplicated plays (#23) and IDs and plays are stale.
  [ffopportunity#24](https://github.com/ffverse/ffopportunity/issues/24):
  `implied_total` is wrong for home teams.
- [nflfastR#526](https://github.com/nflverse/nflfastR/issues/526): targets
  (stat 115) are missing in the raw play stats of 2003-2008, which also
  leaves receiving air yards at 0 in 2006-2008. Air yards before 2006 are
  scraps (pbp has none).
- [dynastyprocess/data#89](https://github.com/dynastyprocess/data/issues/89):
  parquet for `db_playerids`, empty ownership and ID columns since
  2024-08-16, and the 2020-01-04 scrape stored twice in `db_fpecr`.
- [nflverse-players#57](https://github.com/nflverse/nflverse-players/issues/57):
  IDs that players doesn't have. Closed: players now matches the rostered
  players' PFR IDs, and covers only people who made an NFL roster (the
  relationships describe those out of scope). The `todo`s keep the IDs that
  are wrong in the other tables (contracts, combine, draft_picks,
  ff_playerids, trades), which those datasets have to fix.

## Not done yet

- **Scheduled validation:** a job that runs `scripts/data.sh --latest` and
  `data-dict validate-data` after data updates and reports to
  status.nflverse.com, replacing nflreadr's manual `dictionary_check.R`.
  Open: run it on a cron here, or dispatch it from Ben's droplet after the
  data workflows finish; failures should warn, not block.
- **Packages:** nflreadr and nflreadpy should read this repo's
  `data-dict export-spec` JSON instead of their own dictionary files, with the
  CLI version pinned and a test that parses the export.
- **Hub:** the hub is live at <https://nflverse.com/> and its Data page
  links here. This site is served at `nflverse.com/dictionary/` because the hub
  has the custom domain. The menu in `theme/nav.html` is a copy of the hub's:
  change both.
