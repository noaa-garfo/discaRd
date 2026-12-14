#' discard_groundfish_diagnostic: Calculate groundfish discards: Calculate discards for May groundfish fishing year
#'
#' Support tables in this version ar function variables. This allows them to be modified and run for diagnostic testing. This function can output a summary of discard information by strata, including number of trips used, variance, CV, discard amount, and KALL. It can also output a table, by subtrip, with all information. This table can be summarized afterward as well. If testing several scenarios, it is recommended to only output the summary rather than the full subtrip table as each output is 1-2GB.
#'
#' The original function pushed .fst files directly to the Wind server at GARFO. This version does not do that and only produces local results.
#' When running windowpane or yellowtail flounders, this function will save .fst files of scallop trips locally. These will be auto-saved in your working directory.
#'
#' @param con Oracle connection
#' @param species data frame of species for evaluation. Can be a dataframe of multiple species or single row (preferred for testing)
#' @param FY fishing year for evaluation
#' @param gf_dat Data frame of groundfish trips built from CAMS_OBS_CATCH and control script routine. sourced from CAMS_OBS_CATCH
#' @param non_gf_dat Data frame of non-groundfish trips built from CAMS_OBS_CATCH and control script routine. sourced from CAMS_OBS_CATCH
#' @param return_table logical, should a table (very large!) of trip level info be returned?
#' @param return_summary  logical, should a summary (very not large) be returned?
#' @param CAMS_GEAR_STRATA  support table sourced from Oracle
#' @param STOCK_AREAS support table sourced from Oracle
#' @param CAMS_DISCARD_MORTALITY_STOCK support table sourced from Oracle
#' @param OBS_REMOVE support table sourced from Oracle
#' @param test_schema schema used for the diagnostic. For NEFSC, this will be `CAMS_GARFO`. For GARFO, this could be `CAMS_GARFO` on DB01P but should be `MAPS` is using CAMSDB
#' @param em_tab optional pre-loaded EM delta table (used to avoid querying Oracle during offline tests)
#'
#' @return nothing currently, writes out to fst files (add oracle?)
#' @author Benjamin Galuardi
#' @export
#'
#' @examples
#' \dontrun{
#' # See package vignettes for diagnostic workflow examples
#' }
#'
discard_groundfish_diagnostic <- function(con = con_maps
                                          , test_schema = 'CAMS_GARFO'
                                          , species = species
                                          , FY = fy
                                          , gf_dat = gf_dat
                                          , non_gf_dat = non_gf_dat
                                          , return_table = T
                                          , return_summary = F
                                          , CAMS_GEAR_STRATA = CAMS_GEAR_STRATA
                                          , STOCK_AREAS = STOCK_AREAS
                                          , CAMS_DISCARD_MORTALITY_STOCK = CAMS_DISCARD_MORTALITY_STOCK
                                          , OBS_REMOVE = OBS_REMOVE
                                          , em_tab = NULL
                                          ) {

  FY_TYPE = species$RUN_ID[1]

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

  for(i in seq_along(species$ITIS_TSN)){

    t1 = Sys.time()

    logr::log_print(paste0('Running ', species$ITIS_NAME[i], ' for Fishing Year ', FY))

    species_itis = species$ITIS_TSN[i]
    allocated = ifelse(species_itis %in% c(172933, 630979, 171341, 172746), F, T)

    logr::log_print(paste0('Adding EM values for ', species$ITIS_NAME[i], ' Groundfish Trips ', FY))

    if (is.null(em_tab)) {
      em_tab = ROracle::dbGetQuery(conn = con, statement = paste0("
  			 select  ITIS_TSN as SPECIES_ITIS_EVAL
  			 , EM_COMPARISON
  			 , EM_DISCARD
  			 , DELTA_DISCARD
  			 , NMFS_DISCARD
  			 , NMFS_DISCARD_SOURCE
  			 , VTRSERNO
  			 from
  			 ", test_schema, ".CAMS_GF_EM_DELTA_VTR_DISCARD
  			 ")) |>
        as_tibble()
    }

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

    t2 = Sys.time()

    logr::log_print(paste('RUNTIME: ', round(difftime(t2, t1, units = "mins"),2), ' MINUTES',  sep = ''))

  }

  stratvars_nongf = c('FY'
                      , 'FY_TYPE'
                      , 'SPECIES_ESTIMATION_REGION'
                      , 'CAMS_GEAR_GROUP'
                      , 'MESH_CAT'
                      , 'TRIPCATEGORY'
                      , 'ACCESSAREA')

  for(i in seq_along(species$ITIS_TSN)){

    t1 = Sys.time()

    logr::log_print(paste0('Running non-groundfish trips for ', species$ITIS_NAME[i], ' Fishing Year ', FY))

    species_itis = species$ITIS_TSN[i]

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

    t2 = Sys.time()

    logr::log_print(paste('RUNTIME: ', round(difftime(t2, t1, units = "mins"),2), ' MINUTES',  sep = ''))

  }

  scal_gf_species = species |>
    dplyr::filter(ITIS_TSN %in% c('172909', '172746'))

  if(nrow(scal_gf_species) > 0){

    for(i in seq_along(scal_gf_species$ITIS_TSN)){

      save_dir = getwd()

      scallop_subroutine_diag(FY = FY
                              , con = con
                              , test_schema = test_schema
                              , scal_gf_species = scal_gf_species[i, ]
                              , non_gf_dat = non_gf_dat
                              , scal_trip_dir = file.path(save_dir, "scallop_groundfish")
      )
    }

    for(i in seq_along(scal_gf_species$ITIS_TSN)){
      start_time = Sys.time()

      GF_YEAR_EVAL = FY

      logr::log_print(paste0('Adding scallop trip estimates of: ',  scal_gf_species$ITIS_NAME[i], ' for Groundfish Year ', GF_YEAR_EVAL))

      sp_itis = scal_gf_species$ITIS_TSN[i]

      scal_files = list.files(file.path(save_dir, "scallop_groundfish"), pattern = paste0('discard_est_', sp_itis, '_scal_trips_SCAL'), full.names = T)

      res_scal = lapply(as.list(scal_files), function(x) fst::read_fst(x))

      t2 = do.call(dplyr::bind_rows, res_scal) |>
        dplyr::filter(GF_YEAR == GF_YEAR_EVAL)

      t1 = joined_table |>
        dplyr::anti_join(
          t2 |> dplyr::select(CAMSID, SUBTRIP) |> dplyr::distinct(),
          by = c("CAMSID", "SUBTRIP")
        )

      t3 = t1 |>
        bind_rows(t2) |>
        dplyr::distinct()

      end_time = Sys.time()

      logr::log_print(paste('Scallop subsitution took: ', round(difftime(end_time, start_time, units = "mins"),2), ' MINUTES',  sep = ''))

      joined_table = t3 |>
        mutate(SPECIES_ESTIMATION_REGION = str_replace(SPECIES_ESTIMATION_REGION, '-', '_')) |>
        mutate(SPECIES_ESTIMATION_REGION = str_replace(SPECIES_ESTIMATION_REGION, '-', '_')) |>
        mutate(STRATA_USED_DESC = str_replace(STRATA_USED_DESC, '-', '_')) |>
        mutate(STRATA_USED = str_replace(STRATA_USED, '-', '_')) |>
        mutate(STRATA_USED_DESC = str_replace(STRATA_USED_DESC, '-', '_')) |>
        mutate(STRATA_ASSUMED = str_replace(STRATA_ASSUMED, '-', '_')) |>
        mutate(FULL_STRATA = str_replace(FULL_STRATA, '-', '_'))

    }

  }

  joined_table = joined_table |>
    bind_rows(emjoin) |>
    mutate(DISCARD_SOURCE = case_when(ESTIMATE_DISCARDS == 0 & DISCARD_SOURCE != 'O' ~ 'N'
                                      ,TRUE ~ DISCARD_SOURCE)) |>
    mutate(DISCARD = case_when(ESTIMATE_DISCARDS == 0 & DISCARD_SOURCE != 'O' ~ 0.0
                               ,TRUE ~ DISCARD)) |>
    mutate(CV = case_when(ESTIMATE_DISCARDS == 0 & DISCARD_SOURCE != 'O' ~ NA_real_
                          ,TRUE ~ CV)) |>
    mutate(covrow = case_when(ESTIMATE_DISCARDS == 0 & DISCARD_SOURCE != 'O' ~ NA_real_
                              ,TRUE ~ covrow))

  dest_obj = joined_table |>
    group_by(FISHING_YEAR, GF_YEAR, SCAL_YEAR, GF, STRATA_USED, STRATA_USED_DESC, DISCARD_SOURCE, SPECIES_ESTIMATION_REGION, CAMS_GEAR_GROUP, MESH_CAT, TRIPCATEGORY, ACCESSAREA, FED_OR_STATE) |>
    dplyr::summarise(rate = max(COAL_RATE, na.rm = T)
                     , n_obs = max(n_USED)
                     , n_unobs = max(N_USED)
                     , n_total = n_distinct(CAMSID, SUBTRIP)
                     , KALL = round(sum(LIVE_POUNDS, na.rm = T))
                     , D = round(sum(DISCARD, na.rm = T), 2)
                     , CV = max(CV, na.rm = T)
    )

  if(return_table == T & return_summary == F){return(joined_table)}
  if (return_table == F & return_summary == T) {return(dest_obj)}
  if (return_table == T & return_summary == T) {return(list(trips_discard = joined_table, discard_summary = dest_obj))}
  if(return_table == F & return_summary == F) {(print("What did you do all that work for?"))}

}
