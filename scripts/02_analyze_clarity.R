#!/usr/bin/env Rscript
# 02_analyze_clarity.R
# Standalone version of scripts/02_analyze_clarity.Rmd.
#
# Run from the repository root:
#   Rscript scripts/02_analyze_clarity.R
#
# Input:
#   output/tceq_clarity_long.csv
#
# Outputs (written to the existing results/ directory):
#   period_summary.csv
#   summary_by_station.csv
#   wilcoxon_results.csv
#   model_results_clarity.csv
#   model_sample_sizes.csv
#   tss_by_period_station.png
#   secchi_by_period_station.png
#
# This script does not create output/ or results/.

#### 1. Packages and paths ####

required_packages <- c(
  "tidyverse", "lme4", "broom.mixed", "janitor", "lubridate"
)
missing_packages <- required_packages[
  !vapply(required_packages, requireNamespace, logical(1), quietly = TRUE)
]
if (length(missing_packages) > 0) {
  stop(
    "Install these packages before running the analysis: ",
    paste(missing_packages, collapse = ", "),
    call. = FALSE
  )
}

suppressPackageStartupMessages({
  library(tidyverse)
  library(lme4)
  library(broom.mixed)
})

input_file <- file.path("output", "tceq_clarity_long.csv")

if (!file.exists(input_file)) {
  stop(
    "Input file not found. Run scripts/01_clean_tceq_water_quality.sh first.",
    call. = FALSE
  )
}
if (!dir.exists("results")) {
  stop(
    "The results/ directory is missing. Restore it before running this script.",
    call. = FALSE
  )
}

#### 2. Read and prepare data ####

station_info <- tibble(
  station_id = c("17692", "13400", "17724", "13402", "14783"),
  dist_km = c(3.1, 9.9, 13.3, 14.9, 26.0)
)

long_raw <- readr::read_csv(input_file, show_col_types = FALSE) %>%
  janitor::clean_names() %>%
  mutate(
    station_id = stringr::str_extract(as.character(station_id), "\\d+"),
    date = as.Date(date),
    parameter = as.character(parameter),
    parameter = case_when(
      parameter %in% c(
        "tss_mg_per_l", "total_suspended_solids_mg_per_l",
        "total_suspended_solids", "Total suspended solids"
      ) ~ "tss",
      parameter %in% c(
        "secchi_depth_m", "depth_secchi_disk_depth",
        "Depth; Secchi disk depth"
      ) ~ "secchi",
      TRUE ~ NA_character_
    ),
    value = as.numeric(value),
    period = as.character(period)
  ) %>%
  filter(!is.na(parameter), !is.na(date), !is.na(value))

if (nrow(long_raw) == 0) {
  stop("No recognized TSS or Secchi records were found.", call. = FALSE)
}
if (any(!long_raw$station_id %in% station_info$station_id)) {
  stop("One or more station IDs do not match the five-station lookup.",
       call. = FALSE)
}
if (any(!long_raw$period %in% c("before_2022", "2022_onward"))) {
  stop("Unexpected or missing period labels were found.", call. = FALSE)
}
duplicate_rows <- long_raw %>%
  count(station_id, date, period, parameter) %>%
  filter(n > 1)
if (nrow(duplicate_rows) > 0) {
  stop(
    "Duplicate station/date/period/parameter rows found. Resolve duplicates before analysis.",
    call. = FALSE
  )
}

clarity <- long_raw %>%
  select(station_id, date, period, parameter, value) %>%
  tidyr::pivot_wider(names_from = parameter, values_from = value) %>%
  left_join(station_info, by = "station_id") %>%
  mutate(
    period = factor(period, levels = c("before_2022", "2022_onward")),
    month = lubridate::month(date),
    season = factor(
      if_else(month %in% 5:10, "wet", "dry"),
      levels = c("dry", "wet")
    ),
    secchi_clean = if_else(
      !is.na(secchi) & secchi < 0.10, NA_real_, secchi
    ),
    period_label = factor(
      period,
      levels = c("before_2022", "2022_onward"),
      labels = c("Before 2022", "2022 onward")
    ),
    station_lab = forcats::fct_reorder(
      paste0("TCEQMAIN-", station_id, " (", dist_km, " km)"),
      dist_km
    )
  )

if (any(is.na(clarity$dist_km))) {
  stop("A station distance is missing after joining the station lookup.",
       call. = FALSE)
}
if (any(clarity$tss <= 0, na.rm = TRUE)) {
  stop("Non-positive TSS values found; log(TSS) cannot be calculated.",
       call. = FALSE)
}

cat("Rows after reshaping:", nrow(clarity), "\\n")
cat("TSS observations:", sum(!is.na(clarity$tss)), "\\n")
cat("Secchi observations before screening:",
    sum(!is.na(clarity$secchi)), "\\n")
cat("Secchi observations after screening:",
    sum(!is.na(clarity$secchi_clean)), "\\n")

secchi_flagged <- clarity %>%
  filter(!is.na(secchi), secchi < 0.10) %>%
  select(station_id, date, secchi)
cat("\\nSecchi observations below 0.10 m:\\n")
print(secchi_flagged)

#### 3. Descriptive summaries ####

summary_by_station <- clarity %>%
  group_by(station_id, dist_km, period) %>%
  summarize(
    n_tss = sum(!is.na(tss)),
    n_secchi = sum(!is.na(secchi_clean)),
    tss_median = if (all(is.na(tss))) NA_real_ else
      median(tss, na.rm = TRUE),
    secchi_median = if (all(is.na(secchi_clean))) NA_real_ else
      median(secchi_clean, na.rm = TRUE),
    .groups = "drop"
  ) %>%
  arrange(dist_km, period)

period_summary <- clarity %>%
  group_by(period_label) %>%
  summarize(
    n_tss = sum(!is.na(tss)),
    tss_median_mg_l = median(tss, na.rm = TRUE),
    n_secchi = sum(!is.na(secchi_clean)),
    secchi_median_m = median(secchi_clean, na.rm = TRUE),
    .groups = "drop"
  )

readr::write_csv(summary_by_station, "results/summary_by_station.csv")
readr::write_csv(period_summary, "results/period_summary.csv")

#### 4. Period comparison plots ####

period_colors <- c("Before 2022" = "#0072B2", "2022 onward" = "#E69F00")

p_tss <- ggplot(
  clarity, aes(x = period_label, y = tss, fill = period_label)
) +
  geom_boxplot(na.rm = TRUE) +
  scale_y_log10() +
  scale_fill_manual(values = period_colors) +
  facet_wrap(~ station_lab, nrow = 1) +
  labs(
    title = "Total Suspended Solids Before and After 2022",
    subtitle = "Stations ordered by distance from the farm",
    x = "Period relative to 2022 permitting",
    y = "TSS (mg/L; logarithmic scale)"
  ) +
  theme_classic() +
  theme(legend.position = "none")

p_secchi <- ggplot(
  clarity, aes(x = period_label, y = secchi_clean, fill = period_label)
) +
  geom_boxplot(na.rm = TRUE) +
  scale_fill_manual(values = period_colors) +
  facet_wrap(~ station_lab, nrow = 1) +
  labs(
    title = "Secchi Depth Before and After 2022",
    subtitle = "Stations ordered by distance from the farm",
    x = "Period relative to 2022 permitting",
    y = "Secchi depth (m)"
  ) +
  theme_classic() +
  theme(legend.position = "none")

ggsave("results/tss_by_period_station.png", p_tss,
       width = 11, height = 4, dpi = 300)
ggsave("results/secchi_by_period_station.png", p_secchi,
       width = 11, height = 4, dpi = 300)

#### 5. Pooled Wilcoxon rank-sum tests ####

wilcox_tss <- wilcox.test(tss ~ period, data = clarity, exact = FALSE)
wilcox_secchi <- wilcox.test(
  secchi_clean ~ period, data = clarity, exact = FALSE
)

wilcoxon_results <- tibble(
  response = c("TSS", "Secchi depth"),
  n_before = c(
    sum(!is.na(clarity$tss[clarity$period == "before_2022"])),
    sum(!is.na(clarity$secchi_clean[clarity$period == "before_2022"]))
  ),
  n_after = c(
    sum(!is.na(clarity$tss[clarity$period == "2022_onward"])),
    sum(!is.na(clarity$secchi_clean[clarity$period == "2022_onward"]))
  ),
  statistic = c(
    unname(wilcox_tss$statistic),
    unname(wilcox_secchi$statistic)
  ),
  p_value = c(wilcox_tss$p.value, wilcox_secchi$p.value)
)
readr::write_csv(wilcoxon_results, "results/wilcoxon_results.csv")
print(wilcoxon_results)

#### 6. Mixed-effects models ####

m_tss_period <- lmer(
  log(tss) ~ period + (1 | station_id),
  data = clarity, na.action = na.omit
)
m_secchi_period <- lmer(
  secchi_clean ~ period + (1 | station_id),
  data = clarity, na.action = na.omit
)

m_tss_distance <- lmer(
  log(tss) ~ period * dist_km + factor(month) + (1 | station_id),
  data = clarity, na.action = na.omit
)
m_secchi_distance <- lmer(
  secchi_clean ~ period * dist_km + factor(month) + (1 | station_id),
  data = clarity, na.action = na.omit
)

m_secchi_season <- lmer(
  secchi_clean ~ period * dist_km + season + (1 | station_id),
  data = clarity, na.action = na.omit
)

cat("\\nTSS period-only model:\\n")
print(summary(m_tss_period))
cat("\\nSecchi period-only model:\\n")
print(summary(m_secchi_period))
cat("\\nTSS month-adjusted distance-gradient model:\\n")
print(summary(m_tss_distance))
cat("\\nSecchi month-adjusted distance-gradient model:\\n")
print(summary(m_secchi_distance))
cat("\\nSecchi seasonal sensitivity model:\\n")
print(summary(m_secchi_season))

#### 7. Export model estimates and sample sizes ####

model_results <- bind_rows(
  broom.mixed::tidy(m_tss_period, effects = "fixed") %>%
    mutate(model = "TSS period-only"),
  broom.mixed::tidy(m_secchi_period, effects = "fixed") %>%
    mutate(model = "Secchi period-only"),
  broom.mixed::tidy(m_tss_distance, effects = "fixed") %>%
    mutate(model = "TSS distance-gradient"),
  broom.mixed::tidy(m_secchi_distance, effects = "fixed") %>%
    mutate(model = "Secchi distance-gradient"),
  broom.mixed::tidy(m_secchi_season, effects = "fixed") %>%
    mutate(model = "Secchi seasonal sensitivity")
) %>%
  select(model, effect, term, estimate, std.error, statistic)

model_sample_sizes <- tibble(
  model = c(
    "TSS period-only", "Secchi period-only",
    "TSS distance-gradient", "Secchi distance-gradient",
    "Secchi seasonal sensitivity"
  ),
  observations = c(
    nobs(m_tss_period), nobs(m_secchi_period),
    nobs(m_tss_distance), nobs(m_secchi_distance),
    nobs(m_secchi_season)
  )
)

readr::write_csv(model_results, "results/model_results_clarity.csv")
readr::write_csv(model_sample_sizes, "results/model_sample_sizes.csv")

cat("\\nModel sample sizes:\\n")
print(model_sample_sizes)

cat("\\nAnalysis complete. Results were written to the existing results/ directory.\\n")
