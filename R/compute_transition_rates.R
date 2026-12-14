#' Summarize stratum-level discard estimates for transition-rate calculation
#'
#' @param d_res Result object returned by [run_discard()].
#' @return A data frame of stratum-level discard rate summaries.
#' @noRd
summarise_dest_strata <- function(d_res) {
  d_res$allest$C |>
    dplyr::mutate(
      orate = round(n / N, 2),
      drate = RE_mean,
      KALL = K,
      disc_est = round(D),
      CV = round(RE_rse, 2)
    ) |>
    dplyr::select(STRATA, N, n, orate, drate, KALL, disc_est, CV)
}

#' Compute transition-weighted discard rates across current and previous years
#'
#' @param d_prev Result object from [run_discard()] for the previous year.
#' @param d_focal Optional result object from [run_discard()] for the focal
#'   year, or `NULL` when no focal-year observed trips exist.
#' @param na_inseason_to_trans Logical; if `TRUE`, sets `final_rate` to
#'   `trans_rate` when `in_season_rate` is `NA`.
#' @return A data frame with `STRATA`, `n_obs_trips_f`, `n_obs_trips_p`,
#'   `in_season_rate`, `previous_season_rate`, `trans_rate`, `CV_f`, and
#'   `final_rate`.
#' @noRd
compute_transition_rates <- function(d_prev, d_focal = NULL, na_inseason_to_trans = FALSE) {
  dest_strata_p <- summarise_dest_strata(d_prev)

  if (!is.null(d_focal)) {
    dest_strata_f <- summarise_dest_strata(d_focal)
    trans_rate_df <- dest_strata_f |>
      dplyr::left_join(dest_strata_p, by = "STRATA") |>
      dplyr::mutate(
        n_obs_trips_f = n.x,
        n_obs_trips_p = dplyr::coalesce(n.y, 0),
        in_season_rate = drate.x,
        previous_season_rate = drate.y,
        trans_rate = get_trans_rate(
          l_observed_trips = n_obs_trips_f,
          l_assumed_rate = previous_season_rate,
          l_inseason_rate = in_season_rate
        )
      ) |>
      dplyr::select(STRATA, n_obs_trips_f, n_obs_trips_p, in_season_rate, previous_season_rate, trans_rate, CV_f = CV.x)
  } else {
    trans_rate_df <- dest_strata_p |>
      dplyr::mutate(
        n_obs_trips_f = 0L,
        n_obs_trips_p = dplyr::coalesce(n, 0),
        in_season_rate = NA_real_,
        previous_season_rate = drate,
        trans_rate = get_trans_rate(
          l_observed_trips = n_obs_trips_f,
          l_assumed_rate = previous_season_rate,
          l_inseason_rate = in_season_rate
        ),
        CV_f = NA_real_
      ) |>
      dplyr::select(STRATA, n_obs_trips_f, n_obs_trips_p, in_season_rate, previous_season_rate, trans_rate, CV_f)
  }

  if (na_inseason_to_trans) {
    trans_rate_df <- trans_rate_df |>
      dplyr::mutate(
        final_rate = dplyr::case_when(
          is.na(in_season_rate) ~ trans_rate,
          (in_season_rate != trans_rate & !is.na(trans_rate)) ~ trans_rate
        )
      )
  } else {
    trans_rate_df <- trans_rate_df |>
      dplyr::mutate(
        final_rate = dplyr::case_when(
          (in_season_rate != trans_rate & !is.na(trans_rate)) ~ trans_rate
        )
      )
  }

  trans_rate_df$final_rate <- dplyr::coalesce(trans_rate_df$final_rate, trans_rate_df$in_season_rate)
  trans_rate_df
}
