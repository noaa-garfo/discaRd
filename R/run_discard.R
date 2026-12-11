#' Run discaRd end to end
#'
#' @param bdat table of observed trips that can include (and should include) multiple years
#' @param ddat_focal table of observed trips for discard year
#' @param c_o_tab matched table of observed and commerical trips
#' @param year year where discard is needed
#' @param species_itis species of interest using SPECIES_ITIS code
#' @param stratvars stratification variables desired
#' @param aidx subset of `stratvars` for a simplified stratification.
#'
#' @return a list of:
#' 1) Species,
#' 2) discaRd results (summary table, CV, etc),
#' 3)Complete table of commercial trips and discard amounts
#' @export
#'

run_discard <- function(bdat
												, ddat_focal
												, c_o_tab = c_o_dat2
												, species_itis = '164712'  # cod
												, stratvars = c('GEARTYPE','meshgroup','region','halfofyear')
												, aidx = c(1,2)
){

	stratvars = toupper(stratvars)

	ddat_focal = assign_strata(ddat_focal, stratvars = stratvars)

	bdat_focal = make_bdat_focal(bdat
															 , species_itis = species_itis
															 , stratvars = stratvars
	)

	# Get complete strata
	strata_complete = unique(c(bdat_focal$STRATA, ddat_focal$STRATA))

	allest = calc_cochran_rate_strata(bydat = bdat_focal
																	 , trips = ddat_focal
																	 , strata_name = 'STRATA'
																	 , targCV = .3
																	 , strata_complete = strata_complete
	)

	list(species = species_itis
			 , allest = allest
	)

}
