#' Get Catch OBS data (Diagnostic wrapper)
#'
#' Thin wrapper around \code{\link{get_catch_obs}} defaulting \code{schema = "CAMS_GARFO"}
#' for diagnostic runs using a precomputed \code{mrem_table}.
#'
#' @param con database connection
#' @param start_year start year (calendar year)
#' @param end_year end year (calendar year)
#' @param mrem_table table of MREM KALL adjustment. If working from NEFSC, this must be created via \code{\link{make_mrem_table}}.
#' @param schema Oracle schema prefix (default `"CAMS_GARFO"`).
#'
#' @return a list with `gf_dat`, `non_gf_dat`, and `all_dat`
#' @export
get_catch_obs_diag <- function(con = con_maps,
                               start_year = 2017,
                               end_year = 2022,
                               mrem_table = NULL,
                               schema = "CAMS_GARFO") {
  get_catch_obs(
    con = con,
    start_year = start_year,
    end_year = end_year,
    schema = schema,
    mrem_table = mrem_table,
    include_itis_tsn = TRUE,
    include_cams_subtrip = FALSE
  )
}
