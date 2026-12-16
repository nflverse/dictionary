# nflverse data dictionary

One data dictionary for every nflverse dataset, written in
[data-dict.yaml](https://github.com/tidyverse/data-dict) and published at
`nflverse.com/dictionary/`.

**Status:** planning. This README records the decisions and context so far.
Nothing is implemented yet.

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

Today the dictionaries are 26 CSV files and 2 JSON files in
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

1. **Migration.** Write a script that converts the 28 nflreadr files to
   `data-dict.yaml`, taking types from `data-dict draft` on the released
   parquet files and descriptions from the existing files.
2. **CI.** Run `data-dict validate-spec` on every PR, so a broken dictionary
   can't merge.
3. **Publishing.** A workflow runs `data-dict render-spec` on every push to
   main and deploys the HTML with GitHub Pages. This repo has no custom
   domain, so once `nflverse.github.io` owns nflverse.com, Pages serves it at
   `nflverse.com/dictionary/` automatically. The hub's Data page only links
   into it and never needs rebuilding when the dictionary changes. (Until the
   hub exists, the page is at nflverse.github.io/dictionary/.)
4. **Validation.** A scheduled job here (or a dispatch from Ben's droplet after
   data updates) runs `data-dict validate-meta` (names and types) against the
   released parquet files and reports to status.nflverse.com. The producer
   workflows don't change. Schema checks on everything; `validate-data`
   (values) on the current season only, since all pbp seasons are heavy.
   Failures warn rather than block, since some upstream sources change columns
   without notice. This replaces nflreadr's manual `data-raw/dictionary_check.R`.
5. **Packages.** nflreadr's `build_data_dictionaries.R` and the nflreadpy export
   read this repo's `data-dict export-spec` JSON instead of the CSV files. The
   packages' dictionaries are as current as their last release; the website
   and status page are always live.

## Existing dictionaries in nflreadr

CSV files have columns `Field`, `Description`, `Type`. The two JSON files
(`dictionary_player_stats.json`, 114 fields; `dictionary_team_stats.json`,
102 fields) are flat arrays of `{field, data_type, description}`, so they are
plain tables, not a different structure.

Some dictionaries document fields nested in list/struct columns as
`parent$child` (e.g. `season_history$year`). data-dict models these as
[`struct` fields](https://data-dict.tidyverse.org/spec.html#struct-fields), reached as
`parent.child`.

Files: combine, contracts, depth_charts, draft_picks, espn_qbr, ff_playerids,
ff_rankings, ffopps, ftn_charting, injuries, nextgenstats, officials,
participation, pbp, pfr_passing, player_stats (JSON), players, playerstats,
playerstats_def, roster_status, rosters, schedules, snap_counts, team_stats
(JSON), trades.

## data-dict notes

- Repo: <https://github.com/tidyverse/data-dict>, docs:
  <https://data-dict.tidyverse.org>. Started March 2026; pin the CLI version in
  workflows and expect format changes.
- Install: prebuilt binaries via the installer script on the releases page, or
  `uv tool install data-dict-yaml`.
- Commands we need: `draft`, `validate-spec`, `validate-meta`, `validate-data`,
  `render-spec`, `export-spec` (also `render-report` for an HTML validation
  report, `translate` for assertions in R/Python/SQL).
- **Theming:** `render-spec` has no theming options yet. brand.yml support and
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
- One `data-dict.yaml` file or a directory with one file per table?
