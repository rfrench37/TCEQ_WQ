# Data dictionary

This document describes the cleaned project datasets and the relational database fields.

## Long-format analysis dataset

File: `output/tceq_clarity_long.csv`

One row represents one station, collection date, and measured parameter. The currently uploaded analysis-ready version contains 239 rows: 122 TSS observations and 117 Secchi observations.

| Field | Type | Description |
|---|---|---|
| `station_id` | text or integer | TCEQ station identifier. The current standardized file stores the numeric portion (for example, `17692`); the shell cleaning script retains the `TCEQMAIN-` prefix. |
| `distance_from_farm_km` | numeric | Straight-line distance from the farm to the station, included in the current standardized file. The R Markdown report uses a station lookup and does not require this column. |
| `date` | date | Sample collection date (YYYY-MM-DD). |
| `parameter` | text | Standardized code in the current analysis file: `tss_mg_per_l` or `secchi_depth_m`. The shell cleaning script emits the original labels `Total suspended solids` and `Depth; Secchi disk depth`. |
| `value` | numeric | Mean result for the station/date/parameter group. |
| `period` | text | `before_2022` for dates before 2022; `2022_onward` for 2022 and later. |

The shell cleaning script also writes an `n_values` column recording the number of source readings averaged for each station/date/parameter. The currently uploaded six-column standardized analysis file does not include that column. The R Markdown analysis accepts either format and uses the station/date/period/parameter/value fields.

## Cleaned wide-format dataset

File: `output/tceq_clarity_wide.csv`

One row represents a station and date. Parameter values are in separate columns.

| Field | Type | Description |
|---|---|---|
| `station_id` | text | TCEQMAIN monitoring-station identifier. |
| `date` | date | Sample collection date. |
| `period` | text | Before/after-2022 period label. |
| `total_suspended_solids_mg_per_l` | numeric | TSS result in milligrams per liter; blank if unavailable. |
| `secchi_depth_m` | numeric | Secchi depth in meters; blank if unavailable. |

## Relational database

The database-building script standardizes parameter labels into `tss_mg_per_l` and `secchi_depth_m`. It retains the source parameter label in the measurements table.

| Table | Primary key | Important fields |
|---|---|---|
| `farm` | `farm_id` | Farm name and coordinates. |
| `stations` | `station_id` | Station name, distance from farm, `farm_id` foreign key. |
| `parameters` | `parameter_id` | Standardized parameter code, display name, unit. |
| `samples` | `sample_id` | Station, date, period, month, season, distance; station foreign key. |
| `measurements` | `measurement_id` | Sample and parameter foreign keys, value, replicate count, source label, QC flag. |

### Measurement quality-control flags

- `ok`: a value is present and does not fall below the Secchi screening threshold.
- `below_secchi_screening_threshold`: a Secchi value is below 0.10 m. The raw value is retained in the database.
- `missing_value`: the source measurement value is missing.

A QC flag documents how a value is treated; it does not delete the source observation. The analysis report applies the Secchi screening rule to its screened Secchi response.

## Units and interpretation

- TSS: milligrams per liter (mg/L).
- Secchi depth: meters (m).
- Station distance: kilometers (km), calculated as straight-line distance from the farm coordinates to the station coordinates.

Blank CSV cells represent unavailable values, not zero.
