# Water Clarity Near an Oyster Aquaculture Site in the Coastal Bend

## Project overview

This project examines whether water clarity at five Texas Commission on Environmental Quality (TCEQ) monitoring stations in the Coastal Bend of South Texas differed before and after an oyster aquaculture site was permitted in 2022. It also explores whether any before–after pattern varies with each station's distance from the farm.

The project was completed for **Computation for 21st Century Biologists** at **Texas A&M University–Corpus Christi**.

**Research question:** Did water clarity at nearby Coastal Bend monitoring stations change after the oyster aquaculture site was permitted in 2022, and does the pattern vary with distance from the farm?

The analysis uses two indicators:

- **Total suspended solids (TSS; mg/L):** the concentration of suspended particles in the water. Higher TSS generally indicates more suspended material.
- **Secchi depth (m):** the depth at which a Secchi disk is no longer visible. Greater Secchi depth generally indicates clearer water.

The year 2022 is used as the dividing point between the two comparison periods. It represents the permitting period, **not a confirmed date when aquaculture gear or oysters were placed in the water**. The analysis is observational and is intended to identify patterns, not to establish causation.

## Study area and monitoring stations

The study uses five TCEQMAIN estuary monitoring stations selected because they had observations in both periods and could be arranged along a distance gradient from the farm. The farm coordinates used for the distance calculations are 28.114588° N, -96.946040° W. Distances are straight-line distances between the farm location and each monitoring station.

| TCEQ station ID | Monitoring location | Distance from farm |
|---|---|---:|
| `TCEQMAIN-17692` | St. Charles Bay NE of Hail Pt | 3.1 km |
| `TCEQMAIN-13400` | Mesquite Bay S of ICWW CM 13 | 9.9 km |
| `TCEQMAIN-17724` | Copano Bay SW Outer Lap Bank | 13.3 km |
| `TCEQMAIN-13402` | Aransas Bay at GIWW | 14.9 km |
| `TCEQMAIN-14783` | Copano Bay E Bayside | approximately 26 km |

Other candidate stations (13404, 13405, and 13426) were not included because they had little or no monitoring data after 2022. The nearest selected station is 3.1 km from the farm, so the dataset does not include a station immediately adjacent to the aquaculture site.

## Data sources

Water-quality observations and station information were obtained from the [Water Quality Portal](https://www.waterqualitydata.us/), which provides access to monitoring data from TCEQ and other contributing agencies. The project data were downloaded on **November 23, 2026** and cover the period 2016–2026.

The farm location was identified using the Texas Parks and Wildlife Department's [Texas COM Site Viewer](https://tpwd.texas.gov/).

### Original data files

The original downloaded files are stored in `data_raw/` and should be treated as source data. Do not edit these files directly.

- `tceq_water_quality_results_coastal_bend_2016_2026.csv` — water-quality sample results.
- `tceq_water_quality_sites_near_farm.csv` — monitoring sites identified near the farm.
- `tceq_water_quality_sites_coastal_bend_all.csv` — monitoring sites from the broader Coastal Bend search.

## Repository organization

| Directory | Contents |
|---|---|
| `data_raw/` | Original downloaded TCEQ data files. |
| `scripts/` | Shell data-cleaning script and R analysis files. |
| `output/` | Cleaned long- and wide-format datasets, plus intermediate files retained in the repository. |
| `results/` | Analysis figures, summary tables, and model output. |
| `documentation/` | Project documentation, including the data dictionary and relational database schema. |
| `references/` | Literature and other supporting references. |

### Main project files

- `scripts/01_clean_tceq_water_quality.sh` — extracts and summarizes the TCEQ records used in this project.
- `scripts/02_analyze_clarity.Rmd` — R Markdown report containing the analysis, plots, model summaries, results, and session information.
- `scripts/02_analyze_clarity.R` — standalone version of the long-format analysis; it uses the same data preparation, tests, model formulas, and output files as the R Markdown report.
- `scripts/04_build_relational_db.R` — builds a normalized SQLite database from the long-format dataset.
- `output/tceq_clarity_long.csv` — cleaned observations in long format; this is the input to the current R Markdown analysis and relational database script.
- `results/` — generated summary tables, model estimates, sample sizes, Wilcoxon results, and figures. Re-run the analysis after changing the input data or model code so the committed result files stay current.

**Relational database documentation:** The schema, table relationships, primary/foreign keys, and field definitions are documented in [documentation/relational_database.md](documentation/relational_database.md) and [documentation/data_dictionary.md](documentation/data_dictionary.md). The database was successfully built and validated locally: it contains five monitoring stations, two parameters, 128 station-date samples, and 239 measurement records. The foreign-key integrity check passed. Run the database script to generate the SQLite database and joined CSV export locally; those generated database files are not committed to the repository.

## Data cleaning and preparation

The cleaning workflow is `scripts/01_clean_tceq_water_quality.sh`. It is designed to be run from the repository root, although the script also changes to the repository root automatically.

The script:

1. Reads the original TCEQ water-quality results file.
2. Replaces selected commas embedded in quoted parameter names so that the shell-based extraction does not shift the fields.
3. Extracts the station identifier, sample type, date, parameter, and measured value.
4. Keeps the five selected stations and the two water-clarity indicators (TSS and Secchi depth), while excluding records identified as quality-control samples.
5. Labels observations collected before 2022 as `before_2022` and observations from 2022 onward as `2022_onward`.
6. Averages repeat readings for the same station, date, and parameter, and records the number of readings contributing to each average.
7. Produces both long- and wide-format CSV files.

The script uses shell utilities including `sed`, `cut`, `grep`, `sort`, and `bc`. It creates the `output/` directory if it does not already exist.

### Cleaned datasets

**Long format — `output/tceq_clarity_long.csv`**

Each row represents one station, date, and parameter combination. The committed version contains 239 rows: 122 TSS observations and 117 Secchi observations. Its columns are:

| Column | Meaning |
|---|---|
| `station_id` | TCEQMAIN station identifier, including the `TCEQMAIN-` prefix. |
| `date` | Sample collection date. |
| `period` | `before_2022` or `2022_onward`. |
| `parameter` | Original TCEQ label: `Total suspended solids` or `Depth; Secchi disk depth`. |
| `value` | Mean measured value for that station, date, and parameter. |
| `n_values` | Number of source readings averaged for the observation. |

The report and standalone R script also accept a standardized long-format version with numeric station IDs, parameter codes `tss_mg_per_l` and `secchi_depth_m`, and an optional `distance_from_farm_km` column. Both analysis scripts derive station distances from the same five-station lookup, ensuring consistent model inputs.

## Statistical analysis

The analysis compares the two time periods and explores whether patterns vary across the station-distance gradient. The primary report is `scripts/02_analyze_clarity.Rmd`, which reads `output/tceq_clarity_long.csv` and reshapes the observations for analysis.

### 1. Exploratory plots

TSS and Secchi depth are plotted by period and station. Stations are ordered from nearest to farthest from the farm so that spatial patterns can be inspected alongside temporal differences. TSS is displayed on a logarithmic scale because its distribution is right-skewed and includes high observations.

### 2. Before–after comparisons

Wilcoxon rank-sum tests compare the distributions of TSS and screened Secchi depth between the two periods. These are non-parametric comparisons that do not require normally distributed response values. The pooled tests do not account for repeated observations at the same station, station-to-station differences, or seasonal variation; they are therefore interpreted alongside the mixed-effects models. In the current run, there are 69 TSS observations before 2022 and 53 from 2022 onward; for screened Secchi depth, there are 65 and 50 observations, respectively.

### 3. Mixed-effects distance-gradient models

The report fits mixed-effects models with station included as a random intercept and the period-by-distance interaction as a fixed effect. Month or season is included as a seasonal adjustment, depending on the model specification. TSS is log-transformed to reduce the influence of its right-skewed distribution.

The `period × distance` interaction asks whether the before–after pattern changes with distance from the farm. It is an exploratory distance-gradient term. Because this study has five stations and no replicated control and impact groups, the design is **not a conventional replicated Before–After–Control–Impact (BACI) study**.

### 4. Secchi quality-control sensitivity

The R Markdown analysis flags Secchi readings below 0.10 m by setting them to missing for the cleaned Secchi analysis. The report identifies two particularly low readings at station `TCEQMAIN-14783` (May 31, 2017 and March 27, 2023). The 0.10 m threshold is an analytical screening choice; it should not be treated as definitive proof that every value below the threshold is erroneous. The choice of threshold can affect the number of observations included.

### 5. Seasonal sensitivity

The report also examines wet and dry seasons, defined as:

- **Wet season:** May–October.
- **Dry season:** November–April.

This provides a way to examine whether seasonal variation helps explain water-clarity patterns. Seasonal associations do not, by themselves, indicate an aquaculture effect.

## Results and interpretation

The current analysis uses 122 TSS observations and 115 screened Secchi-depth observations. Two Secchi observations below the 0.10 m screening threshold are excluded from the screened Secchi analyses; the original observations remain in the long-format source file.

The pooled Wilcoxon rank-sum tests did not show a statistically clear difference between periods:

| Response | Before 2022 median | 2022 onward median | Wilcoxon p-value |
|---|---:|---:|---:|
| TSS | 19 mg/L | 20 mg/L | 0.2387 |
| Secchi depth | 0.65 m | 0.65 m | 0.5465 |

The mixed-effects models provide additional ways to examine the data while accounting for station-level grouping:

- **Period-only models:** the estimated period effect was 0.09593 on the log-TSS scale (t = 0.780) and 0.02858 m for Secchi depth (t = 0.483).
- **Month-adjusted distance-gradient models:** the period-by-distance interaction estimate was -0.00469 for log(TSS) (t = -0.330) and 0.00364 m per km for Secchi depth (t = 0.463). These small t-statistics do not suggest a clear distance-dependent before–after pattern.
- **Secchi seasonal sensitivity model:** the wet-season estimate was -0.1636 m (t = -2.660), after accounting for period, distance, their interaction, and station-level grouping. The `lme4` output used here reports t-statistics but does not provide fixed-effect p-values by default; this estimate should not be described as statistically significant without a separately specified inferential method.

The station-level medians are not uniform across the distance gradient. The two nearest stations show higher TSS medians and lower Secchi medians after 2022, while the other stations show mixed patterns. This variation is descriptive and does not establish a farm-related effect.

Overall, the analyses do **not provide clear evidence of an overall before–after change or a consistent distance-related pattern** in water clarity at the five selected stations. This is not evidence that the farm has no effect. Limited sampling, station coverage, and the observational design may make a subtle or localized effect difficult to detect.

## Limitations

The findings should be interpreted in light of several limitations:

- **Small number of stations:** Only five monitoring stations are included.
- **Sparse and uneven sampling:** The number and timing of observations vary among stations and years, which limits statistical power and makes temporal comparisons less balanced.
- **Distance from the farm:** The nearest selected station is 3.1 km away. A localized effect closer to the farm could be missed.
- **No replicated control group:** The study uses distance as an exploratory gradient rather than comparing replicated impact and control sites.
- **Permitting versus operation date:** The 2022 permit date may not match the date when gear or oysters were first placed in the water.
- **Environmental confounding:** Rainfall, runoff, wind, waves, tides, and sediment resuspension can all influence water clarity and are not fully accounted for in this analysis.
- **Limited indicators:** TSS and Secchi depth describe aspects of water clarity but do not represent every dimension of water quality or ecosystem response.
- **Data quality and screening:** The source data include inconsistent records and very low Secchi observations that required review. Screening decisions can influence the results.
- **Causal inference:** An observational before–after comparison cannot establish that any observed change was caused by oyster aquaculture.

Future work could include confirming the actual farm operation timeline, adding more monitoring stations (especially closer to the farm), incorporating environmental covariates such as rainfall and tides, and using a stronger control–impact sampling design.

## Reproducing the workflow

Run the following commands from the repository root.

### Requirements

- A Bash-compatible shell.
- The original TCEQ results file in `data_raw/`.
- `bc` and standard command-line utilities used by the cleaning script.
- R and RStudio (recommended for the report).
- R packages used by the analysis: `tidyverse`, `lme4`, `broom.mixed`, `janitor`, and `lubridate`. The relational database script additionally requires `DBI` and `RSQLite`.

Install the R packages once, if needed:

```r
install.packages(c("tidyverse", "lme4", "broom.mixed", "janitor", "lubridate", "DBI", "RSQLite"))
```

### Run the cleaning script

From the repository root:

```bash
bash scripts/01_clean_tceq_water_quality.sh
```

This generates:

- `output/tceq_clarity_long.csv`
- `output/tceq_clarity_wide.csv`

The script also uses temporary intermediate files in `output/` while it runs.

### Run the R Markdown analysis

Open `scripts/02_analyze_clarity.Rmd` in RStudio and knit the document. The report reads `output/tceq_clarity_long.csv`, writes the same result tables and figures to the existing `results/` directory, and creates `scripts/02_analyze_clarity.html`. It does not create the `results/` directory. Re-running the report may replace files with the same names.

The standalone script `scripts/02_analyze_clarity.R` can be run with `Rscript scripts/02_analyze_clarity.R` from the repository root. It reads the same long-format input, uses the same model specifications, and writes these files to the existing `results/` directory: `period_summary.csv`, `summary_by_station.csv`, `wilcoxon_results.csv`, `model_results_clarity.csv`, `model_sample_sizes.csv`, `tss_by_period_station.png`, and `secchi_by_period_station.png`. It does not create that directory.

## References

- Texas Commission on Environmental Quality (TCEQ) water-quality monitoring data accessed through the [Water Quality Portal](https://www.waterqualitydata.us/).
- Texas Parks and Wildlife Department (TPWD), [Texas COM Site Viewer](https://tpwd.texas.gov/), used to identify the farm location.

