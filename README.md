# TCEQ_WQ
Investigating the spatial relationship of oyster farms on water quality in South Texas

## Project overview
[This is a final project for Dr. Bird's Computation for 21st Century Biologists couse at TAMUCC]

**Research question:** What is the spatial scale of influence that a south Texas oyster farm has on local water quality?

**Approach:** Compare water quality at TCEQ monitoring stations located at varying distances from a single oyster farm before and after permitting in 2022 using Total Suspended Solids (TSS) and Secchi depth as measures. 

## Data sources

- **Water quality results and site locations:** Texas Commission on Environmental Quality (TCEQ) surface water quality monitoring, downloaded from the [Water Quality Portal](https://www.waterqualitydata.us) on 11/23/26.
- **Farm location:** [28.114588, -96.946040] (TPWD Texas COM Site Viewer)
- **Date range:** 2016 to 2026

### Candidate stations

Distances are straight-line distances from the farm at 28.114588, -96.946040.

- `TCEQMAIN-17692`, St. Charles Bay NE of Hail Pt: 3.1 km
- `TCEQMAIN-13400`, Mesquite Bay S of ICWW CM 13: 9.9 km
- `TCEQMAIN-17724`, Copano Bay SW Outer Lap Bank: 13.3 km
- `TCEQMAIN-13402`, Aransas Bay at GIWW: 14.9 km
- `TCEQMAIN-14783`, Copano Bay E Bayside: about 26 km
Stations 13404, 13405 and 13426 were excluded because they have little or no data after 2022.

## Folder structure 

- [`data_raw/`](data_raw/): original downloaded files, never edited
- [`scripts/`](scripts/): code for cleaning and analysis
- [`output/`](output/): intermediate files created by scripts
- [`results/`](results/): final figures and tables
- [`documentation/`](documentation/): notes, methods and data dictionaries
- [`references/`](references/): papers and sources cited

### Files in 'data_raw/'

1. `tceq_water_quality_results_coastal_bend_2016_2026.csv`: sample results for 8 stations
2. `tceq_water_quality_sites_near_farm.csv`: monitoring sites near the farm
3. `tceq_water_quality_sites_coastal_bend_all.csv`: all sites from the broader Coastal Bend search

## How to reproduce the analysis

1. 

## Methods Summary
[...]

## Limitations

- Stations are sampled only 1 to 5 times a year, so there is limited power to detect a change.
- The nearest station is 3.1 km from the farm, and a farm this size may not affect water quality that far away.
- Several farms are within 10 km of each other, so nearby stations may be influenced by more than one farm.
- Station sampling dates differ, so season and year need to be accounted for in any comparison.