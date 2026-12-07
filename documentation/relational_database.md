# Relational database design

## Purpose

The relational database organizes the cleaned TCEQ observations into linked tables so that farm, station, parameter, sample, and measurement information are stored separately. This reduces repeated descriptive information and makes relationships explicit.

Build the database from the repository root after running the cleaning script:

```bash
Rscript scripts/04_build_relational_db.R
```

The script reads `output/tceq_clarity_long.csv` and writes:

- `output/tceq_clarity.sqlite` — SQLite database.
- `output/clarity_from_database.csv` — joined, analysis-friendly export.

The `output/` directory must already exist. Re-running the script replaces the SQLite database file but does not modify the source CSV. The script checks for recognized parameter labels, valid station/date/period fields, duplicate measurement keys, and missing foreign-key relationships before reporting success. It closes the SQLite connection when the build completes.

## Entity-relationship diagram

```mermaid
erDiagram
    FARM ||--o{ STATIONS : includes
    STATIONS ||--o{ SAMPLES : records
    SAMPLES ||--o{ MEASUREMENTS : contains
    PARAMETERS ||--o{ MEASUREMENTS : describes

    FARM {
        int farm_id PK
        text farm_name
        real farm_latitude
        real farm_longitude
    }
    STATIONS {
        text station_id PK
        text station_name
        real distance_from_farm_km
        int farm_id FK
    }
    PARAMETERS {
        int parameter_id PK
        text parameter_code
        text parameter_name
        text unit
    }
    SAMPLES {
        int sample_id PK
        text station_id FK
        text date
        text period
        int month
        text season
        real distance_from_farm_km
    }
    MEASUREMENTS {
        int measurement_id PK
        int sample_id FK
        int parameter_id FK
        real value
        int n_values
        text source_parameter
        text qc_flag
    }
```

## Table relationships

- One farm can be associated with multiple monitoring stations.
- One station can have multiple sampling events.
- One sample can have multiple measurements, such as TSS and Secchi depth.
- One parameter definition can describe measurements from many samples.

## Primary and foreign keys

| Table | Primary key | Foreign keys |
|---|---|---|
| `farm` | `farm_id` | None |
| `stations` | `station_id` | `farm_id` → `farm.farm_id` |
| `parameters` | `parameter_id` | None |
| `samples` | `sample_id` | `station_id` → `stations.station_id` |
| `measurements` | `measurement_id` | `sample_id` → `samples.sample_id`; `parameter_id` → `parameters.parameter_id` |

The sample table enforces uniqueness for the combination of station, date, and period. SQLite foreign-key enforcement is enabled by the build script, and the script runs a foreign-key integrity check before it exits.

## Inspecting the database in R

```r
library(DBI)
library(RSQLite)

con <- dbConnect(SQLite(), "output/tceq_clarity.sqlite")

dbListTables(con)
dbReadTable(con, "stations")
dbReadTable(con, "samples")
dbReadTable(con, "measurements")

dbDisconnect(con)
```

To inspect the table counts directly:

```r
con <- dbConnect(SQLite(), "output/tceq_clarity.sqlite")
lapply(dbListTables(con), function(tbl) {
  dbGetQuery(con, paste("SELECT COUNT(*) AS n FROM", dbQuoteIdentifier(con, tbl)))
})
dbDisconnect(con)
```

For field-level definitions, see [data_dictionary.md](data_dictionary.md).
