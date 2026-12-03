#!/usr/bin/env
# 02_analyze_clarity.R
# Impact of oyster aquaculture operations on local water quality parameters
# Responses: Total suspended solids (TSS, mg/L) and Secchi depth (m).
# Design: before_2022 vs 2022_onward across 5 TCEQMAIN stations. 
# Inputs: output/tceq_clarity_wide.csv   (from 01_clean_tceq_water_quality.sh)
# Output: results/figures & model table


#### Housekeeping ####
# Set working directory
setwd(dirname(rstudioapi::getActiveDocumentContext()$path))
getwd()

#### Install and load packages ####
install.packages(c("janitor, tidyverse", "lme4", "broom.mixed"))

library(tidyverse)      # data wrangling & ggplot
library(lme4)           # mixed-effects models
library(broom.mixed)    # tidy mixed-model output --> data frames
library(janitor)

#### User defined variables ####
# Set all defined variables here
data_clarity_file_path = "../output/tceq_clarity_wide.csv"
# Figures and tables get written here
results_dir = "../results"
# Time period labels (before --> onward)
period_levels = c("before_2022", "2022_onward")
# station distances from the oyster farm (km), near -> far
station_ids   = c("TCEQMAIN-17692", "TCEQMAIN-13400", "TCEQMAIN-17724",
                  "TCEQMAIN-13402", "TCEQMAIN-14783")
station_dists = c(3.1, 9.9, 13.3, 14.9, 26.0)
# Secchi values below this (m) are treated as decimal-entry errors
secchi_min_valid = 0.10

#### Step 1: read in data ####
clarity <- read_csv(data_clarity_file_path)
# look at tibble
clarity
# more useful peak at tibble
str(clarity)

#### Step 2: read in, clean names, and mutate ####
clarity <-
  read_csv(data_clarity_file_path) %>%
  clean_names() %>%
  rename(tss    = total_suspended_solids_mg_per_l,
         secchi = secchi_depth_m) %>%
  mutate(date   = ymd(date),
         period = factor(period, levels = period_levels),
         month  = month(date, label = FALSE))

# Check format
clarity

#### Step 3: Join station distances ####
station_info <-
  tibble(station_id = station_ids,
         dist_km    = station_dists)

clarity <-
  clarity %>%
  left_join(station_info,
            by = "station_id")

#### Step 4: Check for bad Secchi values ####
clarity <-
  clarity %>%
  mutate(secchi_clean = if_else(secchi < secchi_min_valid,
                                NA_real_,
                                secchi))
# Filter under minimum values
clarity %>%
  filter(secchi < secchi_min_valid) %>%
  select(station_id, date, secchi)

#### Step 5: Group rows by before vs. after 2022 ####
clarity %>%
  group_by(period) %>%
  summarize(n_tss         = sum(!is.na(tss)),
            n_secchi      = sum(!is.na(secchi_clean)),
            tss_median    = median(tss, na.rm = TRUE),
            secchi_median = median(secchi_clean, na.rm = TRUE))

#### Step 6: Group by station and time ####
summary_by_station <-
  clarity %>%
  group_by(station_id,
           dist_km,
           period) %>%
  summarize(tss_median    = median(tss, na.rm = TRUE),
            secchi_median = median(secchi_clean, na.rm = TRUE),
            .groups = "drop") %>%
  arrange(dist_km,
          period)
summary_by_station

# Save to results
write_csv(summary_by_station, 
          "../results/summary_by_station.csv")

#### Prep clean labels (do this once, before plotting) ####
clarity <- clarity %>%
  mutate(
    # Readable x-axis categories instead of before_2022 / 2022_onward
    period = factor(period,
                    levels = c("before_2022", "2022_onward"),
                    labels = c("Before 2022", "2022 onward")),
    # Facet label: station name + distance, ordered near -> far from farm
    station_lab = fct_reorder(paste0(station_id, " (", dist_km, " km)"), dist_km)
  )

#### Step 7: Plot TSS by time period ####
# Color palette
cb_two <- c("Before 2022" = "#0072B2",
            "2022 onward" = "#E69F00")
# Boxplot
clarity %>%
  ggplot() +
  aes(x = period,                 
      y = tss,                    
      fill = period) +
  geom_boxplot(na.rm = TRUE) +
  scale_y_log10() +               # TSS is right-skewed
  scale_fill_manual(values = cb_two) +
  facet_wrap(~ station_lab, nrow = 1) +
  labs(
    title = "Total Suspended Solids Before vs. After 2022 Permitting",
    subtitle = "By station, ordered by distance from the oyster farm",
    x = "Period (relative to 2022 permitting)",
    y = "Total suspended solids (mg/L, log scale)",
    fill = "Period"
  ) +
  theme_classic() +
  theme(legend.position = "none")

#Save boxplot
ggsave("results/tss_by_period_station.png", 
       width = 11, height = 4, dpi = 300)

#### Step 8: Plot Secchi by time period ####
# Boxplot
clarity %>%
  ggplot() +
  aes(x = period,                 
      y = secchi_clean,           
      fill = period) +
  geom_boxplot(na.rm = TRUE) +
  scale_fill_manual(values = cb_two) +
  facet_wrap(~ station_lab, nrow = 1) +
  labs(
    title = "Secchi Depth Before vs. After 2022 Permitting",
    subtitle = "By station, ordered by distance from the oyster farm",
    x = "Period (relative to 2022 permitting)",
    y = "Secchi depth (m)",
    fill = "Period"
  ) +
  theme_classic() +
  theme(legend.position = "none")

# Save boxplot
ggsave("results/secchi_by_period_station.png", 
       width = 11, height = 4, dpi = 300)

# Secchi boxplot -> results/
ggsave("../results/secchi_by_period_station.png",
       width = 11, height = 4, dpi = 300)

#### Step 9: Before/after tests ####
# non-parametric Wilcoxon rank-sum tests
wilcox.test(tss ~ period, data = clarity)
wilcox.test(secchi_clean ~ period, data = clarity)

#### Step 10: Mixed-effects models ####
# TSS is right-skewed so we log-transform
m_tss    <- lmer(log(tss) ~ period + factor(month) + (1 | station_id),
                 data = clarity)
m_secchi <- lmer(secchi_clean ~ period + factor(month) + (1 | station_id),
                 data = clarity)
summary(m_tss)
summary(m_secchi)

#### Step 11: BACI gradient ####
m_tss_baci    <- lmer(log(tss) ~ period * dist_km + factor(month) +
                        (1 | station_id), data = clarity)
m_secchi_baci <- lmer(secchi_clean ~ period * dist_km + factor(month) +
                        (1 | station_id), data = clarity)
summary(m_tss_baci)
summary(m_secchi_baci)

#### Step 12: Interaction plot with log-transformed TSS ####
clarity %>%
  filter(!is.na(tss)) %>%
  mutate(log_tss = log10(tss)) %>%            
  group_by(station_id, dist_km, period) %>%
  summarize(
    mean_log = mean(log_tss),                 
    se_log   = sd(log_tss) / sqrt(n()),       
    .groups  = "drop"
  ) %>%
  mutate(
    mean_tss = 10^mean_log,
    lo       = 10^(mean_log - se_log),
    hi       = 10^(mean_log + se_log)
  ) %>%
  ggplot(aes(x = period, y = mean_tss,
             color = reorder(station_id, dist_km),
             group = station_id)) +
  geom_point() +
  geom_line() +
  geom_errorbar(aes(ymin = lo, ymax = hi), width = 0.1) +
  scale_y_log10() +                           
  labs(
    x = "Period (relative to 2022 permitting)",
    y = "Geometric mean TSS (mg/L, log scale)",
    color = "Station (near\u2192far)"
  ) +
  theme_classic()

#### Interaction plot with log transformed Secchi ####
clarity %>%
  mutate(secchi_clean = if_else(secchi < 0.10, NA_real_, secchi)) %>%
  filter(!is.na(secchi_clean)) %>%
  group_by(station_id, dist_km, period) %>%
  summarize(mean_secchi = mean(secchi_clean),
            se = sd(secchi_clean) / sqrt(n()),
            .groups = "drop") %>%
  ggplot(aes(period, mean_secchi,
             color = reorder(station_id, dist_km),
             group = station_id)) +
  geom_point() + geom_line() +
  geom_errorbar(aes(ymin = mean_secchi - se, ymax = mean_secchi + se), width = 0.1) +
  labs(x = "Period (relative to 2022 permitting)",
       y = "Mean Secchi depth (m)",
       color = "Station (near\u2192far)") +
  theme_classic()

#### Step 15: lmerMod Secchi ####
m_secchi_baci <- lmer(secchi_clean ~ period * dist_km + factor(month) + (1 | station_id),
                      data = clarity)
summary(m_secchi_baci)

#### Step 16: lmerMod TSS ####
m_tss_baci <- lmer(log(tss) ~ period * dist_km + factor(month) + (1 | station_id),
                   data = clarity)
summary(m_tss_baci)

#### 2-season Secchi ####
clarity <- clarity %>%
  mutate(season = if_else(month %in% 5:10, "wet", "dry"))

m_secchi_baci <- lmer(secchi_clean ~ period * dist_km + season + (1 | station_id),
                      data = clarity)
summary(m_secchi_baci)

#### Step 15: Save combined results ####
bind_rows(
  tidy(m_tss,         effects = "fixed") %>% mutate(model = "TSS before/after"),
  tidy(m_secchi,      effects = "fixed") %>% mutate(model = "Secchi before/after"),
  tidy(m_tss_baci,    effects = "fixed") %>% mutate(model = "TSS BACI gradient"),
  tidy(m_secchi_baci, effects = "fixed") %>% mutate(model = "Secchi BACI gradient")
) %>%
  write_csv("../results/model_results_clarity.csv")
