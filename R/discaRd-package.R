#' @keywords internal
"_PACKAGE"

## usethis namespace: start
#' @import dplyr
#' @import tidyr
#' @import stringr
#' @import lubridate
#' @import foreach
#' @import doParallel
#' @import parallel
#' @import fst
#' @import DBI
#' @import ROracle
#' @importFrom rlang :=
## usethis namespace: end
NULL

utils::globalVariables(c(
  "ACCESSAREA", "ACTIVITY_CODE_1", "AREA", "BROAD_STOCK_RATE", "BYCATCH", "CAMSID",
  "CAMSID_SUBTRIP", "CAMS_CV", "CAMS_DISCARD", "CAMS_DISCARD_RATE",
  "CAMS_DISCARD_VARIANCE", "CAMS_GEAR_GROUP", "COAL_RATE", "COMMON_NAME",
  "COMMON_NAME.x", "COMMON_NAME.y", "CV", "CV.x", "CV_G", "CV_S_GM", "CV_TARG",
  "CV_b", "CV_f", "D", "DATE_RUN", "DATE_TRIP", "DISCARD", "DISCARD_PRORATE",
  "DISCARD_RATE_G", "DISCARD_RATE_S_GM", "DISCARD_SOURCE", "DISC_MORT_RATIO",
  "DOCID", "EM", "FED_OR_STATE", "FISHDISP", "FISHING_YEAR", "FULL_STRATA", "FY",
  "FY_TYPE", "GEARCODE.y", "GF", "GF_YEAR", "ITIS_TSN", "K", "KALL",
  "KALL_MREM_ADJ", "KALL_MREM_ADJ_RATIO", "K_term", "LINK1", "LINK3",
  "LINK3_OBS", "LIVE_POUNDS", "MESH_CAT", "N", "NEGEAR", "NESPP3", "NESPP3.x",
  "NESPP3.y", "N_B", "N_OBSERVED", "N_UNOBSERVED", "N_USED", "N_term",
  "OBS_CODES", "OBS_DISCARD", "OBS_HAUL_KALL_TRIP", "OBS_KALL",
  "OFFWATCH_LINK1", "REQ_COV", "REQ_SAMPLES", "RE_mean", "RE_rse", "RE_se",
  "RE_var", "ROWID", "SCALLOP_AREA", "SCAL_YEAR", "SECGEAR_MAPPED", "SOURCE",
  "SPECIES_DISCARD", "SPECIES_ESTIMATION_REGION", "SPECIES_EVAL_DISCARD",
  "SPECIES_ITIS", "STRATA", "STRATA_ASSUMED", "STRATA_FULL", "STRATA_USED",
  "STRATA_USED_DESC", "SUBTRIP", "SUBTRIP_KALL", "TDATE", "TRIPCATEGORY",
  "VTRSERNO", "YEAR", "allK", "allN", "allk", "alln", "c_o_dat2", "con_maps",
  "covrow", "database", "disc_est", "drate", "drate.x", "drate.y", "dsq_term",
  "fy", "i", "in_season_rate", "n.x", "n.y", "n_B", "n_USED", "n_obs_trips_f",
  "n_obs_trips_f_a", "n_obs_trips_p", "n_obs_trips_p_a", "nlink1", "orate",
  "previous_season_rate", "row_x", "sdsum", "sum_d", "sum_d2", "sum_dk",
  "sum_k", "sum_k2", "trans_rate", "unregister", "var"
))
