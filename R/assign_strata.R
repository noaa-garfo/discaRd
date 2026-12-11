
#' Assign Strata
#' uses text input to coalesce variables to a STRATA column
#' @param dat catch or observation input
#' @param stratvars variables in `dat` to coalesce
#'
#' @return a data frame (dat) with a `STRATA` column
#' @export
#'

assign_strata <- function(dat, stratvars){
	stratvars = toupper(stratvars)

	if(length(stratvars) == 0) {
		return(dat)
	}

	tidyr::unite(dat, "STRATA", dplyr::all_of(stratvars), sep = "_", remove = FALSE, na.rm = FALSE)
}
