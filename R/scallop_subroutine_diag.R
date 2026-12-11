#' Groundfish discards on scallop trips (Diagnostic wrapper)
#'
#' Thin wrapper around \code{\link{scallop_subroutine}} that defaults
#' \code{schema = test_schema} (e.g. `"CAMS_GARFO"`) for diagnostic runs.
#'
#' @param FY Groundfish Fishing year under evaluation.
#' @param con ROracle database connection.
#' @param test_schema Oracle schema prefix (default `"CAMS_GARFO"`).
#' @param scal_gf_species data frame, single row, of groundfish species under evaluation.
#' @param non_gf_dat data frame containing non-groundfish trips.
#' @param scal_trip_dir Directory to save scallop trip `.fst` results.
#'
#' @return writes a `.fst` file for discard estimates on scallop trips.
#' @export
scallop_subroutine_diag <- function(FY = 2019,
                                    con = con_maps,
                                    test_schema = "CAMS_GARFO",
                                    scal_gf_species,
                                    non_gf_dat = non_gf_dat,
                                    scal_trip_dir = file.path(getOption("maps.discardsPath"), "scallop_groundfish")) {
  scallop_subroutine(
    FY = FY,
    con = con,
    scal_gf_species = scal_gf_species,
    non_gf_dat = non_gf_dat,
    scal_trip_dir = scal_trip_dir,
    schema = test_schema
  )
}
