# discaRd <img src="docs/apple-touch-icon-180x180.png" align="right" height="120" />

An R package for calculating fishery discards, CVs, and observer sample-size targets using the Cochran ratio estimator, including full integration with the Greater Atlantic Regional Fisheries Office (GARFO) **Catch Accounting and Monitoring System (CAMS)**.

Developed originally as part of the [2016 GARFO Discard Methodology Peer Review](https://www.fisheries.noaa.gov/new-england-mid-atlantic/science-data/discard-methodology) and extended in v2.x to power CAMS production and diagnostic discard pipelines.

## Installation

```r
remotes::install_github("noaa-garfo/discaRd")
```

An Oracle connection (`ROracle`) is only required when pulling `CAMS_OBS_CATCH` / `CFG_*` tables via `get_catch_obs()` or running the full `MAPS` pipeline. Standalone estimation (`run_discard()`, `calc_cochran_rate_strata()`) and diagnostic workflows with preloaded tables run offline.

## Core Workflows

### 1. Standalone Cochran Estimation
User-supplied stratification (`assign_strata()`) with no hardcoded fishery assumptions:
- `calc_cochran_rate()` — Cochran ratio estimate, variance, RSE (CV), and required sample size for a target CV.
- `calc_cochran_rate_strata()` — vectorized stratum-level Cochran estimation across total and observed trips.
- `run_discard()` — end-to-end wrapper combining `assign_strata()`, `make_bdat_focal()`, and `calc_cochran_rate_strata()`.

### 2. CAMS Production Pipelines
Used by `MAPS` to generate `.fst` trip-level discard estimates (with optional `run_parallel = TRUE` across species):
- `get_catch_obs()` & `make_mrem_table()` — extract and format `CAMS_OBS_CATCH`, `CAMS_SUBTRIP`, and MREM KALL adjustments into `gf_dat`, `non_gf_dat`, and `all_dat`.
- `discard_generic()` — calendar and non-groundfish species estimation.
- `discard_groundfish()` & `scallop_subroutine()` — groundfish trips, non-groundfish trips, EM/MREM rule-based overrides, and scallop-trip substitution.

### 3. Diagnostic & Scenario Testing
Run against custom Oracle schemas (default `"CAMS_GARFO"`) or modified support tables (`CAMS_GEAR_STRATA`, `STOCK_AREAS`, `CAMS_DISCARD_MORTALITY_STOCK`, `OBS_REMOVE`) and return in-memory trip tables and strata summaries:
- `get_catch_obs_diag()`
- `discard_generic_diagnostic()`
- `discard_groundfish_diagnostic()`
- `scallop_subroutine_diag()`
- `parse_discard_diag()`

## Discard Source Hierarchy

`assign_discard_source()` and `add_nobs()` assign each subtrip's discard source and effective sample sizes (`n_USED`, `N_USED`) using a fallback cascade:

| Code | Source | Description |
|:---|:---|:---|
| `O` | Observed | Observed trip with ≥ 1 observed haul (`LINK3_OBS == 1`) |
| `I` | In-season | Full stratification with ≥ 5 observed trips in the current year |
| `T` | Transition | < 5 current-year trips, blended with prior-year rate (`get_trans_rate()`) |
| `A` / `GM` | Assumed / Gear-Mesh | Secondary rollup (sector/gear/mesh for groundfish; gear/mesh for non-groundfish) |
| `B` / `G` | Broad Stock / Gear | 2-year broad stock or gear-only fallback rate |
| `R` | Rule-based | MREM allocated groundfish override (rate = 0) |
| `N` | Non-estimated | Gear/stratum not estimated (`ESTIMATE_DISCARDS == 0`) |

## Examples

### Standalone Cochran Estimation
```r
library(discaRd)

res <- run_discard(
  bdat = observed_trips,
  ddat_focal = all_trips,
  species_itis = "172735",
  stratvars = c("SPECIES_ESTIMATION_REGION", "CAMS_GEAR_GROUP", "MESH_CAT")
)

res$allest$C
```

### CAMS Diagnostic Run
```r
library(discaRd)

mrem_table <- make_mrem_table(con)
dat <- get_catch_obs_diag(con, start_year = 2021, end_year = 2023, mrem_table = mrem_table)

diag <- discard_generic_diagnostic(
  con = con,
  species = species_row,
  FY = 2022,
  all_dat = dat$all_dat,
  return_table = TRUE,
  return_summary = TRUE,
  CAMS_GEAR_STRATA = CAMS_GEAR_STRATA,
  STOCK_AREAS = STOCK_AREAS,
  CAMS_DISCARD_MORTALITY_STOCK = CAMS_DISCARD_MORTALITY_STOCK,
  OBS_REMOVE = OBS_REMOVE
)

trips <- parse_discard_diag(diag$trips_discard, FY_species = 2022)
```

## Vignettes

See `vignettes/` for detailed walkthroughs:
- `standalone_cochran_example` — offline standalone Cochran estimation example
- `discard_diagnostic` — CAMS diagnostic workflow
- `discard_diagnostic_example_ytf` — yellowtail flounder diagnostic example
- `scallop_trip_treatment` — scallop-trip substitution details

## Development & Testing

```r
devtools::test()
```
