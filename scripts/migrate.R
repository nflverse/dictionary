# Copy column descriptions from nflreadr's dictionaries into data-dict.yaml.
#
# After drafting a dataset from its downloaded file (the table is named after
# the file, so data/pbp.parquet becomes table `pbp` with that `source`):
#
#   scripts/data.sh --latest pbp
#   data-dict draft data/pbp.parquet -o data-dict.yaml
#   Rscript scripts/migrate.R
#
# For each column that still has the "Add a `description`" todo, this copies
# the nflreadr description, matched by name, and drops that todo. Columns
# already described are left alone, so it is safe to run again. It also
# reports columns found on only one side. The file is edited line by line, so
# draft's formatting stays as it is.

# table name in data-dict.yaml = old nflreadr dictionary file
datasets <- c(
  pbp = "dictionary_pbp.csv",
  players = "dictionary_players.csv",
  rosters = "dictionary_rosters.csv",
  combine = "dictionary_combine.csv",
  contracts = "dictionary_contracts.csv",
  depth_charts = "dictionary_depth_charts.csv",
  draft_picks = "dictionary_draft_picks.csv",
  espn_qbr = "dictionary_espn_qbr.csv",
  ff_playerids = "dictionary_ff_playerids.csv",
  ff_rankings = "dictionary_ff_rankings.csv",
  ff_opportunity_weekly = "dictionary_ffopps.csv",
  ff_opportunity_pbp_pass = "dictionary_ffopps.csv",
  ff_opportunity_pbp_rush = "dictionary_ffopps.csv",
  ftn_charting = "dictionary_ftn_charting.csv",
  injuries = "dictionary_injuries.csv",
  ngs_passing = "dictionary_nextgenstats.csv",
  ngs_receiving = "dictionary_nextgenstats.csv",
  ngs_rushing = "dictionary_nextgenstats.csv",
  officials = "dictionary_officials.csv",
  participation = "dictionary_participation.csv",
  pfr_passing = "dictionary_pfr_passing.csv",
  player_stats_week = "dictionary_player_stats.json",
  player_stats_reg = "dictionary_player_stats.json",
  team_stats_week = "dictionary_team_stats.json",
  team_stats_reg = "dictionary_team_stats.json",
  schedules = "dictionary_schedules.csv",
  snap_counts = "dictionary_snap_counts.csv",
  trades = "dictionary_trades.csv"
)
# dictionary_ffopps.csv describes the three ffopportunity datasets in one file;
# its `dataframe` column says which ones each field belongs to.
subsets <- c(
  ff_opportunity_weekly = "weekly",
  ff_opportunity_pbp_pass = "pbp_pass",
  ff_opportunity_pbp_rush = "pbp_rush"
)
# dictionary_roster_status.csv isn't a dataset: it labels the codes in
# rosters' `status` column, so it's an enum there.

old_url <- "https://raw.githubusercontent.com/nflverse/nflreadr/main/data-raw/"
dict_path <- "data-dict.yaml"

read_old <- function(file, subset = NA) {
  url <- paste0(old_url, file)
  if (grepl("\\.json$", file)) {
    d <- jsonlite::fromJSON(url)
  } else {
    text <- readLines(url, encoding = "UTF-8", warn = FALSE)
    # most files are comma separated, nextgenstats uses semicolons
    sep <- if (grepl(";", text[1]) && !grepl(",", text[1])) ";" else ","
    d <- utils::read.csv(text = text, sep = sep, stringsAsFactors = FALSE)
  }
  names(d) <- tolower(names(d))
  names(d)[names(d) == "field_name"] <- "field"  # ftn_charting
  if (!is.na(subset)) {
    keep <- vapply(strsplit(d$dataframe, ",\\s*"), function(x) subset %in% trimws(x), TRUE)
    d <- d[keep, ]
  }
  # nflreadr writes nested fields as parent$child; data-dict uses parent.child
  stats::setNames(trimws(d$description), gsub("$", ".", trimws(d$field), fixed = TRUE))
}

# A folded block scalar needs no quoting, whatever the text contains.
description_lines <- function(text) {
  wrapped <- strwrap(text, width = 80 - 10)
  c("        description: >-", paste0("          ", wrapped))
}

table_start <- "^  - name: (.+)$"
column_start <- "^      - name: (.+)$"
desc_todo <- "^          - Add a `description`\\.$"

migrate_table <- function(lines, name, old_file) {
  starts <- grep(table_start, lines)
  i <- starts[sub(table_start, "\\1", lines[starts]) == name]
  if (length(i) != 1) {
    message("Skipping ", name, ": no such table in ", dict_path)
    return(lines)
  }
  end <- c(starts[starts > i], length(lines) + 1)[1] - 1
  tbl <- lines[i:end]
  old <- read_old(old_file, subsets[name])

  # Split the table into its header and one block of lines per column
  col_rows <- grep(column_start, tbl)
  blocks <- split(
    tbl[col_rows[1]:length(tbl)],
    cumsum(seq(col_rows[1], length(tbl)) %in% col_rows)
  )
  cols <- vapply(blocks, function(b) sub(column_start, "\\1", b[1]), "")

  copied <- 0
  for (k in seq_along(blocks)) {
    b <- blocks[[k]]
    todo_row <- grep(desc_todo, b)
    desc <- old[cols[k]]
    if (length(todo_row) != 1 || is.na(desc) || !nzchar(desc)) next
    b <- b[-todo_row]
    # A todo whose only bullet was the description one is now empty
    todo_key <- which(b == "        todo: |")
    if (length(todo_key) && !grepl("^          ", c(b, "")[todo_key + 1])) {
      b <- b[-todo_key]
    }
    blocks[[k]] <- c(b[1], description_lines(desc), b[-1])
    copied <- copied + 1
  }

  message(name, ": ", copied, " descriptions copied")
  missing_old <- setdiff(cols, names(old))
  missing_data <- setdiff(names(old), cols)
  if (length(missing_old)) {
    message("  in data, not in old dictionary: ", toString(missing_old))
  }
  if (length(missing_data)) {
    message("  in old dictionary, not in data: ", toString(missing_data))
  }

  out <- c(tbl[seq_len(col_rows[1] - 1)], unlist(blocks, use.names = FALSE))
  c(lines[seq_len(i - 1)], out, lines[-seq_len(end)])
}

lines <- readLines(dict_path, encoding = "UTF-8")
for (name in names(datasets)) {
  lines <- migrate_table(lines, name, datasets[[name]])
}
writeLines(lines, dict_path, useBytes = TRUE)
