#!/usr/bin/env Rscript
# 02_analyze_clarity.R
# Analyze TSS and Secchi depth before/after the 2022 oyster-site permit date.
#
# Run from the repository root:
#   Rscript scripts/02_analyze_clarity.R
#
# Input : output/tceq_clarity_wide.csv
# Output: results/summary_by_station.csv
#         results/wilcoxon_results.csv
#         results/model_results_clarity.csv
#         results/tss_by_period_station.png
#         results/secchi_by_period_station.png
#         results/tss_distance_interaction.png
#         results/secchi_distance_interaction.png
#
# This script intentionally does not create results/. The directory should
# already exist in the repository.

#### 1. Packages and paths ####

required_packages <- c("tidyverse", "lme4", "broom.mixed", "janitor")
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

library(tidyverse)
library(lme4)
library(broom.mixed)

if (!file.exists("output/tceq_clarity_wide.csv")) {
  stop("Run scripts/01_clean_tceq_water_quality.sh from the repository root first.",
       call. = FALSE)
}
if (!dir.exists("results")) {
  stop("The results/ directory is missing. Create it or restore it from the repository.",
       call. = FALSE)
}

period_levels <- c("before_2022", "2022_onward")
station_info <- tibble(
  station_id = c(
    "TCEQMAIN-17692", "TCEQMAIN-13400", "TCEQMAIN-17724",
    "TCEQMAIN-13402", "TCEQMAIN-14783"
  ),
  dist_km = c(3.1, 9.9, 13.3, 14.9, 26.0)
)
secchi_min_valid <- 0.10
period_colors <- c("Before 2022" = "#0072B2", "2022 onward" = "#E69F00")

#### 2. Read and prepare data ####

clarity <- readr::read_csv(
  "output/tceq_clarity_wide.csv",
  show_col_types = FALSE
) %>%
  janitor::clean_names() %>%
  rename(
    tss = total_suspended_solids_mg_per_l,
    secchi = secchi_depth_m
  ) %>%
  mutate(
    date = as.Date(date),
    period = factor(period, levels = period_levels),
    month = lubridate::month(date),
    season = factor(
      if_else(month %in% 5:10, "wet", "dry"),
      levels = c("dry", "wet")
    )
  ) %>%
  left_join(station_info, by = "station_id") %>%
  mutate(
    secchi_clean = if_else(secchi < secchi_min_valid, NA_real_, secchi),
    period_label = factor(
      period,
      levels = period_levels,
      labels = c("Before 2022", "2022 onward")
    ),
    station_lab = forcats::fct_reorder(
      paste0(station_id, " (", dist_km, " km)"),
      dist_km
    )
  )

if (any(is.na(clarity$dist_km))) {
  stop("One or more station IDs in the input do not match station_info.",
       call. = FALSE)
}

cat("Rows in analysis dataset:", nrow(clarity), "\n")
cat("TSS observations:", sum(!is.na(clarity$tss)), "\n")
cat("Secchi observations before screening:", sum(!is.na(clarity$secchi)), "\n")
cat("Secchi observations after screening:", sum(!is.na(clarity$secchi_clean)), "\n")
cat("\nObservations by period:\n")
print(count(clarity, period, .drop = FALSE))
cat("\nSecchi readings below the screening threshold:\n")
print(
  clarity %>%
    filter(!is.na(secchi), secchi < secchi_min_valid) %>%
    select(station_id, date, secchi)
)

#### 3. Descriptive summaries ####

summary_by_station <- clarity %>%
  group_by(station_id, dist_km, period) %>%
  summarize(
    n_tss = sum(!is.na(tss)),
    n_secchi = sum(!is.na(secchi_clean)),
    tss_median = if (all(is.na(tss))) NA_real_ else median(tss, na.rm = TRUE),
    secchi_median = if (all(is.na(secchi_clean))) NA_real_ else
      median(secchi_clean, na.rm = TRUE),
    .groups = "drop"
  ) %>%
  arrange(dist_km, period)

readr::write_csv(summary_by_station, "results/summary_by_station.csv")

#### 4. Period comparison plots ####

p_tss <- ggplot(clarity, aes(x = period_label, y = tss, fill = period_label)) +
  geom_boxplot(na.rm = TRUE) +
  scale_y_log10() +
  scale_fill_manual(values = period_colors) +
  facet_wrap(~ station_lab, nrow = 1) +
  labs(
    title = "Total Suspended Solids Before and After 2022",
    subtitle = "Stations ordered by distance from the oyster aquaculture site",
    x = "Period relative to 2022 permitting",
    y = "Total suspended solids (mg/L; log scale)"
  ) +
  theme_classic() +
  theme(legend.position = "none")

ggsave("results/tss_by_period_station.png", p_tss,
       width = 11, height = 4, dpi = 300)

p_secchi <- ggplot(
  clarity,
  aes(x = period_label, y = secchi_clean, fill = period_label)
) +
  geom_boxplot(na.rm = TRUE) +
  scale_fill_manual(values = period_colors) +
  facet_wrap(~ station_lab, nrow = 1) +
  labs(
    title = "Secchi Depth Before and After 2022",
    subtitle = "Stations ordered by distance from the oyster aquaculture site",
    x = "Period relative to 2022 permitting",
    y = "Secchi depth (m)"
  ) +
  theme_classic() +
  theme(legend.position = "none")

ggsave("results/secchi_by_period_station.png", p_secchi,
       width = 11, height = 4, dpi = 300)

#### 5. Pooled Wilcoxon rank-sum tests ####

wilcox_tss <- wilcox.test(tss ~ period, data = clarity, exact = FALSE)
wilcox_secchi <- wilcox.test(
  secchi_clean ~ period, data = clarity, exact = FALSE
)

wilcoxon_results <- tibble(
  response = c("TSS (mg/L)", "Secchi depth (m)"),
  statistic = c(
    unname(wilcox_tss$statistic),
    unname(wilcox_secchi$statistic)
  ),
  p_value = c(wilcox_tss$p.value, wilcox_secchi$p.value)
)
readr::write_csv(wilcoxon_results, "results/wilcoxon_results.csv")
print(wilcoxon_results)

#### 6. Mixed-effects models ####
# These formulas match the primary models in 02_analyze_clarity.Rmd.
# The period-by-distance term tests whether the before/after pattern varies
# across the five-station distance gradient. Station is a random intercept.

m_secchi <- lmer(
  secchi_clean ~ period * dist_km + season + (1 | station_id),
  data = clarity,
  na.action = na.omit
)
m_tss <- lmer(
  log(tss) ~ period * dist_km + season + (1 | station_id),
  data = clarity,
  na.action = na.omit
)

print(summary(m_secchi))
print(summary(m_tss))

model_results <- bind_rows(
  broom.mixed::tidy(m_secchi, effects = "fixed") %>%
    mutate(response = "Secchi (m)"),
  broom.mixed::tidy(m_tss, effects = "fixed") %>%
    mutate(response = "log(TSS)")
) %>%
  select(effect, term, estimate, std.error, statistic, response)

readr::write_csv(model_results, "results/model_results_clarity.csv")

cat("\nModel sample sizes:\n")
cat("Secchi model n =", nobs(m_secchi), "\n")
cat("log(TSS) model n =", nobs(m_tss), "\n")

#### 7. Distance-gradient interaction plots ####

tss_gradient <- clarity %>%
  filter(!is.na(tss), tss > 0) %>%
  mutate(log_tss = log10(tss)) %>%
  group_by(station_id, dist_km, period_label) %>%
  summarize(
    mean_log = mean(log_tss),
    se_log = sd(log_tss) / sqrt(n()),
    .groups = "drop"
  ) %>%
  mutate(
    mean_tss = 10^mean_log,
    lower = 10^(mean_log - se_log),
    upper = 10^(mean_log + se_log)
  )

p_tss_gradient <- ggplot(
  tss_gradient,
  aes(x = period_label, y = mean_tss,
      color = reorder(station_id, dist_km), group = station_id)
) +
  geom_point() +
  geom_line() +
  geom_errorbar(aes(ymin = lower, ymax = upper), width = 0.1) +
  scale_y_log10() +
  labs(
    title = "TSS Across the Station Distance Gradient",
    x = "Period relative to 2022 permitting",
    y = "Geometric mean TSS (mg/L; log scale)",
    color = "Station (near to far)"
  ) +
  theme_classic()

ggsave("results/tss_distance_interaction.png", p_tss_gradient,
       width = 8, height = 5, dpi = 300)

secchi_gradient <- clarity %>%
  filter(!is.na(secchi_clean)) %>%
  group_by(station_id, dist_km, period_label) %>%
  summarize(
    mean_secchi = mean(secchi_clean),
    se = sd(secchi_clean) / sqrt(n()),
    .groups = "drop"
  )

p_secchi_gradient <- ggplot(
  secchi_gradient,
  aes(x = period_label, y = mean_secchi,
      color = reorder(station_id, dist_km), group = station_id)
) +
  geom_point() +
  geom_line() +
  geom_errorbar(
    aes(ymin = mean_secchi - se, ymax = mean_secchi + se),
    width = 0.1
  ) +
  labs(
    title = "Secchi Depth Across the Station Distance Gradient",
    x = "Period relative to 2022 permitting",
    y = "Mean Secchi depth (m)",
    color = "Station (near to far)"
  ) +
  theme_classic()

ggsave("results/secchi_distance_interaction.png", p_secchi_gradient,
       width = 8, height = 5, dpi = 300)

cat("\nAnalysis complete. Files saved in the existing results/ directory.\n")
