# Copy column descriptions from nflreadr's dictionaries into data-dict.yaml.
#
# After drafting a dataset from its downloaded file (the table is named after
# the file, so data/pbp.parquet becomes table `pbp` with that `source`):
#
#   scripts/download.sh pbp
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
  rosters = "dictionary_rosters.csv"
)

old_url <- "https://raw.githubusercontent.com/nflverse/nflreadr/main/data-raw/"
dict_path <- "data-dict.yaml"

read_old <- function(file) {
  url <- paste0(old_url, file)
  if (grepl("\\.json$", file)) {
    d <- jsonlite::fromJSON(url)
  } else {
    d <- utils::read.csv(url, stringsAsFactors = FALSE, encoding = "UTF-8")
  }
  names(d) <- tolower(names(d))
  # nflreadr writes nested fields as parent$child; data-dict uses parent.child
  stats::setNames(trimws(d$description), gsub("$", ".", d$field, fixed = TRUE))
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
  old <- read_old(old_file)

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
