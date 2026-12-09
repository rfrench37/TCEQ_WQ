#!/bin/bash
# ------------------------------------------------------------------
# 01_clean_tceq_water_quality.sh
# Cleans TCEQ water quality data to study water clarity (TSS + Secchi)
# near a Coastal Bend oyster farm, before vs after 2022.
#
# Input : data_raw/tceq_water_quality_results_coastal_bend_2016_2026.csv
# Output: output/tceq_clarity_long.csv  (one row per station/date/parameter)
#         output/tceq_clarity_wide.csv  (one row per station/date)
#
# Uses only basic shell tools (cut, grep, sed, sort, bc) - no awk.
# Expected result: 127 station-date rows.
# ------------------------------------------------------------------
set -e
cd "$(dirname "$0")/.."          # run from project root regardless of cwd
mkdir -p output
RAW=data_raw/tceq_water_quality_results_coastal_bend_2016_2026.csv

# Stations with data before and after 2022, by distance from the farm:
#   17692 (3.1 km), 13400 (9.9 km), 17724 (13.3 km), 13402 (14.9 km), 14783 (26 km)

# --- Step A: neutralize commas inside quoted parameter/text names ---
# Some Result_Characteristic values contain commas, which would shift
# the comma-delimited columns. Replace those commas with semicolons.
sed -e 's/"Alkalinity, total"/Alkalinity; total/g' \
    -e 's/"Biological, Algae, Cyanobacteria"/Biological; Algae; Cyanobacteria/g' \
    -e 's/"Biological, Algae, Phytoplankton"/Biological; Algae; Phytoplankton/g' \
    -e 's/"Biological, Counts"/Biological; Counts/g' \
    -e 's/"Depth, Secchi disk depth"/Depth; Secchi disk depth/g' \
    -e 's/"Hardness, magnesium"/Hardness; magnesium/g' \
    -e 's/"Inorganics, Major, Metals"/Inorganics; Major; Metals/g' \
    -e 's/"Inorganics, Major, Non-metals"/Inorganics; Major; Non-metals/g' \
    -e 's/"Inorganics, Minor, Metals"/Inorganics; Minor; Metals/g' \
    -e 's/"Inorganics, Minor, Non-metals"/Inorganics; Minor; Non-metals/g' \
    -e 's/"Organics, Other"/Organics; Other/g' \
    -e 's/"Temperature, sample"/Temperature; sample/g' \
    -e 's/"TOTAL NITROGEN, MIXED FORMS"/TOTAL NITROGEN; MIXED FORMS/g' \
    -e 's/"TOTAL PHOSPHORUS, MIXED FORMS"/TOTAL PHOSPHORUS; MIXED FORMS/g' \
    -e 's/"Wind direction (direction from, expressed 0-360 deg)"/Wind direction (direction from; expressed 0-360 deg)/g' \
    "$RAW" > output/results_fixed.csv

# --- Step B: extract station(9), type(32), date(51), parameter(90), value(114) ---
# cut outputs fields in ascending order: station,type,date,parameter,value
cut -d, -f9,32,51,90,114 output/results_fixed.csv > output/extract.csv

# --- Step C: keep 5 stations, drop QC samples, keep only TSS and Secchi ---
grep -E '^TCEQMAIN-(17692|13400|17724|13402|14783),' output/extract.csv \
  | grep -v 'Quality Control' \
  | grep -E ',(Total suspended solids|Depth; Secchi disk depth),' \
  > output/filtered.csv

# --- Step D: label each row before_2022 / 2022_onward ---
while IFS= read -r line; do
  yr=$(printf '%s' "$line" | cut -d, -f3 | cut -d- -f1)
  if [ "$yr" -lt 2022 ]; then per="before_2022"; else per="2022_onward"; fi
  printf '%s,%s\n' "$line" "$per"
done < output/filtered.csv > output/labeled.csv

# --- Step E: average repeat readings per station+date+parameter (long table) ---
sort -t, -k1,1 -k3,3 -k4,4 output/labeled.csv > output/sorted.csv
echo "station_id,date,period,parameter,value,n_values" > output/tceq_clarity_long.csv
prev=""; sum=0; n=0; pstation=""; pdate=""; pperiod=""; pparam=""
while IFS=, read -r station type date param value period; do
  key="$station|$date|$param"
  if [ "$key" = "$prev" ]; then
    sum=$(echo "$sum + $value" | bc); n=$((n+1))
  else
    if [ -n "$prev" ]; then
      avg=$(echo "scale=4; $sum / $n" | bc)
      printf '%s,%s,%s,%s,%s,%s\n' "$pstation" "$pdate" "$pperiod" "$pparam" "$avg" "$n" >> output/tceq_clarity_long.csv
    fi
    prev="$key"; sum="$value"; n=1
    pstation="$station"; pdate="$date"; pperiod="$period"; pparam="$param"
  fi
done < output/sorted.csv
if [ -n "$prev" ]; then
  avg=$(echo "scale=4; $sum / $n" | bc)
  printf '%s,%s,%s,%s,%s,%s\n' "$pstation" "$pdate" "$pperiod" "$pparam" "$avg" "$n" >> output/tceq_clarity_long.csv
fi

# --- Step F: build wide table (one row per station+date) ---
echo "station_id,date,period,total_suspended_solids_mg_per_l,secchi_depth_m" > output/tceq_clarity_wide.csv
prev=""; tss=""; secchi=""; ps=""; pd=""; pp=""
tail -n +2 output/tceq_clarity_long.csv | sort -t, -k1,1 -k2,2 > output/long_sorted.tmp
while IFS=, read -r station date period param value nvals; do
  key="$station|$date"
  if [ "$key" != "$prev" ] && [ -n "$prev" ]; then
    printf '%s,%s,%s,%s,%s\n' "$ps" "$pd" "$pp" "$tss" "$secchi" >> output/tceq_clarity_wide.csv
    tss=""; secchi=""
  fi
  ps="$station"; pd="$date"; pp="$period"
  case "$param" in
    "Total suspended solids") tss="$value" ;;
    "Depth; Secchi disk depth") secchi="$value" ;;
  esac
  prev="$key"
done < output/long_sorted.tmp
printf '%s,%s,%s,%s,%s\n' "$ps" "$pd" "$pp" "$tss" "$secchi" >> output/tceq_clarity_wide.csv

# remove any stray blank row
grep -v '^,,,,$' output/tceq_clarity_wide.csv > output/tmp.csv && mv output/tmp.csv output/tceq_clarity_wide.csv

# --- clean up intermediates ---
rm -f output/results_fixed.csv output/extract.csv output/filtered.csv output/labeled.csv output/sorted.csv output/long_sorted.tmp

echo "Done. Rows in wide table (excluding header):"
tail -n +2 output/tceq_clarity_wide.csv | wc -l
