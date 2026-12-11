#' discard_groundfish: Calculate groundfish discards
#'
#' @param con ROracle connection to Oracle (e.g. MAPS)
#' @param species dataframe with species info
#' @param FY Fishing Year
#' @param gf_dat Data frame of groundfish trips built from CAMS_OBS_CATCH and control script routine
#' @param non_gf_dat Data frame of non-groundfish trips built from CAMS_OBS_CATCH and control script routine
#' @param gf_trips_only Flag if user only wants to run groundfish trips (e.g. for quota monitoring)
#' @param save_dir Directory to save (and load saved) results
#' @param run_parallel option to run species discard calculations in parallel
#'
#' @return nothing currently, writes out to fst files (add oracle?)
#'@author Benjamin Galuardi
#' @export
#'
discard_groundfish <- function(con
                               , species = species
                               , FY = fy
                               , gf_dat = gf_dat
                               , non_gf_dat = non_gf_dat
                               , gf_trips_only = F
                               , save_dir = file.path(getOption("maps.discardsPath"), "groundfish")
                               , run_parallel = FALSE
) {

  config_run <- configr::read.config(file = here::here("configRun.toml"))
  pw <- as.character(config_run$pw)

  if(!dir.exists(save_dir)) {
    dir.create(save_dir, recursive = TRUE)
    if (.Platform$OS.type == "unix") system(paste("chmod 770 -R", save_dir))
  }

  FY_TYPE = species$RUN_ID[1]

  ## ----loop through the sector trips for each stock, eval = T-----------------------------------------------------------------------

  # Stratification variables ----

  stratvars = c('FY'
                , 'FY_TYPE'
                , 'SPECIES_ESTIMATION_REGION'
                , 'CAMS_GEAR_GROUP'
                 , 'MESH_CAT'
                 , 'SECTID'
                 , 'EM'
                 , "REDFISH_EXEMPTION"
                 , "SNE_SMALLMESH_EXEMPTION"
                 , "XLRG_GILLNET_EXEMPTION"
                 , "EXEMPT_7130"
  )

  fishdisp_exclude = c(39,90,98) |>
    stringr::str_pad(3, side = 'left', pad = 0)

  # add a second SECTORID for Common pool/all others

  `%op%` <- if (run_parallel) `%dopar%` else `%do%`

  ncores <- dplyr::case_when(
    config_run$load$type_run == "preprod" ~ min(length(unique(species$ITIS_TSN)), 5, parallel::detectCores() -1),
    TRUE ~ min(length(unique(species$ITIS_TSN)), 13, parallel::detectCores() -1)
  )

  cl <- makePSOCKcluster(ncores)
  registerDoParallel(cl, cores = ncores)

  tryCatch({
    foreach(
      i = seq_along(species$ITIS_TSN),
      .export = c("pw", "database"),
      .noexport = "con",
      .packages = c("discaRd", "dplyr", "MAPS", "DBI", "ROracle", "apsdFuns", "keyring", "fst")
    ) %op% {

      options(keyring_file_lock_timeout = 100000)

      # keyring unlock
      if(!exists("pw")) {
        con_run <- configr::read.config(file = here::here("configRun.toml"))
        pw <- con_run$pw
      }

      keyring::keyring_unlock(keyring = 'apsd', password = pw)

      con <- apsdFuns::roracle_login(key_name = 'apsd', key_service = database, schema = 'maps')
      on.exit(DBI::dbDisconnect(con), add = TRUE)

      t1 = Sys.time()

      logr::log_print(paste0('Running ', species$ITIS_NAME[i], ' for Fishing Year ', FY))

      species_itis = species$ITIS_TSN[i]

      # flag allocated vs non-allocated ----
      # Halibut, Ocean Put, Woffish, Winodwpane are unallocated.

      allocated = ifelse(species_itis %in% c(172933, 630979, 171341, 172746), F, T)

      # Support table import by species ----

      # GEAR TABLE
      CAMS_GEAR_STRATA = ROracle::dbGetQuery(con, 'select * from CFG_GEARCODE_STRATA') |>
        dplyr::rename(GEARCODE = SECGEAR_MAPPED) |>
        dplyr::filter(ITIS_TSN == species_itis) |>
        dplyr::select(-NESPP3, -ITIS_TSN)

      # Stat areas table
      # unique stat areas for stock ID if needed
      STOCK_AREAS = ROracle::dbGetQuery(con, 'select * from CFG_STATAREA_STOCK') |>
        dplyr::filter(ITIS_TSN == species_itis) |>
        group_by(SPECIES_ESTIMATION_REGION, ITIS_TSN) |>
        distinct(AREA) |>
        mutate(AREA = as.character(AREA)) |>
        ungroup()

      # Mortality table
      # TODO: This can become MAPS:::cfg_discard_mortality_stock once added to the config load
      CAMS_DISCARD_MORTALITY_STOCK = ROracle::dbGetQuery(con, "select * from CFG_DISCARD_MORTALITY_STOCK") |>
        mutate(GEARCODE = CAMS_GEAR_GROUP
               , CAMS_GEAR_GROUP = as.character(CAMS_GEAR_GROUP)) |>
        dplyr::filter(ITIS_TSN == species_itis) |>
        dplyr::select(-ITIS_TSN)

      # Observer codes to be removed
      OBS_REMOVE = ROracle::dbGetQuery(con, "select * from CFG_OBSERVER_CODES") |>
        dplyr::filter(ITIS_TSN == species_itis) |>
        distinct(OBS_CODES)

      # TODO: Convert these logr::log_print() statements to logr file write outs
      logr::log_print(paste0('Adding EM values for ', species$ITIS_NAME[i], ' Groundfish Trips ', FY))

      em_tab = ROracle::dbGetQuery(conn = con, statement = "
  			 select  ITIS_TSN as SPECIES_ITIS_EVAL
  			 , EM_COMPARISON
  			 , EM_DISCARD
  			 , DELTA_DISCARD
  			 , NMFS_DISCARD
  			 , NMFS_DISCARD_SOURCE
  			 , VTRSERNO
  			 from
  			 CAMS_GF_EM_DELTA_VTR_DISCARD
  			 ") |>
        as_tibble()

      emjoin <- run_discard_gf_species(
        species_itis = species_itis,
        species_name = species$ITIS_NAME[i],
        FY = FY,
        FY_TYPE = FY_TYPE,
        gf_dat = gf_dat,
        CAMS_GEAR_STRATA = CAMS_GEAR_STRATA,
        STOCK_AREAS = STOCK_AREAS,
        CAMS_DISCARD_MORTALITY_STOCK = CAMS_DISCARD_MORTALITY_STOCK,
        OBS_REMOVE = OBS_REMOVE,
        em_tab = em_tab,
        stratvars = stratvars,
        fishdisp_exclude = fishdisp_exclude,
        allocated = allocated
      )

      outfile = file.path(save_dir, paste0('discard_est_', species_itis, '_gftrips_only', FY,'.fst'))

      fst::write_fst(x = emjoin, path = outfile)

      if (.Platform$OS.type == "unix") system(paste("chmod 770 ", outfile))

      t2 = Sys.time()

      logr::log_print(paste('RUNTIME: ', round(difftime(t2, t1, units = "mins"),2), ' MINUTES',  sep = ''))

    }
  }, finally = {
    parallel::stopCluster(cl)
    if (exists("unregister", mode = "function")) unregister() else foreach::registerDoSEQ()
  })

  if(gf_trips_only == F){

    # remove old objects so there is no chance of interference..

    rm(list = ls()[grepl(x = ls(), 'ddat*')])
    rm(list = ls()[grepl(x = ls(), 'bdat*')])
    rm(list = ls()[grepl(x = ls(), 'd_f*')])
    rm(list = ls()[grepl(x = ls(), 'b_f*')])
    rm(list = ls()[grepl(x = ls(), 'dest*')])
    rm(list = ls()[grepl(x = ls(), 'trans*')])
    rm(list = ls()[grepl(x = ls(), 'strat*')])
    rm(list = ls()[grepl(x = ls(), 'mnk*')])
    rm(list = ls()[grepl(x = ls(), 'CAMS_GEAR*')])
    rm(list = ls()[grepl(x = ls(), 'BROAD*')])
    rm(list = ls()[grepl(x = ls(), 'STOCK_*')])


    ## ----loop through the non sector trips for each stock ----

    stratvars_nongf = c('FY'
                        , 'FY_TYPE'
                        , 'SPECIES_ESTIMATION_REGION'
                        ,'CAMS_GEAR_GROUP'
                        , 'MESH_CAT'
                        , 'TRIPCATEGORY'
                        , 'ACCESSAREA')

    ncores <- dplyr::case_when(
      config_run$load$type_run == "preprod" ~ min(length(unique(species$ITIS_TSN)), 3, parallel::detectCores() -1),
      TRUE ~ min(length(unique(species$ITIS_TSN)), 13, parallel::detectCores() -1)
    )

    cl2 <- makeCluster(ncores)
    registerDoParallel(cl2, cores = ncores)

    tryCatch({
      foreach(
        i = seq_along(species$ITIS_TSN),
        .export = c("pw", "database"),
        .noexport = "con",
        .packages = c("discaRd", "dplyr", "MAPS", "DBI", "ROracle", "apsdFuns", "keyring", "fst")
      ) %op% {

        if(!exists("pw")) {
          con_run <- configr::read.config(file = here::here("configRun.toml"))
          pw <- con_run$pw
        }

        options(keyring_file_lock_timeout = 100000)
        keyring::keyring_unlock(keyring = 'apsd', password = pw)
        con <- apsdFuns::roracle_login(key_name = 'apsd', key_service = database, schema = 'maps')
        on.exit(DBI::dbDisconnect(con), add = TRUE)

        t1 = Sys.time()

        logr::log_print(paste0('Running non-groundfish trips for ', species$ITIS_NAME[i], ' Fishing Year ', FY))

        species_itis = species$ITIS_TSN[i]

        # GEAR TABLE
        CAMS_GEAR_STRATA = ROracle::dbGetQuery(con, 'select * from CFG_GEARCODE_STRATA') |>
          dplyr::rename(GEARCODE = SECGEAR_MAPPED) |>
          dplyr::filter(ITIS_TSN == species_itis) |>
          dplyr::select(-NESPP3, -ITIS_TSN)

        # Stat areas table
        STOCK_AREAS = ROracle::dbGetQuery(con, 'select * from CFG_STATAREA_STOCK') |>
          dplyr::filter(ITIS_TSN == species_itis) |>
          group_by(SPECIES_ESTIMATION_REGION, ITIS_TSN) |>
          distinct(AREA) |>
          mutate(AREA = as.character(AREA)
                 , SPECIES_ESTIMATION_REGION = SPECIES_ESTIMATION_REGION) |>
          ungroup()

        # Mortality table
        CAMS_DISCARD_MORTALITY_STOCK = ROracle::dbGetQuery(con, "select * from CFG_DISCARD_MORTALITY_STOCK") |>
          mutate(GEARCODE = CAMS_GEAR_GROUP
                 , CAMS_GEAR_GROUP = as.character(CAMS_GEAR_GROUP)) |>
          dplyr::filter(ITIS_TSN == species_itis) |>
          dplyr::select(-ITIS_TSN)

        # Observer codes to be removed
        OBS_REMOVE = ROracle::dbGetQuery(con, "select * from CFG_OBSERVER_CODES") |>
          dplyr::filter(ITIS_TSN == species_itis) |>
          distinct(OBS_CODES)

        joined_table <- run_discard_nongf_species(
          species_itis = species_itis,
          species_name = species$ITIS_NAME[i],
          FY = FY,
          FY_TYPE = FY_TYPE,
          non_gf_dat = non_gf_dat,
          CAMS_GEAR_STRATA = CAMS_GEAR_STRATA,
          STOCK_AREAS = STOCK_AREAS,
          CAMS_DISCARD_MORTALITY_STOCK = CAMS_DISCARD_MORTALITY_STOCK,
          OBS_REMOVE = OBS_REMOVE,
          stratvars_nongf = stratvars_nongf,
          fishdisp_exclude = fishdisp_exclude
        )

        outfile = file.path(save_dir, paste0('discard_est_', species_itis, '_non_gftrips', FY,'.fst'))

        fst::write_fst(x = joined_table, path = outfile)

        if (.Platform$OS.type == "unix") system(paste("chmod 770 ", outfile))

        t2 = Sys.time()

        logr::log_print(paste('RUNTIME: ', round(difftime(t2, t1, units = "mins"),2), ' MINUTES',  sep = ''))

      }
    }, finally = {
      parallel::stopCluster(cl2)
      if (exists("unregister", mode = "function")) unregister() else foreach::registerDoSEQ()
    })

    ## ----estimate discards on scallop trips for each subACL stock using subroutine ----

    # do only the yellowtail and windowpane for scallop trips

    scal_gf_species = species |>
      dplyr::filter(ITIS_TSN %in% c('172909', '172746'))

    con <- apsdFuns::roracle_login(key_name = 'apsd', key_service = database, schema = 'maps')
    on.exit(DBI::dbDisconnect(con), add = TRUE)

    for(i in seq_along(scal_gf_species$ITIS_TSN)){

      scallop_subroutine(FY = FY
                         , con = con
                         , scal_gf_species = scal_gf_species[i, ]
                         , non_gf_dat = non_gf_dat
                         , scal_trip_dir = file.path(save_dir, "scallop_groundfish")
      )
    }

    ## ----substitute scallop trips into non-gf trips ----

    for(i in seq_along(scal_gf_species$ITIS_TSN)){
      start_time = Sys.time()

      GF_YEAR_EVAL = FY  # change variable name to avoid self selection..

      logr::log_print(paste0('Adding scallop trip estimates of: ',  scal_gf_species$ITIS_NAME[i], ' for Groundfish Year ', GF_YEAR_EVAL))

      sp_itis = scal_gf_species$ITIS_TSN[i]

      # get only the non-gf trips for each species and fishing year
      gf_files = list.files(save_dir, pattern = paste0('discard_est_', sp_itis), full.names = T)
      gf_files = gf_files[grep(GF_YEAR_EVAL, gf_files)]
      gf_files = gf_files[grep('non_gf', gf_files)]

      # get list all scallop trips bridging fishing years
      scal_files = list.files(file.path(save_dir, "scallop_groundfish"), pattern = paste0('discard_est_', sp_itis, '_scal_trips_SCAL'), full.names = T)

      # read in files
      res_scal = lapply(as.list(scal_files), function(x) fst::read_fst(x))
      res_gf = lapply(as.list(gf_files), function(x) fst::read_fst(x))
      assign(paste0('outlist_df_scal'),  do.call(dplyr::bind_rows, res_scal))
      assign(paste0('outlist_df_',sp_itis,'_',GF_YEAR_EVAL),  do.call(rbind, res_gf))

      t1  = get(paste0('outlist_df_',sp_itis,'_',GF_YEAR_EVAL))

      t2 = get(paste0('outlist_df_scal'))	|>
        dplyr::filter(GF_YEAR == GF_YEAR_EVAL)

      #### Replace indexing with rbind (7/27/23) -----
      #### NA handling was dropping any trip with no activity code!! need to keep those.. ----

      # drop an CAMS Subtrip in scallop run
      t1 = t1 |>
        dplyr::anti_join(
          t2 |> dplyr::select(CAMSID, SUBTRIP) |> dplyr::distinct(),
          by = c("CAMSID", "SUBTRIP")
        )

      # and now replace
      t3 = t1 |>
        bind_rows(t2)

      # force remove duplicates
      t3 <- t3 |>
        dplyr::distinct()

      # --- Overwrite the original non-gf with the new version including scallop replacement ----
      write_fst(x = t3, path = gf_files)

      if (.Platform$OS.type == "unix") system(paste("chmod 770 ", gf_files))

      end_time = Sys.time()

      logr::log_print(paste('Scallop subsitution took: ', round(difftime(end_time, start_time, units = "mins"),2), ' MINUTES',  sep = ''))

    }

  }
  if (.Platform$OS.type == "unix") system(paste("chmod 770 -R", save_dir))

}

# Internal shared groundfish-trips estimation helper
run_discard_gf_species <- function(species_itis,
                                   species_name,
                                   FY,
                                   FY_TYPE,
                                   gf_dat,
                                   CAMS_GEAR_STRATA,
                                   STOCK_AREAS,
                                   CAMS_DISCARD_MORTALITY_STOCK,
                                   OBS_REMOVE,
                                   em_tab,
                                   stratvars,
                                   fishdisp_exclude,
                                   allocated = !(species_itis %in% c(172933, 630979, 171341, 172746))) {

  gf_dat <- gf_dat |>
    dplyr::mutate(OBS_DISCARD = dplyr::case_when(SPECIES_ITIS == species_itis ~ DISCARD_PRORATE,
                                                 TRUE ~ 0))

  STOCK_AREAS <- STOCK_AREAS |>
    dplyr::mutate(SPECIES_ESTIMATION_REGION = str_replace(SPECIES_ESTIMATION_REGION, '_', '-')) |>
    dplyr::mutate(SPECIES_ESTIMATION_REGION = str_replace(SPECIES_ESTIMATION_REGION, '_', '-'))

  CAMS_DISCARD_MORTALITY_STOCK <- CAMS_DISCARD_MORTALITY_STOCK |>
    dplyr::mutate(SPECIES_ESTIMATION_REGION = str_replace(SPECIES_ESTIMATION_REGION, '_', '-'))

  ddat_focal <- gf_dat |>
    dplyr::filter(GF_YEAR == FY) |>
    dplyr::filter(AREA %in% STOCK_AREAS$AREA) |>
    dplyr::mutate(FY_TYPE = FY_TYPE, FY = FY, LIVE_POUNDS = SUBTRIP_KALL, SEADAYS = 0) |>
    dplyr::left_join(y = STOCK_AREAS, by = 'AREA') |>
    dplyr::left_join(y = CAMS_GEAR_STRATA, by = 'GEARCODE') |>
    dplyr::left_join(y = CAMS_DISCARD_MORTALITY_STOCK, by = c('SPECIES_ESTIMATION_REGION', 'CAMS_GEAR_GROUP')) |>
    dplyr::select(-GEARCODE.y, -COMMON_NAME.y, -NESPP3.y) |>
    dplyr::rename(GEARCODE = 'GEARCODE.x', COMMON_NAME = COMMON_NAME.x, NESPP3 = NESPP3.x) |>
    dplyr::rename(dplyr::any_of(c(DOCID = "DOCID.x"))) |>
    dplyr::relocate('COMMON_NAME', 'SPECIES_ITIS', 'NESPP3', 'SPECIES_ESTIMATION_REGION', 'CAMS_GEAR_GROUP', 'DISC_MORT_RATIO') |>
    discaRd::assign_strata(stratvars = stratvars)

  ddat_prev <- gf_dat |>
    dplyr::filter(GF_YEAR == FY - 1) |>
    dplyr::filter(AREA %in% STOCK_AREAS$AREA) |>
    dplyr::mutate(FY_TYPE = FY_TYPE, FY = FY, LIVE_POUNDS = SUBTRIP_KALL, SEADAYS = 0) |>
    dplyr::left_join(y = STOCK_AREAS, by = 'AREA') |>
    dplyr::left_join(y = CAMS_GEAR_STRATA, by = 'GEARCODE') |>
    dplyr::left_join(y = CAMS_DISCARD_MORTALITY_STOCK, by = c('SPECIES_ESTIMATION_REGION', 'CAMS_GEAR_GROUP')) |>
    dplyr::select(-GEARCODE.y, -COMMON_NAME.y, -NESPP3.y) |>
    dplyr::rename(GEARCODE = 'GEARCODE.x', COMMON_NAME = COMMON_NAME.x, NESPP3 = NESPP3.x) |>
    dplyr::rename(dplyr::any_of(c(DOCID = "DOCID.x"))) |>
    dplyr::relocate('COMMON_NAME', 'SPECIES_ITIS', 'NESPP3', 'SPECIES_ESTIMATION_REGION', 'CAMS_GEAR_GROUP', 'DISC_MORT_RATIO') |>
    discaRd::assign_strata(stratvars = stratvars)

  ddat_focal_gf <- summarise_single_discard_row(data = ddat_focal, itis_tsn = species_itis) |>
    dplyr::union_all(ddat_focal |> dplyr::filter(is.na(LINK1)))

  bdat_gf <- ddat_focal |>
    dplyr::filter(!is.na(LINK1)) |>
    dplyr::filter(FISHDISP %!in% fishdisp_exclude) |>
    dplyr::filter(LINK3_OBS == 1) |>
    dplyr::filter(substr(LINK1, 1, 3) %!in% OBS_REMOVE$OBS_CODES) |>
    dplyr::filter(EM != 'MREM' | is.na(EM)) |>
    dplyr::mutate(DISCARD_PRORATE = DISCARD, OBS_AREA = AREA, OBS_HAUL_KALL_TRIP = OBS_KALL, PRORATE = 1)

  ddat_prev_gf <- summarise_single_discard_row(data = ddat_prev, itis_tsn = species_itis)

  bdat_prev_gf <- ddat_prev |>
    dplyr::filter(!is.na(LINK1)) |>
    dplyr::filter(FISHDISP %!in% fishdisp_exclude) |>
    dplyr::filter(LINK3_OBS == 1) |>
    dplyr::filter(substr(LINK1, 1, 3) %!in% OBS_REMOVE$OBS_CODES) |>
    dplyr::filter(EM != 'MREM' | is.na(EM)) |>
    dplyr::mutate(DISCARD_PRORATE = DISCARD, OBS_AREA = AREA, OBS_HAUL_KALL_TRIP = OBS_KALL, PRORATE = 1)

  d_prev <- run_discard(bdat = bdat_prev_gf, ddat = ddat_prev_gf, c_o_tab = ddat_prev,
                        species_itis = species_itis, stratvars = stratvars, aidx = seq_along(stratvars))
  d_focal <- run_discard(bdat = bdat_gf, ddat = ddat_focal_gf, c_o_tab = ddat_focal,
                         species_itis = species_itis, stratvars = stratvars, aidx = seq_along(stratvars))

  dest_strata_p <- d_prev$allest$C |>
    dplyr::mutate(orate = round(n / N, 2), drate = RE_mean, KALL = K, disc_est = round(D), CV = round(RE_rse, 2)) |>
    dplyr::select(STRATA, N, n, orate, drate, KALL, disc_est, CV)

  dest_strata_f <- d_focal$allest$C |>
    dplyr::mutate(orate = round(n / N, 2), drate = RE_mean, KALL = K, disc_est = round(D), CV = round(RE_rse, 2)) |>
    dplyr::select(STRATA, N, n, orate, drate, KALL, disc_est, CV)

  trans_rate_df <- dest_strata_f |>
    dplyr::left_join(dest_strata_p, by = 'STRATA') |>
    dplyr::mutate(
      n_obs_trips_f = n.x,
      n_obs_trips_p = dplyr::coalesce(n.y, 0),
      in_season_rate = drate.x,
      previous_season_rate = drate.y,
      trans_rate = get_trans_rate(l_observed_trips = n_obs_trips_f, l_assumed_rate = previous_season_rate, l_inseason_rate = in_season_rate)
    ) |>
    dplyr::select(STRATA, n_obs_trips_f, n_obs_trips_p, in_season_rate, previous_season_rate, trans_rate, CV_f = CV.x) |>
    dplyr::mutate(final_rate = dplyr::case_when((in_season_rate != trans_rate & !is.na(trans_rate)) ~ trans_rate))

  trans_rate_df$final_rate <- dplyr::coalesce(trans_rate_df$final_rate, trans_rate_df$in_season_rate)

  full_strata_table <- trans_rate_df |>
    dplyr::right_join(y = ddat_focal_gf, by = 'STRATA') |>
    dplyr::as_tibble() |>
    dplyr::mutate(SPECIES_ITIS_EVAL = species_itis, COMNAME_EVAL = species_name, FISHING_YEAR = FY, FY_TYPE = FY_TYPE) |>
    dplyr::rename(FULL_STRATA = STRATA)

  if (nrow(full_strata_table) !=
      full_strata_table |> dplyr::select(CAMSID, SUBTRIP, ITIS_TSN, LINK1) |> dplyr::distinct() |> nrow()) {
    warning("Duplicate rows in GF full_strata_table")
  }

  stratvars_assumed <- c("FY", "FY_TYPE", "SPECIES_ESTIMATION_REGION", "CAMS_GEAR_GROUP", "MESH_CAT", "SECTOR_TYPE")

  d_prev_pass2 <- run_discard(bdat = bdat_prev_gf, ddat = ddat_prev_gf, c_o_tab = ddat_prev,
                              species_itis = species_itis, stratvars = stratvars_assumed, aidx = c(1))
  d_focal_pass2 <- run_discard(bdat = bdat_gf, ddat = ddat_focal_gf, c_o_tab = ddat_focal,
                               species_itis = species_itis, stratvars = stratvars_assumed, aidx = c(1))

  dest_strata_p_pass2 <- d_prev_pass2$allest$C |>
    dplyr::mutate(orate = round(n / N, 2), drate = RE_mean, KALL = K, disc_est = round(D), CV = round(RE_rse, 2)) |>
    dplyr::select(STRATA, N, n, orate, drate, KALL, disc_est, CV)

  dest_strata_f_pass2 <- d_focal_pass2$allest$C |>
    dplyr::mutate(orate = round(n / N, 2), drate = RE_mean, KALL = K, disc_est = round(D), CV = round(RE_rse, 2)) |>
    dplyr::select(STRATA, N, n, orate, drate, KALL, disc_est, CV)

  trans_rate_df_pass2 <- dest_strata_f_pass2 |>
    dplyr::left_join(dest_strata_p_pass2, by = 'STRATA') |>
    dplyr::mutate(
      n_obs_trips_f = n.x,
      n_obs_trips_p = dplyr::coalesce(n.y, 0),
      in_season_rate = drate.x,
      previous_season_rate = drate.y,
      trans_rate = get_trans_rate(l_observed_trips = n_obs_trips_f, l_assumed_rate = previous_season_rate, l_inseason_rate = in_season_rate)
    ) |>
    dplyr::select(STRATA, n_obs_trips_f, n_obs_trips_p, in_season_rate, previous_season_rate, trans_rate, CV_f = CV.x) |>
    dplyr::mutate(final_rate = dplyr::case_when((in_season_rate != trans_rate & !is.na(trans_rate)) ~ trans_rate))

  trans_rate_df_pass2$final_rate <- dplyr::coalesce(trans_rate_df_pass2$final_rate, trans_rate_df_pass2$in_season_rate)

  stock_only <- run_discard(bdat = bdat_gf, ddat_focal = ddat_focal_gf, c_o_tab = ddat_focal,
                            species_itis = species_itis, stratvars = stratvars[1:3])

  BROAD_STOCK_RATE_TABLE <- stock_only$allest$C |>
    dplyr::select(STRATA, N, n, RE_mean, RE_rse) |>
    dplyr::mutate(
      FY = as.numeric(sub("_.*", "", STRATA)),
      FY_TYPE = FY_TYPE,
      SPECIES_ESTIMATION_REGION = gsub("^([^_]+)_", "", STRATA) |>
        gsub(pattern = "^([^_]+)_", replacement = "") |>
        sub(pattern = "_.*", replacement = ""),
      CAMS_GEAR_GROUP = gsub("^([^_]+)_", "", STRATA) |>
        gsub(pattern = "^([^_]+)_", replacement = "") |>
        gsub(pattern = "^([^_]+)_", replacement = ""),
      CV_b = round(RE_rse, 2)
    ) |>
    dplyr::rename(BROAD_STOCK_RATE = RE_mean, n_B = n, N_B = N) |>
    dplyr::select(FY, FY_TYPE, SPECIES_ESTIMATION_REGION, BROAD_STOCK_RATE, CV_b, n_B, N_B)

  names(trans_rate_df_pass2) <- paste0(names(trans_rate_df_pass2), '_a')

  joined_table <- discaRd::assign_strata(full_strata_table, stratvars_assumed) |>
    dplyr::select(-dplyr::any_of("STRATA_ASSUMED")) |>
    dplyr::rename(STRATA_ASSUMED = STRATA) |>
    dplyr::left_join(y = trans_rate_df_pass2, by = c('STRATA_ASSUMED' = 'STRATA_a')) |>
    dplyr::left_join(y = BROAD_STOCK_RATE_TABLE, by = c('FY', 'FY_TYPE', 'SPECIES_ESTIMATION_REGION')) |>
    dplyr::mutate(COAL_RATE = dplyr::case_when(
      n_obs_trips_f >= 5 ~ final_rate,
      n_obs_trips_f < 5 & n_obs_trips_p >= 5 ~ final_rate,
      n_obs_trips_f < 5 & n_obs_trips_p < 5 & n_obs_trips_f_a >= 5 ~ trans_rate_a,
      n_obs_trips_f < 5 & n_obs_trips_p < 5 & n_obs_trips_f_a < 5 & n_obs_trips_p_a >= 5 ~ trans_rate_a
    )) |>
    dplyr::mutate(COAL_RATE = dplyr::coalesce(COAL_RATE, BROAD_STOCK_RATE)) |>
    dplyr::mutate(SPECIES_ITIS_EVAL = species_itis, COMNAME_EVAL = species_name, FISHING_YEAR = FY, FY_TYPE = FY_TYPE)

  joined_table <- discaRd::assign_discard_source(joined_table, GF = 1) |>
    dplyr::ungroup() |>
    as.data.frame() |>
    dplyr::mutate(CV = dplyr::case_when(
      DISCARD_SOURCE == 'O' ~ 0.0,
      DISCARD_SOURCE == 'I' ~ as.numeric(CV_f),
      DISCARD_SOURCE == 'T' ~ as.numeric(CV_f),
      DISCARD_SOURCE == 'A' ~ as.numeric(CV_f_a),
      DISCARD_SOURCE == 'B' ~ as.numeric(CV_b),
      TRUE ~ NA_real_
    )) |>
    as.data.frame()

  strata_f <- paste(stratvars, collapse = ';')
  strata_a <- paste(stratvars_assumed, collapse = ';')
  strata_b <- paste(stratvars[1:3], collapse = ';')

  joined_table <- joined_table |>
    dplyr::mutate(STRATA_USED = dplyr::case_when(
      DISCARD_SOURCE == 'O' & LINK3_OBS == 1 ~ '',
      DISCARD_SOURCE == 'O' & LINK3_OBS == 0 ~ strata_f,
      DISCARD_SOURCE == 'I' ~ strata_f,
      DISCARD_SOURCE == 'T' ~ strata_f,
      DISCARD_SOURCE == 'A' ~ strata_a,
      DISCARD_SOURCE == 'B' ~ strata_b,
      TRUE ~ NA_character_
    )) |>
    dplyr::mutate(DISC_MORT_RATIO = dplyr::coalesce(DISC_MORT_RATIO, 1)) |>
    dplyr::mutate(DISCARD = ifelse(DISCARD_SOURCE == 'O', DISC_MORT_RATIO * OBS_DISCARD, DISC_MORT_RATIO * COAL_RATE * LIVE_POUNDS)) |>
    add_nobs() |>
    make_strata_desc() |>
    get_covrow() |>
    dplyr::mutate(covrow = dplyr::case_when(DISCARD_SOURCE == 'N' ~ NA_real_, TRUE ~ covrow))

  emjoin <- joined_table |>
    dplyr::left_join(em_tab, by = c('VTRSERNO', 'SPECIES_ITIS_EVAL')) |>
    dplyr::mutate(
      DISCARD = dplyr::case_when(
        is.na(NMFS_DISCARD_SOURCE) ~ DISCARD,
        DISCARD_SOURCE == 'O' ~ DISCARD,
        !is.na(NMFS_DISCARD_SOURCE) & DISCARD_SOURCE != 'O' ~ NMFS_DISCARD * DISC_MORT_RATIO
      ),
      DISCARD_SOURCE = dplyr::case_when(
        is.na(NMFS_DISCARD_SOURCE) ~ DISCARD_SOURCE,
        DISCARD_SOURCE == 'O' ~ DISCARD_SOURCE,
        !is.na(NMFS_DISCARD_SOURCE) & DISCARD_SOURCE != 'O' ~ NMFS_DISCARD_SOURCE
      )
    ) |>
    dplyr::select(dplyr::all_of(names(joined_table)))

  if (isTRUE(allocated)) {
    mrem_idx <- emjoin$EM == 'MREM' & emjoin$DISCARD_SOURCE != 'O'
    emjoin$STRATA_USED[mrem_idx] <- 'RULE BASED'
    emjoin$DISCARD_SOURCE[mrem_idx] <- 'R'
    emjoin$COAL_RATE[mrem_idx] <- 0
    emjoin$DISCARD[mrem_idx] <- 0
    emjoin$CV[mrem_idx] <- NA
    emjoin$covrow[mrem_idx] <- NA
  }

  emjoin |>
    dplyr::distinct() |>
    dplyr::mutate(
      DISCARD_SOURCE = dplyr::case_when(ESTIMATE_DISCARDS == 0 & DISCARD_SOURCE != 'O' ~ 'N', TRUE ~ DISCARD_SOURCE),
      DISCARD = dplyr::case_when(ESTIMATE_DISCARDS == 0 & DISCARD_SOURCE != 'O' ~ 0.0, TRUE ~ DISCARD),
      CV = dplyr::case_when(ESTIMATE_DISCARDS == 0 & DISCARD_SOURCE != 'O' ~ NA_real_, TRUE ~ CV),
      covrow = dplyr::case_when(ESTIMATE_DISCARDS == 0 & DISCARD_SOURCE != 'O' ~ NA_real_, TRUE ~ covrow)
    ) |>
    dplyr::mutate(
      SPECIES_ESTIMATION_REGION = str_replace(SPECIES_ESTIMATION_REGION, '-', '_'),
      SPECIES_ESTIMATION_REGION = str_replace(SPECIES_ESTIMATION_REGION, '-', '_'),
      STRATA_USED_DESC = str_replace(STRATA_USED_DESC, '-', '_'),
      STRATA_USED = str_replace(STRATA_USED, '-', '_'),
      STRATA_USED_DESC = str_replace(STRATA_USED_DESC, '-', '_'),
      STRATA_ASSUMED = str_replace(STRATA_ASSUMED, '-', '_'),
      FULL_STRATA = str_replace(FULL_STRATA, '-', '_')
    )
}

# Internal shared non-groundfish-trips estimation helper
run_discard_nongf_species <- function(species_itis,
                                      species_name,
                                      FY,
                                      FY_TYPE,
                                      non_gf_dat,
                                      CAMS_GEAR_STRATA,
                                      STOCK_AREAS,
                                      CAMS_DISCARD_MORTALITY_STOCK,
                                      OBS_REMOVE,
                                      stratvars_nongf,
                                      fishdisp_exclude) {

  non_gf_dat <- non_gf_dat |>
    dplyr::mutate(OBS_DISCARD = dplyr::case_when(SPECIES_ITIS == species_itis ~ DISCARD_PRORATE,
                                                 TRUE ~ 0))

  STOCK_AREAS <- STOCK_AREAS |>
    dplyr::mutate(SPECIES_ESTIMATION_REGION = str_replace(SPECIES_ESTIMATION_REGION, '_', '-')) |>
    dplyr::mutate(SPECIES_ESTIMATION_REGION = str_replace(SPECIES_ESTIMATION_REGION, '_', '-'))

  CAMS_DISCARD_MORTALITY_STOCK <- CAMS_DISCARD_MORTALITY_STOCK |>
    dplyr::mutate(SPECIES_ESTIMATION_REGION = str_replace(SPECIES_ESTIMATION_REGION, '_', '-'))

  ddat_focal <- non_gf_dat |>
    dplyr::filter(GF_YEAR == FY) |>
    dplyr::filter(AREA %in% STOCK_AREAS$AREA) |>
    dplyr::mutate(FY_TYPE = FY_TYPE, FY = FY, LIVE_POUNDS = SUBTRIP_KALL, SEADAYS = 0) |>
    dplyr::left_join(y = STOCK_AREAS, by = 'AREA') |>
    dplyr::left_join(y = CAMS_GEAR_STRATA, by = 'GEARCODE') |>
    dplyr::left_join(y = CAMS_DISCARD_MORTALITY_STOCK, by = c('SPECIES_ESTIMATION_REGION', 'CAMS_GEAR_GROUP')) |>
    dplyr::select(-GEARCODE.y, -COMMON_NAME.y, -NESPP3.y) |>
    dplyr::rename(GEARCODE = 'GEARCODE.x', COMMON_NAME = COMMON_NAME.x, NESPP3 = NESPP3.x) |>
    dplyr::relocate('COMMON_NAME', 'SPECIES_ITIS', 'NESPP3', 'SPECIES_ESTIMATION_REGION', 'CAMS_GEAR_GROUP', 'DISC_MORT_RATIO') |>
    discaRd::assign_strata(stratvars = stratvars_nongf)

  ddat_prev <- non_gf_dat |>
    dplyr::filter(GF_YEAR == FY - 1) |>
    dplyr::filter(AREA %in% STOCK_AREAS$AREA) |>
    dplyr::mutate(FY_TYPE = FY_TYPE, FY = FY, LIVE_POUNDS = SUBTRIP_KALL, SEADAYS = 0) |>
    dplyr::left_join(y = STOCK_AREAS, by = 'AREA') |>
    dplyr::left_join(y = CAMS_GEAR_STRATA, by = 'GEARCODE') |>
    dplyr::left_join(y = CAMS_DISCARD_MORTALITY_STOCK, by = c('SPECIES_ESTIMATION_REGION', 'CAMS_GEAR_GROUP')) |>
    dplyr::select(-GEARCODE.y, -COMMON_NAME.y, -NESPP3.y) |>
    dplyr::rename(GEARCODE = 'GEARCODE.x', COMMON_NAME = COMMON_NAME.x, NESPP3 = NESPP3.x) |>
    dplyr::relocate('COMMON_NAME', 'SPECIES_ITIS', 'NESPP3', 'SPECIES_ESTIMATION_REGION', 'CAMS_GEAR_GROUP', 'DISC_MORT_RATIO') |>
    discaRd::assign_strata(stratvars = stratvars_nongf)

  ddat_focal_non_gf <- summarise_single_discard_row(data = ddat_focal, itis_tsn = species_itis) |>
    dplyr::union_all(ddat_focal |> dplyr::filter(is.na(LINK1)))

  bdat_non_gf <- ddat_focal |>
    dplyr::filter(!is.na(LINK1)) |>
    dplyr::filter(FISHDISP %!in% fishdisp_exclude) |>
    dplyr::filter(LINK3_OBS == 1) |>
    dplyr::filter(substr(LINK1, 1, 3) %!in% OBS_REMOVE$OBS_CODES) |>
    dplyr::filter(EM != 'MREM' | is.na(EM)) |>
    dplyr::mutate(DISCARD_PRORATE = DISCARD, OBS_AREA = AREA, OBS_HAUL_KALL_TRIP = OBS_KALL, PRORATE = 1)

  ddat_prev_non_gf <- summarise_single_discard_row(data = ddat_prev, itis_tsn = species_itis) |>
    dplyr::union_all(ddat_prev |> dplyr::filter(is.na(LINK1)))

  bdat_prev_non_gf <- ddat_prev |>
    dplyr::filter(!is.na(LINK1)) |>
    dplyr::filter(FISHDISP %!in% fishdisp_exclude) |>
    dplyr::filter(LINK3_OBS == 1) |>
    dplyr::filter(substr(LINK1, 1, 3) %!in% OBS_REMOVE$OBS_CODES) |>
    dplyr::filter(EM != 'MREM' | is.na(EM)) |>
    dplyr::mutate(DISCARD_PRORATE = DISCARD, OBS_AREA = AREA, OBS_HAUL_KALL_TRIP = OBS_KALL, PRORATE = 1)

  d_prev <- run_discard(bdat = bdat_prev_non_gf, ddat = ddat_prev_non_gf, c_o_tab = ddat_prev,
                        species_itis = species_itis, stratvars = stratvars_nongf, aidx = c(1:2))
  d_focal <- run_discard(bdat = bdat_non_gf, ddat = ddat_focal_non_gf, c_o_tab = ddat_focal,
                         species_itis = species_itis, stratvars = stratvars_nongf, aidx = c(1:2))

  dest_strata_p <- d_prev$allest$C |>
    dplyr::mutate(orate = round(n / N, 2), drate = RE_mean, KALL = K, disc_est = round(D), CV = round(RE_rse, 2)) |>
    dplyr::select(STRATA, N, n, orate, drate, KALL, disc_est, CV)

  dest_strata_f <- d_focal$allest$C |>
    dplyr::mutate(orate = round(n / N, 2), drate = RE_mean, KALL = K, disc_est = round(D), CV = round(RE_rse, 2)) |>
    dplyr::select(STRATA, N, n, orate, drate, KALL, disc_est, CV)

  trans_rate_df <- dest_strata_f |>
    dplyr::left_join(dest_strata_p, by = 'STRATA') |>
    dplyr::mutate(
      n_obs_trips_f = n.x,
      n_obs_trips_p = dplyr::coalesce(n.y, 0),
      in_season_rate = drate.x,
      previous_season_rate = drate.y,
      trans_rate = get_trans_rate(l_observed_trips = n_obs_trips_f, l_assumed_rate = previous_season_rate, l_inseason_rate = in_season_rate)
    ) |>
    dplyr::select(STRATA, n_obs_trips_f, n_obs_trips_p, in_season_rate, previous_season_rate, trans_rate, CV_f = CV.x) |>
    dplyr::mutate(final_rate = dplyr::case_when((in_season_rate != trans_rate & !is.na(trans_rate)) ~ trans_rate))

  trans_rate_df$final_rate <- dplyr::coalesce(trans_rate_df$final_rate, trans_rate_df$in_season_rate)

  full_strata_table <- trans_rate_df |>
    dplyr::right_join(y = ddat_focal_non_gf, by = 'STRATA') |>
    dplyr::as_tibble() |>
    dplyr::mutate(SPECIES_ITIS_EVAL = species_itis, COMNAME_EVAL = species_name, FISHING_YEAR = FY, FY_TYPE = FY_TYPE) |>
    dplyr::rename(FULL_STRATA = STRATA)

  stratvars_assumed <- c("FY", "FY_TYPE", "SPECIES_ESTIMATION_REGION", "CAMS_GEAR_GROUP", "MESH_CAT")

  d_prev_pass2 <- run_discard(bdat = bdat_prev_non_gf, ddat = ddat_prev_non_gf, c_o_tab = ddat_prev,
                              species_itis = species_itis, stratvars = stratvars_assumed, aidx = c(1))
  d_focal_pass2 <- run_discard(bdat = bdat_non_gf, ddat = ddat_focal_non_gf, c_o_tab = ddat_focal,
                               species_itis = species_itis, stratvars = stratvars_assumed, aidx = c(1))

  dest_strata_p_pass2 <- d_prev_pass2$allest$C |>
    dplyr::mutate(orate = round(n / N, 2), drate = RE_mean, KALL = K, disc_est = round(D), CV = round(RE_rse, 2)) |>
    dplyr::select(STRATA, N, n, orate, drate, KALL, disc_est, CV)

  dest_strata_f_pass2 <- d_focal_pass2$allest$C |>
    dplyr::mutate(orate = round(n / N, 2), drate = RE_mean, KALL = K, disc_est = round(D), CV = round(RE_rse, 2)) |>
    dplyr::select(STRATA, N, n, orate, drate, KALL, disc_est, CV)

  trans_rate_df_pass2 <- dest_strata_f_pass2 |>
    dplyr::left_join(dest_strata_p_pass2, by = 'STRATA') |>
    dplyr::mutate(
      n_obs_trips_f = n.x,
      n_obs_trips_p = dplyr::coalesce(n.y, 0),
      in_season_rate = drate.x,
      previous_season_rate = drate.y,
      trans_rate = get_trans_rate(l_observed_trips = n_obs_trips_f, l_assumed_rate = previous_season_rate, l_inseason_rate = in_season_rate)
    ) |>
    dplyr::select(STRATA, n_obs_trips_f, n_obs_trips_p, in_season_rate, previous_season_rate, trans_rate, CV_f = CV.x) |>
    dplyr::mutate(final_rate = dplyr::case_when((in_season_rate != trans_rate & !is.na(trans_rate)) ~ trans_rate))

  trans_rate_df_pass2$final_rate <- dplyr::coalesce(trans_rate_df_pass2$final_rate, trans_rate_df_pass2$in_season_rate)

  bdat_2yrs <- dplyr::bind_rows(bdat_prev_non_gf, bdat_non_gf)
  ddat_non_gf_2yr <- dplyr::bind_rows(ddat_prev_non_gf, ddat_focal_non_gf)
  ddat_2yr <- dplyr::bind_rows(ddat_prev, ddat_focal)

  gear_only <- run_discard(bdat = bdat_2yrs, ddat_focal = ddat_non_gf_2yr, c_o_tab = ddat_2yr,
                           species_itis = species_itis, stratvars = stratvars_nongf[1:4])

  BROAD_STOCK_RATE_TABLE <- gear_only$allest$C |>
    dplyr::select(STRATA, N, n, RE_mean, RE_rse) |>
    dplyr::mutate(
      FY = as.numeric(sub("_.*", "", STRATA)),
      FY_TYPE = FY_TYPE,
      SPECIES_ESTIMATION_REGION = gsub("^([^_]+)_", "", STRATA) |>
        gsub(pattern = "^([^_]+)_", replacement = "") |>
        sub(pattern = "_.*", replacement = ""),
      CAMS_GEAR_GROUP = gsub("^([^_]+)_", "", STRATA) |>
        gsub(pattern = "^([^_]+)_", replacement = "") |>
        gsub(pattern = "^([^_]+)_", replacement = ""),
      CV_b = round(RE_rse, 2)
    ) |>
    dplyr::rename(BROAD_STOCK_RATE = RE_mean, n_B = n, N_B = N) |>
    dplyr::select(FY, FY_TYPE, SPECIES_ESTIMATION_REGION, CAMS_GEAR_GROUP, BROAD_STOCK_RATE, CV_b, n_B, N_B)

  names(trans_rate_df_pass2) <- paste0(names(trans_rate_df_pass2), '_a')

  joined_table <- discaRd::assign_strata(full_strata_table, stratvars_assumed) |>
    dplyr::select(-dplyr::any_of("STRATA_ASSUMED")) |>
    dplyr::rename(STRATA_ASSUMED = STRATA) |>
    dplyr::left_join(y = trans_rate_df_pass2, by = c('STRATA_ASSUMED' = 'STRATA_a')) |>
    dplyr::left_join(y = BROAD_STOCK_RATE_TABLE, by = c('FY', 'FY_TYPE', 'SPECIES_ESTIMATION_REGION', 'CAMS_GEAR_GROUP')) |>
    dplyr::mutate(COAL_RATE = dplyr::case_when(
      n_obs_trips_f >= 5 ~ final_rate,
      n_obs_trips_f < 5 & n_obs_trips_p >= 5 ~ final_rate,
      n_obs_trips_f < 5 & n_obs_trips_p < 5 & n_obs_trips_f_a >= 5 ~ trans_rate_a,
      n_obs_trips_f < 5 & n_obs_trips_p < 5 & n_obs_trips_f_a < 5 & n_obs_trips_p_a >= 5 ~ trans_rate_a
    )) |>
    dplyr::mutate(COAL_RATE = dplyr::coalesce(COAL_RATE, BROAD_STOCK_RATE)) |>
    dplyr::mutate(SPECIES_ITIS_EVAL = species_itis, COMNAME_EVAL = species_name, FISHING_YEAR = FY, FY_TYPE = FY_TYPE)

  joined_table <- discaRd::assign_discard_source(joined_table, GF = 0) |>
    dplyr::mutate(CV = dplyr::case_when(
      DISCARD_SOURCE == 'O' ~ 0,
      DISCARD_SOURCE == 'I' ~ CV_f,
      DISCARD_SOURCE == 'T' ~ CV_f,
      DISCARD_SOURCE == 'GM' ~ CV_f_a,
      DISCARD_SOURCE == 'G' ~ CV_b
    ))

  stratvars_gear <- c("FY", "FY_TYPE", "SPECIES_ESTIMATION_REGION", "CAMS_GEAR_GROUP")
  strata_f <- paste(stratvars_nongf, collapse = ';')
  strata_a <- paste(stratvars_assumed, collapse = ';')
  strata_b <- paste(stratvars_gear, collapse = ';')

  joined_table |>
    dplyr::mutate(STRATA_USED = dplyr::case_when(
      DISCARD_SOURCE == 'O' & LINK3_OBS == 1 ~ '',
      DISCARD_SOURCE == 'O' & LINK3_OBS == 0 ~ strata_f,
      DISCARD_SOURCE == 'I' ~ strata_f,
      DISCARD_SOURCE == 'T' ~ strata_f,
      DISCARD_SOURCE == 'GM' ~ strata_a,
      DISCARD_SOURCE == 'G' ~ strata_b,
      TRUE ~ NA_character_
    )) |>
    dplyr::mutate(DISC_MORT_RATIO = dplyr::coalesce(DISC_MORT_RATIO, 1)) |>
    dplyr::mutate(DISCARD = ifelse(DISCARD_SOURCE == 'O', DISC_MORT_RATIO * OBS_DISCARD, DISC_MORT_RATIO * COAL_RATE * LIVE_POUNDS)) |>
    dplyr::distinct() |>
    dplyr::mutate(
      DISCARD_SOURCE = dplyr::case_when(ESTIMATE_DISCARDS == 0 & DISCARD_SOURCE != 'O' ~ 'N', TRUE ~ DISCARD_SOURCE),
      DISCARD = dplyr::case_when(ESTIMATE_DISCARDS == 0 & DISCARD_SOURCE != 'O' ~ 0.0, TRUE ~ DISCARD),
      CV = dplyr::case_when(ESTIMATE_DISCARDS == 0 & DISCARD_SOURCE != 'O' ~ NA_real_, TRUE ~ CV)
    ) |>
    add_nobs() |>
    make_strata_desc() |>
    get_covrow() |>
    dplyr::mutate(covrow = dplyr::case_when(DISCARD_SOURCE == 'N' ~ NA_real_, TRUE ~ covrow)) |>
    dplyr::mutate(
      SPECIES_ESTIMATION_REGION = str_replace(SPECIES_ESTIMATION_REGION, '-', '_'),
      SPECIES_ESTIMATION_REGION = str_replace(SPECIES_ESTIMATION_REGION, '-', '_'),
      STRATA_USED_DESC = str_replace(STRATA_USED_DESC, '-', '_'),
      STRATA_USED = str_replace(STRATA_USED, '-', '_'),
      STRATA_USED_DESC = str_replace(STRATA_USED_DESC, '-', '_'),
      STRATA_ASSUMED = str_replace(STRATA_ASSUMED, '-', '_'),
      FULL_STRATA = str_replace(FULL_STRATA, '-', '_')
    )
}
