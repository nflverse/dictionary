# nflverse data dictionary

One data dictionary for every nflverse dataset, written in
[data-dict.yaml](https://github.com/tidyverse/data-dict) and published at
`nflverse.com/dictionary/`.

**Status:** all 24 tables are described (dataset, tables, every column),
typed (number measures, units, enums, all-season ranges) and keyed (primary
keys where the data has one, player and game IDs linked). They validate
against the current data. The 26 remaining `todo`s are open questions about
the data itself (missing IDs, dirty values, tables without a clean key);
`validate-data` fails on two of them: GSIS IDs in contracts (467) and
ff_playerids (3) that players doesn't have.

## Working on the dictionary

Needs the data-dict CLI (`uv tool install data-dict-yaml==0.0.3`), the DuckDB
CLI, `gh` (authenticated), `jq` and `curl`.

```sh
scripts/data.sh                        # all seasons since 1999* -> data/<table>.parquet
scripts/data.sh --latest               # latest season only, for validation
data-dict validate-spec data-dict.yaml # the YAML alone
data-dict validate-data data-dict.yaml # names, types, values, keys vs. data/
mkdir -p _site && data-dict render data-dict.yaml -o _site/index.html
```

`scripts/data.sh` lists each release's assets with the GitHub API, keeps
downloads in `cache/` with their `updated_at` and size, and downloads only new
or changed assets, in parallel (`curl --parallel`). Datasets split by season
are bound into one file per table with DuckDB (`union_by_name`); a table is
rebound only when one of its files changed. A full run from an empty cache
takes about 90 seconds (~670 MB); with nothing changed about 30 seconds, mostly
API calls. The site is built from all seasons, so its row counts and value
profiles cover the whole dataset (`.github/workflows/site.yaml`, which caches
`cache/` between runs). Validation uses `--latest`: the rules are checked on
the current season.

Exceptions (*): pbp, player_stats and team_stats start in 2001. The 1999
and 2000 seasons are still published, but nflfastR no longer supports them
and their known bugs won't be fixed, so the dictionary doesn't cover them
(the table descriptions say so). depth_charts starts in 2025 (earlier
seasons have a different schema, which the dictionary doesn't describe). ff_playerids and ff_rankings
are skipped until they are published as parquet (dynastyprocess only has
.rds and .csv), so their sections have no profiles and `validate-data`
reports their missing source (M05).

`data/`, `cache/` and `_site/` are git-ignored. Every open `todo` is reported
as an S31 warning; that list is the remaining work.

To add a table: add it to `scripts/data.sh` and `scripts/migrate.R`, then
`scripts/data.sh --latest <table>`, `data-dict draft data/<table>.parquet -o
data-dict.yaml` (appends a table, leaves the rest of the file alone) and
`Rscript scripts/migrate.R` (needs R with jsonlite).

## Context: the nflverse.com hub

This repo is part of a larger plan for nflverse.com:

- nflverse.com becomes a small Quarto hub site in `nflverse/nflverse.github.io`,
  hosted on GitHub Pages. Today the domain is a Cloudflare 301 redirect to
  github.com/nflverse.
- The hub has its own **News** page and its own **Data** page, and links to every
  other site. News is a regular Quarto blog, separate from Open Source
  Football: any core nflverse member writes a post whenever it is worth it.
  Keeping project news apart from OSF is one of the main reasons for the hub.
- Package sites keep their own domains (`*.nflverse.com`, nflfastr.com,
  nflseedr.com, www.nfl4th.com). The nflverse meta-package keeps its own pkgdown
  site like any other R package. status.nflverse.com and opensourcefootball.com
  stay as they are.
- **Data page vs. status page:** the hub's Data page answers *what exists and
  how to get it* (one row per dataset: description, link into this dictionary,
  how to load it in R/Python/Julia, intended update frequency). The status
  page answers *is it working and fresh right now*. Live freshness lives only
  on the status page, so the hub needs no droplet dispatch.

## Why a separate repo

Today the dictionaries are 23 CSV files and 2 JSON files in
[`nflreadr/data-raw`](https://github.com/nflverse/nflreadr/tree/main/data-raw),
turned into package data by `build_data_dictionaries.R` and exported to
nflreadpy by `data_export_for_nflreadpy.R`. A fix reaches users only with an
nflreadr CRAN release, and editing them means working in an R package.

The data itself is built in about a dozen repos: nflverse-pbp,
nflverse-rosters, nflverse-players, nflverse-pfr, nflverse-espn,
nflverse-games, nflverse-qbr, nflverse-ftn, ngs-data, nfldata and others.
nflverse-data is the release host plus a helper R package.

Options considered:

- **Spread across the producer repos:** loses data-dict's main strength,
  relationships between tables (e.g. `gsis_id` linking pbp, players and
  rosters), which would cross repo boundaries. The hub would have to collect
  files from about a dozen places.
- **Kept in nflreadr:** stays tied to CRAN and to R.
- **A dedicated repo (chosen):** one language-neutral source with its own PRs
  and CI, updated independently of any package release.

Cost: a column change takes two PRs, one in the producer repo and one here.
The scheduled schema check (below) catches a missed second one.

## Plan

1. **Migration.** Port the 23 current nflreadr dictionaries (legacy ones are
   dropped, see below) into one `data-dict.yaml`. Before migrating
   everything, prototype pbp, players and rosters with their keys and
   relationships. Per dataset:
   1. `scripts/data.sh --latest` saves the latest season's file (or the only
      file) as `data/<table>.parquet`. Schemas rarely change across seasons
      (depth_charts did in 2025), so one season stands for all of them.
   2. `data-dict draft data/<dataset>.parquet` makes one table, named after
      the file, with `source` set to it, inferred types, observed ranges, ~5
      examples per column and `todo` notes (descriptions, enum candidates,
      suggested constraints, primary key).
   3. `scripts/migrate.R` copies column descriptions from the old CSV/JSON
      files, matched by column name, and reports columns present on only one
      side. Safe to rerun: it only fills columns that still have the
      description `todo`.
   4. By hand: table descriptions (grain, population, seasons covered),
      enum candidates, constraints and the primary key, foreign keys and
      relationships (`draft` adds none), and checking the inferred types.
   5. Widen ranges that `draft` took from a single season (e.g. `season`
      in pbp to `[2001, .inf]`), or older seasons read as out of range.
2. **CI.** Run `data-dict validate-spec` on every PR, so a broken dictionary
   can't merge.
3. **Publishing.** A workflow runs `data-dict render` on every push to
   main and deploys the HTML with GitHub Pages. This repo has no custom
   domain, so once `nflverse.github.io` owns nflverse.com, Pages serves it at
   `nflverse.com/dictionary/` automatically. The hub's Data page only links
   into it and never needs rebuilding when the dictionary changes. (Until the
   hub exists, the page is at nflverse.github.io/dictionary/.)
4. **Validation.** A scheduled job here (or a dispatch from Ben's droplet after
   data updates) downloads the release assets and runs `data-dict
   validate-meta` (names and types) and `data-dict validate-data` (values,
   keys) on them, then reports to status.nflverse.com. data-dict reads only
   local parquet files (a `source` is a path relative to the dictionary file;
   it can't fetch URLs). For datasets released per season, only the latest
   season is checked: schemas don't differ between seasons, and that keeps
   the job fast (`scripts/data.sh --latest`). Every table is saved under a
   name without the season (`data/pbp.parquet`), so `source` paths never
   change. The producer workflows don't change. Failures warn rather
   than block, since some upstream sources change columns without notice.
   This replaces nflreadr's manual `data-raw/dictionary_check.R`.
5. **Packages.** nflreadr's `build_data_dictionaries.R` and the nflreadpy export
   read this repo's `data-dict export-spec` JSON instead of the CSV files. The
   packages' dictionaries are as current as their last release; the website
   and status page are always live. The export format can change before
   data-dict 1.0, so the packages pin the CLI version too, and each has a
   small test that parses the export.

## One file

The dictionary is a single `data-dict.yaml`. data-dict has no includes ("A
dictionary is a single YAML file"), and relationships need all tables in the
same file. Expect a long file (pbp alone has about 370 columns); keep tables
in a fixed order and group relationships at the end.

## Keys

Tables can have more than one key column, and joins can span several
columns. Checked in the data-dict source (v0.0.3) and in the prototype:

- **Composite primary keys:** mark each column `primary_key`, e.g. `game_id`
  and `play_id` in pbp. `validate-data` checks that the combination is unique
  (check D02 on both columns together). `primary_key` implies `required`, so
  key columns can't have nulls.
- **Multi-column joins:** `join: participation.game_id = pbp.game_id AND
  participation.play_id = pbp.play_id` parses (`AND` between any number of
  conditions).
- **Several foreign keys per table:** any number of columns can be
  `foreign_key`, each with its own relationship. pbp has 48 (the
  `*_player_id` columns plus `passer_id`, `rusher_id`, `receiver_id`, `id`,
  `fantasy_id`), all to `players.gsis_id`, and each is checked (D05).
- **Only one key per table can be referenced.** A `foreign_key` must point at
  the `primary_key` (S01), and a table has one (several `primary_key`
  columns form one composite key). PFR IDs (combine, draft_picks,
  ff_playerids, pfr_passing, rosters, snap_counts, trades) therefore join to
  `players.pfr_id`, which is `unique`, through relationships without
  `foreign_key`: documented and drawn, but their values aren't checked. The
  missing IDs found by hand are `todo`s on those relationships. Worth a
  data-dict issue: allow foreign keys to `unique` columns.
- **Limitation:** a composite foreign key is checked column by column, not as
  a pair. Every participation `play_id` must exist somewhere in pbp's
  `play_id`, but the `(game_id, play_id)` pair itself isn't checked. Cardinality
  checks (S06) accept a multi-column join if any column on the "one" side is a
  key. Consider opening a data-dict issue for checking composite foreign keys
  as tuples.

## Existing dictionaries in nflreadr

CSV files have columns `Field`, `Description`, `Type`. The two JSON files
(`dictionary_player_stats.json`, 114 fields; `dictionary_team_stats.json`,
102 fields) are flat arrays of `{field, data_type, description}`, so they are
plain tables, not a different structure.

Some dictionaries document fields nested in list/struct columns as
`parent$child` (e.g. `season_history$year`). data-dict models these as
[`struct` fields](https://data-dict.tidyverse.org/spec.html#struct-fields), reached as
`parent.child`.

The 23 current dictionaries became 24 tables. Each is drafted from the file
nflreadr's default loader reads (`scripts/data.sh` lists the sources):

- `nextgenstats` covers three files, so it became `ngs_passing`,
  `ngs_receiving` and `ngs_rushing`, each with the descriptions of its own
  columns.
- `roster_status` isn't a dataset: it labels the codes in rosters' `status`
  column, which is now an `enum` with those labels.
- `ffopps` is the table `ff_opportunity` (`ep_weekly`, from
  ffverse/ffopportunity).
- `player_stats` and `team_stats` are the weekly files of the `stats_player`
  and `stats_team` releases, `espn_qbr` the season-level file, `pfr_passing`
  the season-level PFR passing file, `schedules` `schedules/games.parquet`.
- `ff_playerids` and `ff_rankings` were drafted from dynastyprocess's `.rds`
  files converted to parquet; they need a parquet release before the build
  can profile and validate them again.
- contracts' nested `season_history` and `contract_history` are
  `list(struct)` columns with their fields described (`draft` can't profile
  nested columns).

Old descriptions for columns of files we don't draft from (e.g. espn_qbr's
week-level or ff_opportunity's pbp columns) aren't used yet.

Not migrated: legacy data isn't documented here. `playerstats` and
`playerstats_def` describe the old player stats, replaced by `player_stats`
(JSON).

## data-dict notes

- Repo: <https://github.com/tidyverse/data-dict>, docs:
  <https://data-dict.tidyverse.org>. Started March 2026; pin the CLI version in
  workflows and expect format changes.
- Install: prebuilt binaries via the installer script on the releases page, or
  `uv tool install data-dict-yaml`.
- Commands we need (from `data-dict --help`, v0.0.3): `draft`,
  `validate-spec`, `validate-meta`, `validate-data`, `render` (the docs also
  call it `render-spec`), `export-spec`. Also: `describe` (summarise a
  parquet file or column), `export-data`, `translate` (assertions in
  R/Python/SQL), `spec`, `skill-create`. There's no `render-report`: the
  validate commands take `--html <file>` for an HTML report and `--json`.
- `render -o <file>` fails if the output folder doesn't exist.
- Data sources: local parquet files only. The spec allows globs in `source`,
  but v0.0.3 doesn't support them (`Cannot open file`), so each table points
  at one file.
- Spec version 0.1.0, CLI v0.0.3 (August 2026). Breaking changes are expected
  before 1.0.
- **Theming:** `render` has no theming options yet. brand.yml support and
  custom CSS are planned in
  [tidyverse/data-dict#196](https://github.com/tidyverse/data-dict/issues/196)
  (open since August 2026; Hadley: "we should make it support brand-yml").
  Until then: accept the default look (neutral, light and dark). Optionally,
  wrap it in a one-page Quarto site with an iframe to get the hub's navbar.
  Consider commenting on #196 that nflverse wants brand.yml. Don't build on
  the hidden `--assets` flag; it exists for data-dict development.

## Open questions

- Should a failed validation ever block a release, or only warn?
- Run the scheduled checks here on a cron, or dispatch them from Ben's droplet
  after the data workflows finish?
