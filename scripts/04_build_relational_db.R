#!/usr/bin/env Rscript
# 04_build_relational_db.R
# Build a normalized SQLite database from the cleaned long-format TCEQ data.
#
# Run from repository root:
#   Rscript scripts/04_build_relational_db.R
#
# Input:
#   output/tceq_clarity_long.csv
# Outputs:
#   output/tceq_clarity.sqlite
#   output/clarity_from_database.csv
#
# The output/ directory must already exist. The SQLite database is replaced
# when this script is rerun; the source CSV is not modified.

required_packages <- c("tidyverse", "DBI", "RSQLite", "janitor")
missing_packages <- required_packages[
  !vapply(required_packages, requireNamespace, logical(1), quietly = TRUE)
]
if (length(missing_packages) > 0) {
  stop(
    "Install required packages: ",
    paste(missing_packages, collapse = ", "),
    call. = FALSE
  )
}

library(tidyverse)

input_file <- file.path("output", "tceq_clarity_long.csv")
database_file <- file.path("output", "tceq_clarity.sqlite")
flat_file <- file.path("output", "clarity_from_database.csv")

if (!file.exists(input_file)) {
  stop("Missing output/tceq_clarity_long.csv. Run the cleaning script first.")
}
if (!dir.exists("output")) {
  stop("The output/ directory must already exist; this script will not create it.")
}

farm <- tibble(
  farm_id = 1L,
  farm_name = "Coastal Bend oyster aquaculture site",
  farm_latitude = 28.114588,
  farm_longitude = -96.946040
)

stations <- tibble(
  station_id = c(
    "TCEQMAIN-17692", "TCEQMAIN-13400", "TCEQMAIN-17724",
    "TCEQMAIN-13402", "TCEQMAIN-14783"
  ),
  distance_from_farm_km = c(3.1, 9.9, 13.3, 14.9, 26.0)
) %>%
  mutate(
    station_name = station_id,
    farm_id = farm$farm_id
  )

parameters <- tibble(
  parameter_id = 1:2,
  parameter_code = c("tss_mg_per_l", "secchi_depth_m"),
  parameter_name = c("Total suspended solids", "Secchi depth"),
  unit = c("mg/L", "m")
)

period_levels <- c("before_2022", "2022_onward")

long_data <- readr::read_csv(input_file, show_col_types = FALSE) %>%
  janitor::clean_names()
if (!"n_values" %in% names(long_data)) {
  long_data$n_values <- 1L
}

# Accept both the TCEQ parameter labels from the cleaning script and the
# standardized parameter codes used in later versions of the tidy dataset.
long_data <- long_data %>%
  mutate(
    station_id = as.character(station_id),
    station_id = if_else(
      str_detect(station_id, "^TCEQMAIN-"),
      station_id,
      paste0("TCEQMAIN-", station_id)
    ),
    date = as.Date(date),
    period = as.character(period),
    parameter_code = case_when(
      parameter %in% c("Total suspended solids", "tss_mg_per_l",
                       "total_suspended_solids_mg_per_l") ~ "tss_mg_per_l",
      parameter %in% c("Depth; Secchi disk depth", "secchi_depth_m") ~
        "secchi_depth_m",
      TRUE ~ NA_character_
    ),
    n_values = as.integer(n_values)
  )

if (any(is.na(long_data$parameter_code))) {
  unknown_parameters <- unique(long_data$parameter[is.na(long_data$parameter_code)])
  stop(
    "Unrecognized parameter labels found: ",
    paste(unknown_parameters, collapse = ", "),
    call. = FALSE
  )
}
if (any(is.na(long_data$date)) || any(is.na(long_data$period))) {
  stop("Missing or invalid dates/period labels were found in the long dataset.")
}
if (any(!as.character(long_data$period) %in% period_levels)) {
  stop("Unexpected period labels were found in the long dataset.")
}

long_data <- long_data %>%
  mutate(
    period = factor(period, levels = period_levels),
    value = as.numeric(value)
  )

if (nrow(long_data) == 0) {
  stop("No TSS or Secchi observations were found in the long file.")
}
duplicate_measurements <- long_data %>%
  count(station_id, date, period, parameter_code) %>%
  filter(n > 1)
if (nrow(duplicate_measurements) > 0) {
  stop(
    "Duplicate station/date/period/parameter rows found. Resolve duplicates before building the database."
  )
}
if (any(!long_data$station_id %in% stations$station_id)) {
  stop("The long dataset contains station IDs not listed in this script.")
}

samples <- long_data %>%
  distinct(station_id, date, period) %>%
  arrange(station_id, date, period) %>%
  mutate(
    sample_id = row_number(),
    month = lubridate::month(date),
    season = if_else(month %in% 5:10, "wet", "dry")
  ) %>%
  left_join(
    stations %>% select(station_id, distance_from_farm_km),
    by = "station_id"
  ) %>%
  select(
    sample_id, station_id, date, period, month, season,
    distance_from_farm_km
  )

measurements <- long_data %>%
  left_join(
    samples %>% select(sample_id, station_id, date, period),
    by = c("station_id", "date", "period")
  ) %>%
  left_join(parameters, by = "parameter_code") %>%
  mutate(
    qc_flag = case_when(
      is.na(value) ~ "missing_value",
      parameter_code == "secchi_depth_m" & value < 0.10 ~
        "below_secchi_screening_threshold",
      TRUE ~ "ok"
    ),
    measurement_id = row_number()
  ) %>%
  select(
    measurement_id, sample_id, parameter_id, value, n_values,
    source_parameter = parameter, qc_flag
  )

if (any(is.na(measurements$sample_id)) || any(is.na(measurements$parameter_id))) {
  stop("A measurement could not be linked to its sample or parameter.")
}

# Rebuild the database cleanly. This does not modify either source CSV.
if (file.exists(database_file)) {
  unlink(database_file)
}
con <- DBI::dbConnect(RSQLite::SQLite(), database_file)
DBI::dbExecute(con, "PRAGMA foreign_keys = ON")

DBI::dbExecute(con, "
  CREATE TABLE farm (
    farm_id INTEGER PRIMARY KEY,
    farm_name TEXT NOT NULL,
    farm_latitude REAL NOT NULL,
    farm_longitude REAL NOT NULL
  )")
DBI::dbExecute(con, "
  CREATE TABLE stations (
    station_id TEXT PRIMARY KEY,
    station_name TEXT NOT NULL,
    distance_from_farm_km REAL NOT NULL,
    farm_id INTEGER NOT NULL,
    FOREIGN KEY (farm_id) REFERENCES farm(farm_id)
  )")
DBI::dbExecute(con, "
  CREATE TABLE parameters (
    parameter_id INTEGER PRIMARY KEY,
    parameter_code TEXT NOT NULL UNIQUE,
    parameter_name TEXT NOT NULL,
    unit TEXT NOT NULL
  )")
DBI::dbExecute(con, "
  CREATE TABLE samples (
    sample_id INTEGER PRIMARY KEY,
    station_id TEXT NOT NULL,
    date TEXT NOT NULL,
    period TEXT NOT NULL,
    month INTEGER NOT NULL,
    season TEXT NOT NULL,
    distance_from_farm_km REAL NOT NULL,
    UNIQUE (station_id, date, period),
    FOREIGN KEY (station_id) REFERENCES stations(station_id)
  )")
DBI::dbExecute(con, "
  CREATE TABLE measurements (
    measurement_id INTEGER PRIMARY KEY,
    sample_id INTEGER NOT NULL,
    parameter_id INTEGER NOT NULL,
    value REAL,
    n_values INTEGER,
    source_parameter TEXT,
    qc_flag TEXT NOT NULL,
    FOREIGN KEY (sample_id) REFERENCES samples(sample_id),
    FOREIGN KEY (parameter_id) REFERENCES parameters(parameter_id)
  )")

DBI::dbWithTransaction(con, {
  DBI::dbAppendTable(con, "farm", farm)
  DBI::dbAppendTable(con, "stations", stations)
  DBI::dbAppendTable(con, "parameters", parameters)
  DBI::dbAppendTable(con, "samples", samples %>%
    mutate(date = as.character(date)))
  DBI::dbAppendTable(con, "measurements", measurements)
})

# Export a joined, analysis-friendly view from the relational tables.
clarity_from_database <- DBI::dbGetQuery(con, "
  SELECT
    s.station_id,
    s.date,
    s.period,
    s.month,
    s.season,
    s.distance_from_farm_km,
    p.parameter_code AS parameter,
    m.value,
    m.n_values,
    m.qc_flag
  FROM measurements AS m
  INNER JOIN samples AS s ON m.sample_id = s.sample_id
  INNER JOIN parameters AS p ON m.parameter_id = p.parameter_id
  ORDER BY s.station_id, s.date, p.parameter_code
")

readr::write_csv(clarity_from_database, flat_file)

cat("Relational database created:", database_file, "\n")
cat("Rows by table:\n")
for (table_name in DBI::dbListTables(con)) {
  cat("  ", table_name, ": ", DBI::dbGetQuery(
    con, paste0("SELECT COUNT(*) AS n FROM ", table_name)
  )$n, "\n", sep = "")
}
cat("Joined table exported:", flat_file, "\n")

foreign_key_issues <- DBI::dbGetQuery(con, "PRAGMA foreign_key_check")
if (nrow(foreign_key_issues) > 0) {
  print(foreign_key_issues)
  DBI::dbDisconnect(con)
  stop("Foreign-key validation failed for the SQLite database.")
}
cat("Foreign-key validation: passed\n")
DBI::dbDisconnect(con)
