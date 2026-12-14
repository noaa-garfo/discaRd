#' discard_generic_diagnostic: Calculate discards for January fishing year
#' Support tables in this version are function variables. This allows them to be modified and run for diagnostic testing. This function can output a summary of discard information by strata, including number of trips used, variance, CV, discard amount, and KALL. It can also output a table, by subtrip, with all information. This table can be summarized afterward as well. If testing several scenarios, it is recommended to only output the summary rather than the full subtrip table as each output is 1-2GB.
#'
#' The original function pushed .fst files directly to the Wind server at GARFO. This version does not do that and only produces local results.
#'
#'
#' @param con Oracle connection
#' @param species data frame of species for evaluation. Can be a dataframe of multiple species or single row (preferred for testing)
#' @param FY fishing year for evaluation
#' @param all_dat input data sourced from CAMS_OBS_CATCH
#' @param return_table logical, should a table (very large!) of trip level info be returned?
#' @param return_summary  logical, should a summary (very not large) be returned?
#' @param CAMS_GEAR_STRATA  support table sourced from Oracle
#' @param STOCK_AREAS support table sourced from Oracle
#' @param OBS_REMOVE support table sourced from Oracle
#' @param CAMS_DISCARD_MORTALITY_STOCK support table sourced from Oracle
#'
#' @author Benjamin Galuardi
#' @export
#'
#' @examples
#' \dontrun{
#' 		#--------------------------------------------------------------------------#
#'
#' # you can also use odbc, or connect via server using keyring or other method
#'
#' library(discaRd)
#'
#' con <- ROracle::dbConnect(
#' 	drv = ROracle::Oracle(),
#' 	username = uid,
#' 	password = pwd,
#' 	dbname = "NERO.world"
#' )
#'
#' # define species of interest
#'
#' ## ----get obs and catch data from oracle ----
#' # you need to get enough years to cover the current (focal) and previous fishing year. This is for transitions rate determination
#'
#' start_year = 2017
#' end_year = year(today())
#'
#' dat = get_catch_obs(con, start_year, end_year)
#' gf_dat = dat$gf_dat
#' non_gf_dat = dat$non_gf_dat
#' all_dat = dat$all_dat
#' rm(dat)
#' gc()
#'
#' # get calendar year species list ----
#'
#' species <- tbl(con, sql("
#'   select *
#'   from CFG_DISCARD_RUNID
#'   ")) |>
#' 	filter(RUN_ID == 'CALENDAR') |>
#' 	collect() |>
#' 	group_by(ITIS_TSN) |>
#' 	slice(1) |>
#' 	ungroup()
#'
#' # get one species for testing (black sea bass)
#' species = species |>
#' 	filter(NESPP3 == 335)
#'
#' # GEAR TABLE
#' CAMS_GEAR_STRATA = tbl(con, sql('  select * from CFG_GEARCODE_STRATA')) |>
#' 	collect() |>
#' 	dplyr::rename(GEARCODE = SECGEAR_MAPPED) |>
#' 	filter(ITIS_TSN == species$ITIS_TSN) |>
#' 	dplyr::select(-NESPP3, -ITIS_TSN)
#'
#' # Stock (Estimation) areas table ----
#' STOCK_AREAS = tbl(con, sql('select * from CFG_STATAREA_STOCK')) |>
#' 	collect() |>
#' 	filter(ITIS_TSN == species$ITIS_TSN) |>
#' 	group_by(SPECIES_ESTIMATION_REGION, ITIS_TSN) |>
#' 	distinct(AREA) |>
#' 	mutate(AREA = as.character(AREA)
#' 				 , SPECIES_ESTIMATION_REGION = SPECIES_ESTIMATION_REGION) |>
#' 	ungroup()
#'
#' # Discard Mortality table ----
#' CAMS_DISCARD_MORTALITY_STOCK = tbl(con, sql("select * from CFG_DISCARD_MORTALITY_STOCK"))  |>
#' 	collect() |>
#' 	mutate(SPECIES_ESTIMATION_REGION = SPECIES_ESTIMATION_REGION
#' 				 , GEARCODE = CAMS_GEAR_GROUP
#' 				 , CAMS_GEAR_GROUP = as.character(CAMS_GEAR_GROUP)) |>
#' 	select(-SPECIES_ESTIMATION_REGION) |>
#' 	filter(ITIS_TSN == species$ITIS_TSN) |>
#' 	dplyr::select(-ITIS_TSN)
#' 	OBS_REMOVE = ROracle::dbGetQuery(con_maps, "select * from CFG_OBSERVER_CODES")  |>
#' dplyr::filter(ITIS_TSN == species$ITIS_TSN) |>
#'  distinct(OBS_CODES)
#'
#' # Now, modify anything you wish to test in the support tables! For example, here is an example for scallop estiamtion areas. CAMS do not match the previous assessment and were worth investigating. CAMS ended up doing a good job in this case, regardless of the area splits.
#'
#'
#' if(species$ITIS_TSN == '079718'){
#'
#' 	STOCK_AREAS = tbl(con, sql("
#' 				select ITIS_TSN
#' 				, AREA
#' 				, case when area > 599 then 'MA'
#' 				when area like '53%' then 'SNE'
#' 				when area >= 520 and area <599 and area not like '53%'  then 'GB'
#' 				when area < 520 then 'GOM'
#' 				end as SPECIES_ESTIMATION_REGION
#' 				, case when area > 599 then 'MA'
#' 				when area like '53%' then 'SNE'
#' 				when area >= 520 and area <599 and area not like '53%'  then 'GB'
#' 				when area < 520 then 'GOM'
#' 				end as SPECIES_ESTIMATION_REGION
#' 			  from CFG_STATAREA_STOCK
#' 				where ITIS_TSN = '079718'")) |>
#' 		collect() |>
#' 		group_by(SPECIES_ESTIMATION_REGION, ITIS_TSN) |>
#' 		distinct(AREA) |>
#' 		mutate(AREA = as.character(AREA)
#' 					 , SPECIES_ESTIMATION_REGION = SPECIES_ESTIMATION_REGION) |>
#' 		ungroup()
#'
#' }
#' }


discard_generic_diagnostic <- function(con = con_maps
														, species = species
														, FY = fy
														#, FY_TYPE = c('Calendar','March','April','May','November')
														, all_dat = all_dat
														, return_table = T
														, return_summary = F
														, CAMS_GEAR_STRATA = CAMS_GEAR_STRATA
														, STOCK_AREAS = STOCK_AREAS
														, CAMS_DISCARD_MORTALITY_STOCK = CAMS_DISCARD_MORTALITY_STOCK
														, OBS_REMOVE = OBS_REMOVE

) {

  FY_TYPE = species$RUN_ID[1]

  dr = get_date_range(FY, FY_TYPE)
  end_date = dr[2]
  start_date = dr[1]

  if(FY >= 2022 & FY_TYPE == 'NOVEMBER'){
    FY_TYPE = 'CALENDAR'
  }

  stratvars = c('FY'
                ,'FY_TYPE'
                ,'SPECIES_ESTIMATION_REGION'
                ,'CAMS_GEAR_GROUP'
                , 'MESH_CAT'
                , 'TRIPCATEGORY'
                , 'ACCESSAREA')

  fishdisp_exclude = c(39,90,98) |>
    stringr::str_pad(3, side = 'left', pad = 0)

  for(i in seq_along(species$ITIS_TSN)){

    t1 = Sys.time()

    print(paste0('Running ', species$ITIS_NAME[i], " for Fishing Year ", FY))

    species_itis <- as.character(species$ITIS_TSN[i])

    joined_table <- run_discard_generic_species(
      species_itis = species_itis,
      species_name = species$ITIS_NAME[i],
      FY = FY,
      FY_TYPE = FY_TYPE,
      start_date = start_date,
      end_date = end_date,
      all_dat = all_dat,
      CAMS_GEAR_STRATA = CAMS_GEAR_STRATA,
      STOCK_AREAS = STOCK_AREAS,
      CAMS_DISCARD_MORTALITY_STOCK = CAMS_DISCARD_MORTALITY_STOCK,
      OBS_REMOVE = OBS_REMOVE,
      stratvars = stratvars,
      fishdisp_exclude = fishdisp_exclude
    )

    t2 = Sys.time()

    print(paste('RUNTIME: ', round(difftime(t2, t1, units = "mins"),2), ' MINUTES',  sep = ''))

  }

  dest_obj = joined_table |>
    group_by(FISHING_YEAR, STRATA_USED, DISCARD_SOURCE, SPECIES_ESTIMATION_REGION, CAMS_GEAR_GROUP, MESH_CAT, TRIPCATEGORY, ACCESSAREA, FED_OR_STATE) |>
    dplyr::summarise(rate = max(COAL_RATE, na.rm = T)
                     , n_f = max(n_obs_trips_f)
                     , n_p = max(n_obs_trips_p)
                     , N = n_distinct(CAMSID, SUBTRIP)
                     , KALL = round(sum(LIVE_POUNDS, na.rm = T))
                     , D = round(sum(DISCARD, na.rm = T), 2)
                     , CV = max(CV, na.rm = T)
    )

  if(return_table == T & return_summary == F){return(joined_table)}
  if (return_table == F & return_summary == T) {return(dest_obj)}
  if (return_table == T & return_summary == T) {return(list(trips_discard = joined_table, discard_summary = dest_obj))}
  if(return_table == F & return_summary == F) {(print("What did you do all that work for?"))}

}
