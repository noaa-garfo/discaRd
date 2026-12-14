test_that("add_nobs reaches fallback branch for DISCARD_SOURCE == 'A' and handles empty sidx", {
  df_a <- tibble::tibble(
    CAMSID = c("1", "2", "3"),
    SUBTRIP = c("1", "1", "1"),
    LINK1 = c(NA_character_, NA_character_, NA_character_),
    DISCARD_SOURCE = c("A", "A", "GM"),
    STRATA_USED = c("A_COL", "A_COL", "A_COL"),
    A_COL = c("S1", "S1", "S1"),
    FULL_STRATA = c("F", "F", "F"),
    n_obs_trips_f = c(1L, 1L, 1L),
    n_obs_trips_p = c(2L, 2L, 2L),
    n_obs_trips_f_a = c(6L, 3L, 2L),
    n_obs_trips_p_a = c(4L, 5L, 5L),
    n_B = c(0L, 0L, 0L)
  )

  res_a <- add_nobs(df_a)
  expect_equal(res_a$n_USED, c(6L, 8L, 7L))
  expect_equal(res_a$N_USED, c(3L, 3L, 3L))

  df_obs_only <- df_a
  df_obs_only$DISCARD_SOURCE <- "O"
  df_obs_only$LINK1 <- c("L1", "L2", "L3")
  df_obs_only$STRATA_USED <- ""
  res_obs <- add_nobs(df_obs_only)
  expect_equal(nrow(res_obs), 3L)
  expect_true(all(is.na(res_obs$N_USED)))

  df_it <- tibble::tibble(
    CAMSID = c("1", "2", "3", "4"),
    SUBTRIP = c("1", "1", "1", "1"),
    LINK1 = c(NA_character_, NA_character_, "L3", NA_character_),
    DISCARD_SOURCE = c("I", "T", "O", "I"),
    STRATA_USED = c("A_COL", "A_COL", "", "A_COL"),
    A_COL = c("S1", "S1", "S2", "S1"),
    FULL_STRATA = c("F", "F", "F", "F"),
    n_obs_trips_f = c(6L, 2L, 0L, 6L),
    n_obs_trips_p = c(1L, 6L, 0L, 1L),
    n_obs_trips_f_a = c(6L, 2L, 0L, 6L),
    n_obs_trips_p_a = c(1L, 6L, 0L, 1L),
    n_B = c(0L, 0L, 0L, 0L)
  )
  res_it <- add_nobs(df_it)
  expect_equal(res_it$N_I, c(3L, 3L, 0L, 3L))
  expect_equal(res_it$N_T, c(3L, 3L, 0L, 3L))
  expect_equal(res_it$N_USED, c(3L, 3L, NA_integer_, 3L))
})

test_that("make_strata_desc handles empty and mixed STRATA_USED", {
  df_empty <- tibble::tibble(
    STRATA_USED = c("", NA_character_),
    A = c("A1", "A2"),
    B = c("B1", "B2")
  )

  res_keep <- make_strata_desc(df_empty, remove = FALSE)
  expect_equal(nrow(res_keep), 2L)
  expect_true("STRATA_USED_DESC" %in% names(res_keep))

  res_drop <- make_strata_desc(df_empty, remove = TRUE)
  expect_equal(nrow(res_drop), 0L)
  expect_true("STRATA_USED_DESC" %in% names(res_drop))

  df_mixed <- tibble::tibble(
    STRATA_USED = c("A", "A;B", ""),
    A = c("A1", "A2", "A3"),
    B = c("B1", "B2", "B3")
  )
  res_mixed <- make_strata_desc(df_mixed, remove = FALSE)
  expect_equal(nrow(res_mixed), 3L)
  expect_setequal(res_mixed$STRATA_USED_DESC, c("A1", "A2;B2", NA_character_))
})

test_that("unite_by_source does not leave rowwise grouping and handles empty strata", {
  df <- tibble::tibble(
    STRATA_USED = c("A;B", "A;B"),
    A = c("X", "Y"),
    B = c("1", "2")
  )
  res <- unite_by_source(df)
  expect_false(inherits(res, "rowwise_df"))
  expect_equal(res$STRATA_USED_DESC, c("X;1", "Y;2"))

  df_blank <- tibble::tibble(STRATA_USED = c("", ""), A = c("X", "Y"))
  res_blank <- unite_by_source(df_blank)
  expect_equal(res_blank$STRATA_USED_DESC, c("", ""))
})

test_that("assign_strata handles single, multi, and NA columns without eval(parse)", {
  df <- tibble::tibble(GEAR = c("050", "050"), MESH = c("LM", NA_character_))
  res1 <- assign_strata(df, "gear")
  expect_equal(res1$STRATA, c("050", "050"))

  res2 <- assign_strata(df, c("gear", "mesh"))
  expect_equal(res2$STRATA, c("050_LM", "050_NA"))
})

test_that("calc_cochran_rate_strata aligns strata regardless of strata_complete order", {
  trips <- tibble::tibble(
    CAMSID = c("1", "2", "3"),
    SUBTRIP = c("1", "1", "1"),
    STRATA = c("trawl", "trawl", "dredge"),
    LIVE_POUNDS = c(100, 200, 500)
  )
  bydat <- tibble::tibble(
    CAMSID = c("1", "2"),
    SUBTRIP = c("1", "1"),
    LINK1 = c("L1", "L2"),
    STRATA = c("trawl", "trawl"),
    BYCATCH = c(10, 20),
    KALL = c(100, 200)
  )

  # Unsorted strata_complete ("trawl" before "dredge")
  res <- calc_cochran_rate_strata(
    bydat = bydat,
    trips = trips,
    targCV = 0.3,
    strata_name = "STRATA",
    strata_complete = c("trawl", "dredge")
  )

  expect_equal(res$C$N[res$C$STRATA == "trawl"], 2)
  expect_equal(res$C$N[res$C$STRATA == "dredge"], 1)
  expect_equal(res$C$n[res$C$STRATA == "trawl"], 2)
  expect_equal(res$C$n[res$C$STRATA == "dredge"], 0)
  expect_equal(res$C$D[res$C$STRATA == "trawl"], 30, tolerance = 1e-8)
  expect_equal(res$tout$n[res$tout$STRATA == "trawl"], 2)
  expect_equal(res$tout$n[res$tout$STRATA == "dredge"], 0)

  # Zero observed rows with unsorted strata_complete
  res_empty <- calc_cochran_rate_strata(
    bydat = bydat[0, ],
    trips = trips,
    targCV = 0.3,
    strata_name = "STRATA",
    strata_complete = c("trawl", "dredge")
  )
  expect_equal(res_empty$C$K[res_empty$C$STRATA == "trawl"], 300)
  expect_equal(res_empty$C$K[res_empty$C$STRATA == "dredge"], 500)
  expect_equal(res_empty$C$N[res_empty$C$STRATA == "trawl"], 2)
  expect_equal(res_empty$C$N[res_empty$C$STRATA == "dredge"], 1)
})

test_that("get_covrow restores dplyr.summarise.inform option on exit", {
  old_val <- getOption("dplyr.summarise.inform")
  on.exit(options(dplyr.summarise.inform = old_val), add = TRUE)
  options(dplyr.summarise.inform = TRUE)

  df <- tibble::tibble(STRATA_USED_DESC = c("S1", "S1"), DISCARD = c(10, 20), CV = c(0.1, 0.1))
  res <- get_covrow(df)
  expect_true(isTRUE(getOption("dplyr.summarise.inform")))
  expect_equal(res$covrow, c(3, 6))
})

test_that("summarise_single_discard_row collapses multi-species trips and stamps ITIS_TSN", {
  df <- tibble::tibble(
    LINK1 = c("L1", "L1", "L2"),
    CAMSID = c("C1", "C1", "C2"),
    SUBTRIP = c("1", "1", "1"),
    SPECIES_ITIS = c("172735", "164712", "164712"),
    ITIS_TSN = c("172735", "164712", "164712"),
    DISCARD = c(5, 12, 8),
    DISCARD_PRORATE = c(5, 12, 8),
    OBS_DISCARD = c(5, 12, 8)
  )

  res <- summarise_single_discard_row(df, "172735")
  expect_equal(nrow(res), 2L)
  expect_true(all(res$ITIS_TSN == "172735"))
  expect_equal(res$DISCARD[res$CAMSID == "C1"], 5)
  expect_equal(res$DISCARD[res$CAMSID == "C2"], 0)
})

test_that("vectorized calc_cochran_rate_strata matches calc_cochran_rate per stratum", {
  trips <- tibble::tibble(
    CAMSID = as.character(1:12),
    SUBTRIP = rep("1", 12),
    STRATA = c(rep("S1", 5), rep("S2", 4), rep("S3", 3)),
    LIVE_POUNDS = c(100, 150, 200, 120, 180, 300, 400, 500, 600, 100, 200, 300)
  )
  bydat <- tibble::tibble(
    CAMSID = c("1", "2", "3", "6", "7", "8", "10", "11", "12", "12b"),
    SUBTRIP = rep("1", 10),
    LINK1 = paste0("L", 1:10),
    STRATA = c("S1", "S1", "S1", "S2", "S2", "S2", "S3", "S3", "S3", "S3"),
    BYCATCH = c(5, 18, 12, 0, 0, 0, 10, 20, 30, 40),
    KALL = c(100, 150, 200, 300, 400, 500, 100, 200, 300, 400)
  )

  res <- calc_cochran_rate_strata(
    bydat = bydat,
    trips = trips,
    targCV = 0.3,
    strata_name = "STRATA",
    strata_complete = c("S1", "S2", "S3")
  )

  for (st in c("S1", "S2", "S3")) {
    sub_b <- bydat[bydat$STRATA == st, ]
    n_trips <- res$tout$N[res$tout$STRATA == st]
    n_obs <- dplyr::n_distinct(sub_b$CAMSID, sub_b$SUBTRIP)
    ref <- calc_cochran_rate(sub_b, n_trips = n_trips, n_obs = n_obs, CV_targ = 0.3)
    got <- res$C[res$C$STRATA == st, ]

    expect_equal(got$RE_mean, ref$RE_mean, tolerance = 1e-12)
    expect_equal(got$RE_var, ref$RE_var, tolerance = 1e-12)
    expect_equal(got$RE_se, ref$RE_se, tolerance = 1e-12)
    expect_equal(got$RE_rse, ref$RE_rse, tolerance = 1e-12)
    expect_equal(got$REQ_SAMPLES, ref$REQ_SAMPLES, tolerance = 1e-12)
    expect_equal(got$REQ_COV, ref$REQ_COV, tolerance = 1e-12)
  }
})

test_that("run_discard returns expected list structure without evaluating c_o_tab or aidx", {
  bdat <- tibble::tibble(
    LINK1 = c("L1", "L2", "L3"),
    CAMSID = c("1", "2", "3"),
    SUBTRIP = c("1", "1", "1"),
    SPECIES_ITIS = c("172735", "172735", "164712"),
    DISCARD = c(10, 20, 5),
    OBS_HAUL_KALL_TRIP = c(100, 200, 150),
    GEAR = c("050", "050", "050"),
    MESH = c("LM", "LM", "LM")
  )
  ddat <- tibble::tibble(
    CAMSID = c("1", "2", "3", "4"),
    SUBTRIP = c("1", "1", "1", "1"),
    LIVE_POUNDS = c(100, 200, 150, 250),
    GEAR = c("050", "050", "050", "050"),
    MESH = c("LM", "LM", "LM", "LM")
  )

  # Passing NULL c_o_tab proves unused c_o_tab overhead was removed
  res <- run_discard(
    bdat = bdat,
    ddat_focal = ddat,
    c_o_tab = NULL,
    species_itis = "172735",
    stratvars = c("gear", "mesh"),
    aidx = c(1, 2)
  )

  expect_equal(res$species, "172735")
  expect_equal(res$allest$C$n, 3)
  expect_equal(res$allest$C$N, 4)
  expect_equal(res$allest$C$RE_mean, 30 / 450, tolerance = 1e-12)
})

test_that("discard_generic_diagnostic runs end-to-end via shared run_discard_generic_species", {
  species <- tibble::tibble(
    ITIS_TSN = "172735",
    ITIS_NAME = "SUMMER FLOUNDER",
    RUN_ID = "CALENDAR"
  )
  CAMS_GEAR_STRATA <- tibble::tibble(
    GEARCODE = "050",
    CAMS_GEAR_GROUP = "050",
    COMMON_NAME = "SUMMER FLOUNDER",
    NESPP3 = "120",
    ESTIMATE_DISCARDS = 1L
  )
  STOCK_AREAS <- tibble::tibble(
    SPECIES_ESTIMATION_REGION = "MA",
    ITIS_TSN = "172735",
    AREA = "612"
  )
  CAMS_DISCARD_MORTALITY_STOCK <- tibble::tibble(
    SPECIES_ESTIMATION_REGION = "MA",
    GEARCODE = "050",
    CAMS_GEAR_GROUP = "050",
    DISC_MORT_RATIO = 0.8
  )
  OBS_REMOVE <- tibble::tibble(OBS_CODES = "999")

  dates_2022 <- as.POSIXct(paste0("2022-06-", sprintf("%02d", 1:8)), tz = "UTC")
  dates_2021 <- as.POSIXct(paste0("2021-06-", sprintf("%02d", 1:6)), tz = "UTC")

  all_dat <- tibble::tibble(
    CAMSID = as.character(1:14),
    SUBTRIP = rep("1", 14),
    DOCID = paste0(1:14, "_1"),
    DATE_TRIP = c(dates_2022, dates_2021),
    AREA = rep("612", 14),
    GEARCODE = rep("050", 14),
    MESH_CAT = rep("LM", 14),
    TRIPCATEGORY = rep("ALL", 14),
    ACCESSAREA = rep("OPEN", 14),
    FED_OR_STATE = rep("FED", 14),
    COMMON_NAME = rep("SUMMER FLOUNDER", 14),
    SPECIES_ITIS = rep("172735", 14),
    NESPP3 = rep("120", 14),
    SUBTRIP_KALL = rep(1000, 14),
    OBS_KALL = c(rep(1000, 6), rep(0, 2), rep(1000, 5), 0),
    LINK1 = c(paste0("010L", 1:6), NA, NA, paste0("010L", 9:13), NA),
    LINK3_OBS = c(rep(1, 6), NA, NA, rep(1, 5), NA),
    OFFWATCH_LINK1 = c(rep(0, 6), NA, NA, rep(0, 5), NA),
    FISHDISP = rep("001", 14),
    SOURCE = rep("NEFOP", 14),
    DISCARD = c(rep(50, 6), 0, 0, rep(40, 5), 0),
    DISCARD_PRORATE = c(rep(50, 6), 0, 0, rep(40, 5), 0),
    OBS_DISCARD = c(rep(50, 6), 0, 0, rep(40, 5), 0)
  )

  utils::capture.output(
    res <- discard_generic_diagnostic(
      con = NULL,
      species = species,
      FY = 2022,
      all_dat = all_dat,
      return_table = TRUE,
      return_summary = TRUE,
      CAMS_GEAR_STRATA = CAMS_GEAR_STRATA,
      STOCK_AREAS = STOCK_AREAS,
      CAMS_DISCARD_MORTALITY_STOCK = CAMS_DISCARD_MORTALITY_STOCK,
      OBS_REMOVE = OBS_REMOVE
    )
  )

  expect_named(res, c("trips_discard", "discard_summary"))
  expect_equal(nrow(res$trips_discard), 8L)
  expect_equal(sum(res$trips_discard$DISCARD_SOURCE == "O"), 6L)
  expect_equal(sum(res$trips_discard$DISCARD_SOURCE == "I"), 2L)
  expect_equal(res$discard_summary$N[res$discard_summary$DISCARD_SOURCE == "I"], 2L)
  expect_equal(res$discard_summary$n_f[res$discard_summary$DISCARD_SOURCE == "I"], 6)
})

test_that("discard_generic parallel and sequential runs produce identical .fst outputs", {
  skip_if_not_installed("discaRd")

  species <- tibble::tibble(
    ITIS_TSN = c("172735", "164712"),
    ITIS_NAME = c("SUMMER FLOUNDER", "ATLANTIC COD"),
    RUN_ID = c("CALENDAR", "CALENDAR")
  )
  cfg_tables <- list(
    CAMS_GEAR_STRATA = tibble::tibble(
      ITIS_TSN = c("172735", "164712"),
      SECGEAR_MAPPED = c("050", "050"),
      CAMS_GEAR_GROUP = c("050", "050"),
      COMMON_NAME = c("SUMMER FLOUNDER", "ATLANTIC COD"),
      NESPP3 = c("120", "081"),
      ESTIMATE_DISCARDS = c(1L, 1L)
    ),
    STOCK_AREAS = tibble::tibble(
      SPECIES_ESTIMATION_REGION = c("MA", "GOM"),
      ITIS_TSN = c("172735", "164712"),
      AREA = c("612", "514")
    ),
    CAMS_DISCARD_MORTALITY_STOCK = tibble::tibble(
      ITIS_TSN = c("172735", "164712"),
      SPECIES_ESTIMATION_REGION = c("MA", "GOM"),
      CAMS_GEAR_GROUP = c("050", "050"),
      DISC_MORT_RATIO = c(0.8, 1.0)
    ),
    OBS_REMOVE = tibble::tibble(
      ITIS_TSN = c("172735", "164712"),
      OBS_CODES = c("999", "999")
    )
  )

  dates_2022 <- as.POSIXct(paste0("2022-06-", sprintf("%02d", 1:8)), tz = "UTC")
  dates_2021 <- as.POSIXct(paste0("2021-06-", sprintf("%02d", 1:6)), tz = "UTC")

  mk_dat <- function(area, itis, name, nespp3, offset) {
    tibble::tibble(
      CAMSID = as.character(offset + 1:14),
      SUBTRIP = rep("1", 14),
      DOCID = paste0(offset + 1:14, "_1"),
      DATE_TRIP = c(dates_2022, dates_2021),
      AREA = rep(area, 14),
      GEARCODE = rep("050", 14),
      MESH_CAT = rep("LM", 14),
      TRIPCATEGORY = rep("ALL", 14),
      ACCESSAREA = rep("OPEN", 14),
      FED_OR_STATE = rep("FED", 14),
      COMMON_NAME = rep(name, 14),
      SPECIES_ITIS = rep(itis, 14),
      NESPP3 = rep(nespp3, 14),
      SUBTRIP_KALL = rep(1000, 14),
      OBS_KALL = c(rep(1000, 6), rep(0, 2), rep(1000, 5), 0),
      LINK1 = c(paste0("010L", offset + 1:6), NA, NA, paste0("010L", offset + 9:13), NA),
      LINK3_OBS = c(rep(1, 6), NA, NA, rep(1, 5), NA),
      OFFWATCH_LINK1 = c(rep(0, 6), NA, NA, rep(0, 5), NA),
      FISHDISP = rep("001", 14),
      SOURCE = rep("NEFOP", 14),
      DISCARD = c(rep(50, 6), 0, 0, rep(40, 5), 0),
      DISCARD_PRORATE = c(rep(50, 6), 0, 0, rep(40, 5), 0),
      OBS_DISCARD = c(rep(50, 6), 0, 0, rep(40, 5), 0)
    )
  }

  all_dat <- dplyr::bind_rows(
    mk_dat("612", "172735", "SUMMER FLOUNDER", "120", 0L),
    mk_dat("514", "164712", "ATLANTIC COD", "081", 100L)
  )

  dir_seq <- tempfile("disc_seq_")
  dir_par <- tempfile("disc_par_")
  on.exit(unlink(c(dir_seq, dir_par), recursive = TRUE), add = TRUE)

  discard_generic(
    con = NULL, species = species, FY = 2022, all_dat = all_dat,
    save_dir = dir_seq, run_parallel = FALSE, cfg_tables = cfg_tables, type_run = "prod"
  )
  discard_generic(
    con = NULL, species = species, FY = 2022, all_dat = all_dat,
    save_dir = dir_par, run_parallel = TRUE, cfg_tables = cfg_tables, type_run = "prod"
  )

  for (sp in species$ITIS_TSN) {
    f_seq <- fst::read_fst(file.path(dir_seq, paste0("discard_est_", sp, "_trips2022.fst")))
    f_par <- fst::read_fst(file.path(dir_par, paste0("discard_est_", sp, "_trips2022.fst")))
    expect_equal(f_par, f_seq)
  }
})

test_that("discard_groundfish parallel and sequential runs produce identical .fst outputs", {
  skip_if_not_installed("discaRd")

  species <- tibble::tibble(
    ITIS_TSN = c("164712", "164727"),
    ITIS_NAME = c("ATLANTIC COD", "HADDOCK"),
    RUN_ID = c("MAY", "MAY")
  )
  cfg_tables <- list(
    CAMS_GEAR_STRATA = tibble::tibble(
      ITIS_TSN = c("164712", "164727"),
      SECGEAR_MAPPED = c("050", "050"),
      CAMS_GEAR_GROUP = c("050", "050"),
      COMMON_NAME = c("ATLANTIC COD", "HADDOCK"),
      NESPP3 = c("081", "147"),
      ESTIMATE_DISCARDS = c(1L, 1L)
    ),
    STOCK_AREAS = tibble::tibble(
      SPECIES_ESTIMATION_REGION = c("GOM", "GOM"),
      ITIS_TSN = c("164712", "164727"),
      AREA = c("514", "514")
    ),
    CAMS_DISCARD_MORTALITY_STOCK = tibble::tibble(
      ITIS_TSN = c("164712", "164727"),
      SPECIES_ESTIMATION_REGION = c("GOM", "GOM"),
      CAMS_GEAR_GROUP = c("050", "050"),
      DISC_MORT_RATIO = c(1.0, 1.0)
    ),
    OBS_REMOVE = tibble::tibble(
      ITIS_TSN = c("164712", "164727"),
      OBS_CODES = c("999", "999")
    ),
    em_tab = tibble::tibble(
      SPECIES_ITIS_EVAL = character(0),
      EM_COMPARISON = character(0),
      EM_DISCARD = numeric(0),
      DELTA_DISCARD = numeric(0),
      NMFS_DISCARD = numeric(0),
      NMFS_DISCARD_SOURCE = character(0),
      VTRSERNO = character(0)
    )
  )

  mk_gf <- function(itis, name, nespp3, offset) {
    tibble::tibble(
      CAMSID = as.character(offset + 1:14),
      SUBTRIP = rep("1", 14),
      DOCID = paste0(offset + 1:14, "_1"),
      VTRSERNO = paste0("V", offset + 1:14),
      GF_YEAR = c(rep(2022, 8), rep(2021, 6)),
      SCAL_YEAR = c(rep(2022, 8), rep(2021, 6)),
      GF = rep(1, 14),
      AREA = rep("514", 14),
      GEARCODE = rep("050", 14),
      MESH_CAT = rep("LM", 14),
      SECTID = rep("1", 14),
      SECTOR_TYPE = rep("SECTOR", 14),
      EM = rep(NA_character_, 14),
      REDFISH_EXEMPTION = rep(0, 14),
      SNE_SMALLMESH_EXEMPTION = rep(0, 14),
      XLRG_GILLNET_EXEMPTION = rep(0, 14),
      EXEMPT_7130 = rep(0, 14),
      TRIPCATEGORY = rep("ALL", 14),
      ACCESSAREA = rep("OPEN", 14),
      FED_OR_STATE = rep("FED", 14),
      COMMON_NAME = rep(name, 14),
      SPECIES_ITIS = rep(itis, 14),
      ITIS_TSN = rep(itis, 14),
      NESPP3 = rep(nespp3, 14),
      SUBTRIP_KALL = rep(1000, 14),
      OBS_KALL = c(rep(1000, 6), rep(0, 2), rep(1000, 5), 0),
      LINK1 = c(paste0("010L", offset + 1:6), NA, NA, paste0("010L", offset + 9:13), NA),
      LINK3_OBS = c(rep(1, 6), NA, NA, rep(1, 5), NA),
      OFFWATCH_LINK1 = c(rep(0, 6), NA, NA, rep(0, 5), NA),
      FISHDISP = rep("001", 14),
      SOURCE = rep("NEFOP", 14),
      DISCARD = c(rep(50, 6), 0, 0, rep(40, 5), 0),
      DISCARD_PRORATE = c(rep(50, 6), 0, 0, rep(40, 5), 0),
      OBS_DISCARD = c(rep(50, 6), 0, 0, rep(40, 5), 0)
    )
  }

  gf_dat <- dplyr::bind_rows(
    mk_gf("164712", "ATLANTIC COD", "081", 0L),
    mk_gf("164727", "HADDOCK", "147", 100L)
  )
  non_gf_dat <- gf_dat |> dplyr::mutate(GF = 0, CAMSID = paste0("NG_", CAMSID), DOCID = paste0("NG_", DOCID))

  dir_seq <- tempfile("gf_seq_")
  dir_par <- tempfile("gf_par_")
  on.exit(unlink(c(dir_seq, dir_par), recursive = TRUE), add = TRUE)

  utils::capture.output(
    discard_groundfish(
      con = NULL, species = species, FY = 2022, gf_dat = gf_dat, non_gf_dat = non_gf_dat,
      gf_trips_only = FALSE, save_dir = dir_seq, run_parallel = FALSE,
      cfg_tables = cfg_tables, type_run = "prod"
    )
  )
  utils::capture.output(
    discard_groundfish(
      con = NULL, species = species, FY = 2022, gf_dat = gf_dat, non_gf_dat = non_gf_dat,
      gf_trips_only = FALSE, save_dir = dir_par, run_parallel = TRUE,
      cfg_tables = cfg_tables, type_run = "prod"
    )
  )

  for (sp in species$ITIS_TSN) {
    gf_seq <- fst::read_fst(file.path(dir_seq, paste0("discard_est_", sp, "_gftrips_only2022.fst")))
    gf_par <- fst::read_fst(file.path(dir_par, paste0("discard_est_", sp, "_gftrips_only2022.fst")))
    expect_equal(gf_par, gf_seq)

    ng_seq <- fst::read_fst(file.path(dir_seq, paste0("discard_est_", sp, "_non_gftrips2022.fst")))
    ng_par <- fst::read_fst(file.path(dir_par, paste0("discard_est_", sp, "_non_gftrips2022.fst")))
    expect_equal(ng_par, ng_seq)
  }
})

test_that("get_date_range returns expected start and end dates across FY_TYPEs", {
  expect_equal(get_date_range(2017, "APRIL"), as.Date(c("2017-03-01", "2018-02-28")))
  expect_equal(get_date_range(2018, "APRIL"), as.Date(c("2018-03-01", "2019-03-31")))
  expect_equal(get_date_range(2022, "APRIL"), as.Date(c("2022-04-01", "2023-03-31")))

  expect_equal(get_date_range(2023, "MARCH"), as.Date(c("2023-03-01", "2024-02-29")))
  expect_equal(get_date_range(2022, "MARCH"), as.Date(c("2022-03-01", "2023-02-28")))

  expect_equal(get_date_range(2022, "MAY"), as.Date(c("2022-05-01", "2023-04-30")))
  expect_equal(get_date_range(2022, "CALENDAR"), as.Date(c("2022-01-01", "2022-12-31")))
  expect_equal(get_date_range(2022, "HERRING"), as.Date(c("2022-01-01", "2022-12-31")))

  expect_equal(get_date_range(2021, "NOVEMBER"), as.Date(c("2020-11-01", "2021-10-31")))
  expect_equal(get_date_range(2022, "NOVEMBER"), as.Date(c("2021-11-01", "2022-12-31")))
  expect_equal(get_date_range(2023, "NOVEMBER"), as.Date(c("2023-01-01", "2023-12-31")))
})

test_that("get_trans_rate weights assumed and inseason rates correctly", {
  expect_equal(get_trans_rate(0, l_assumed_rate = 0.2, l_inseason_rate = 0.05, ntrans = 5), 0.2)
  expect_equal(get_trans_rate(NA, l_assumed_rate = 0.2, l_inseason_rate = 0.05, ntrans = 5), 0.2)
  expect_equal(get_trans_rate(5, l_assumed_rate = 0.2, l_inseason_rate = 0.05, ntrans = 5), 0.05)
  expect_equal(get_trans_rate(10, l_assumed_rate = 0.2, l_inseason_rate = 0.05, ntrans = 5), 0.05)

  # For v_trips = 2 < ntrans = 5, term1 = 0.7 / 2 = 0.35, term2 = 0.65
  expected_2 <- 0.35 * 0.2 + 0.65 * 0.05
  expect_equal(get_trans_rate(2, l_assumed_rate = 0.2, l_inseason_rate = 0.05, ntrans = 5), expected_2)

  # When v_trips = 1, 0.7 / 1 = 0.7 -> term1 = 0.7, term2 = 0.3
  expected_1 <- 0.7 * 0.2 + 0.3 * 0.05
  expect_equal(get_trans_rate(1, l_assumed_rate = 0.2, l_inseason_rate = 0.05, ntrans = 5), expected_1)
})

test_that("assign_discard_source assigns expected codes for GF = 1 and GF = 0", {
  base_tbl <- tibble::tibble(
    CAMSID = as.character(1:7),
    SUBTRIP = rep("1", 7),
    LINK1 = c("L1", "L2", NA, NA, NA, NA, NA),
    LINK3_OBS = c(1, 0, NA, NA, NA, NA, NA),
    OFFWATCH_LINK1 = c(0, 0, NA, NA, NA, NA, NA),
    n_obs_trips_f = c(10, 2, 5, 2, 1, 1, 1),
    n_obs_trips_p = c(10, 2, 0, 5, 2, 1, 1),
    n_obs_trips_f_a = c(10, 2, 0, 0, 5, 2, 1),
    n_obs_trips_p_a = c(10, 6, 0, 0, 0, 5, 2)
  )

  gf_out <- assign_discard_source(base_tbl, GF = 1) |> dplyr::arrange(as.integer(CAMSID))
  expect_equal(gf_out$DISCARD_SOURCE, c("O", "A", "I", "T", "A", "A", "B"))

  nongf_out <- assign_discard_source(base_tbl, GF = 0) |> dplyr::arrange(as.integer(CAMSID))
  expect_equal(nongf_out$DISCARD_SOURCE, c("O", "GM", "I", "T", "GM", "GM", "G"))
})

test_that("parse_discard_diag renames columns, cleans NaN/Inf, and handles DISCARD_SOURCE N", {
  raw_diag <- tibble::tibble(
    COMMON_NAME = c("ATLANTIC COD", "ATLANTIC COD"),
    SPECIES_ESTIMATION_REGION = c("GOM", "GOM"),
    SPECIES_ITIS = c("164712", "164712"),
    ITIS_TSN = c("164712", "164712"),
    SPECIES_ITIS_EVAL = c("164712", "164712"),
    FULL_STRATA = c("S1", "S2"),
    COAL_RATE = c(0.05, NaN),
    DISCARD = c(12.5, NA_real_),
    ACTIVITY_CODE_1 = c("NMS-SEC", "NMS-SEC"),
    n_obs_trips_f = c(10L, 0L),
    CV_f_a = c(0.12, Inf),
    CV_b = c(0.25, NaN),
    trans_rate_a = c(0.04, Inf),
    BROAD_STOCK_RATE = c(0.06, NaN),
    CV = c(0.10, Inf),
    GEARCODE = c("050", "050"),
    covrow = c(1.23456, Inf),
    N_USED = c(20L, 5L),
    n_USED = c(10L, 0L),
    DISCARD_SOURCE = c("I", "B"),
    STRATA_USED = c("S1", "S2"),
    STRATA_USED_DESC = c("DESC1", "DESC2"),
    DATE_TRIP = as.Date(c("2022-06-01", "2022-06-02")),
    YEAR = c(2022L, 2022L),
    FY_TYPE = c("MAY", "MAY"),
    CAMSID = c("C1", "C2"),
    SUBTRIP = c("1", "1"),
    GF = c(1, 1),
    AREA = c("514", "514"),
    LINK1 = c(NA_character_, NA_character_),
    OFFWATCH_LINK1 = c(NA_real_, NA_real_),
    LINK3_OBS = c(NA_real_, NA_real_),
    STRATA_ASSUMED = c("A1", "A2"),
    OBS_DISCARD = c(0, 0),
    OBS_KALL = c(0, 0),
    SUBTRIP_KALL = c(1000, 500),
    DISC_MORT_RATIO = c(1, 1),
    NEGEAR = c("050", "050"),
    CAMS_GEAR_GROUP = c("050", "050"),
    MESH_CAT = c("LM", "LM"),
    SCALLOP_AREA = c("NA", "NA")
  )

  parsed <- parse_discard_diag(raw_diag, FY_species = 2022, date_run = "2023-01-15")
  expect_s3_class(parsed, "tbl_df")
  expect_equal(parsed$FY, c(2022L, 2022L))
  expect_equal(parsed$DATE_RUN, as.Date(c("2023-01-15", "2023-01-15")))
  expect_equal(parsed$DISCARD_SOURCE, c("I", "N"))
  expect_equal(parsed$STRATA_USED, c("S1", NA_character_))
  expect_equal(parsed$STRATA_USED_DESC, c("DESC1", NA_character_))
  expect_true(is.na(parsed$CAMS_CV[2]))
  expect_true(is.na(parsed$CAMS_DISCARD_RATE[2]))
  expect_true(is.na(parsed$CAMS_DISCARD_VARIANCE[2]))
  expect_equal(parsed$N_OBSERVED[1], 10L)
  expect_equal(parsed$N_UNOBSERVED[1], 10L)
})

test_that("discard_groundfish_diagnostic runs offline with em_tab and integrates with parse_discard_diag", {
  species <- tibble::tibble(
    ITIS_TSN = "164712",
    ITIS_NAME = "ATLANTIC COD",
    NESPP3 = "081",
    RUN_ID = "MAY"
  )

  CAMS_GEAR_STRATA <- tibble::tibble(
    GEARCODE = "050",
    CAMS_GEAR_GROUP = "050",
    NESPP3 = "081",
    ESTIMATE_DISCARDS = 1
  )
  STOCK_AREAS <- tibble::tibble(
    ITIS_TSN = "164712",
    AREA = "514",
    SPECIES_ESTIMATION_REGION = "GOM"
  )
  CAMS_DISCARD_MORTALITY_STOCK <- tibble::tibble(
    ITIS_TSN = "164712",
    SPECIES_ESTIMATION_REGION = "GOM",
    CAMS_GEAR_GROUP = "050",
    DISC_MORT_RATIO = 1.0
  )
  OBS_REMOVE <- tibble::tibble(
    ITIS_TSN = "164712",
    OBS_CODES = "999"
  )
  em_tab <- tibble::tibble(
    SPECIES_ITIS_EVAL = character(0),
    EM_COMPARISON = character(0),
    EM_DISCARD = numeric(0),
    DELTA_DISCARD = numeric(0),
    NMFS_DISCARD = numeric(0),
    NMFS_DISCARD_SOURCE = character(0),
    VTRSERNO = character(0)
  )

  gf_dat <- tibble::tibble(
    CAMSID = as.character(1:14),
    SUBTRIP = rep("1", 14),
    DOCID = paste0(1:14, "_1"),
    VTRSERNO = paste0("V", 1:14),
    DATE_TRIP = as.Date("2022-06-01") + 0:13,
    YEAR = rep(2022L, 14),
    GF_YEAR = c(rep(2022, 8), rep(2021, 6)),
    SCAL_YEAR = c(rep(2022, 8), rep(2021, 6)),
    GF = rep(1, 14),
    AREA = rep("514", 14),
    GEARCODE = rep("050", 14),
    NEGEAR = rep("050", 14),
    MESH_CAT = rep("LM", 14),
    SECTID = rep("1", 14),
    SECTOR_TYPE = rep("SECTOR", 14),
    ACTIVITY_CODE_1 = rep("NMS-SEC", 14),
    SCALLOP_AREA = rep("NA", 14),
    EM = rep(NA_character_, 14),
    REDFISH_EXEMPTION = rep(0, 14),
    SNE_SMALLMESH_EXEMPTION = rep(0, 14),
    XLRG_GILLNET_EXEMPTION = rep(0, 14),
    EXEMPT_7130 = rep(0, 14),
    TRIPCATEGORY = rep("ALL", 14),
    ACCESSAREA = rep("OPEN", 14),
    FED_OR_STATE = rep("FED", 14),
    COMMON_NAME = rep("ATLANTIC COD", 14),
    SPECIES_ITIS = rep("164712", 14),
    ITIS_TSN = rep("164712", 14),
    NESPP3 = rep("081", 14),
    SUBTRIP_KALL = rep(1000, 14),
    OBS_KALL = c(rep(1000, 6), rep(0, 2), rep(1000, 5), 0),
    LINK1 = c(paste0("010L", 1:6), NA, NA, paste0("010L", 9:13), NA),
    LINK3_OBS = c(rep(1, 6), NA, NA, rep(1, 5), NA),
    OFFWATCH_LINK1 = c(rep(0, 6), NA, NA, rep(0, 5), NA),
    FISHDISP = rep("001", 14),
    SOURCE = rep("NEFOP", 14),
    DISCARD = c(rep(50, 6), 0, 0, rep(40, 5), 0),
    DISCARD_PRORATE = c(rep(50, 6), 0, 0, rep(40, 5), 0),
    OBS_DISCARD = c(rep(50, 6), 0, 0, rep(40, 5), 0)
  )
  non_gf_dat <- gf_dat |> dplyr::mutate(GF = 0, CAMSID = paste0("NG_", CAMSID), DOCID = paste0("NG_", DOCID))

  res <- NULL
  utils::capture.output(
    res <- discard_groundfish_diagnostic(
      con = NULL,
      species = species,
      FY = 2022,
      gf_dat = gf_dat,
      non_gf_dat = non_gf_dat,
      return_table = TRUE,
      return_summary = TRUE,
      CAMS_GEAR_STRATA = CAMS_GEAR_STRATA,
      STOCK_AREAS = STOCK_AREAS,
      CAMS_DISCARD_MORTALITY_STOCK = CAMS_DISCARD_MORTALITY_STOCK,
      OBS_REMOVE = OBS_REMOVE,
      em_tab = em_tab
    )
  )

  expect_type(res, "list")
  expect_true(all(c("trips_discard", "discard_summary") %in% names(res)))
  expect_gt(nrow(res$trips_discard), 0)
  expect_gt(nrow(res$discard_summary), 0)

  parsed <- parse_discard_diag(res$trips_discard, FY_species = 2022, date_run = as.Date("2023-01-01"))
  expect_gt(nrow(parsed), 0)
  expect_true(all(c("CAMS_DISCARD", "CAMS_DISCARD_VARIANCE", "DISCARD_SOURCE") %in% names(parsed)))
})




