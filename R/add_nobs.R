#' add_nobs
#' add number of observed subtrips according to the `DISCARD_SOURCE` used
#' `n` is number of observed subtrips used. This may cross fishing years in the case of Assumed (A) or transition rates (T). Gear only rates use two years of information so `n` for those is across two years (`year_t` and `year_t-1`).
#' @param joined_table data frame produced during discard estimation containing `STRATA_USED`, `DISCARD_SOURCE`, `LINK1`, `CAMSID`, `SUBTRIP`, and sample-count columns.
#'
#' @return dataframe from input with additional columns for n_USED and N_USED
#' @author Benjamin Galuardi
#' @export
#'

#'
add_nobs <- function(joined_table){

# Go through each STRATA_USED and split out the columns used
sidx = joined_table |>
  dplyr::filter(!(DISCARD_SOURCE %in% c('O', 'R', 'N'))) |>
  dplyr::select(STRATA_USED, DISCARD_SOURCE) |>
  dplyr::filter(!is.na(STRATA_USED)) |>
  distinct()

joined_table =  joined_table |>
  mutate(n_obs_trips_p  = as.integer(n_obs_trips_p )
         , n_obs_trips_p_a  = as.integer(n_obs_trips_p_a)
  ) |>

  mutate(n_A2 = as.integer(n_obs_trips_f_a+n_obs_trips_p_a)
         , n_T = as.integer(n_obs_trips_f + n_obs_trips_p)
         , n_GM2 = as.integer(n_obs_trips_f_a + n_obs_trips_p_a)) |>

  mutate(n_USED = case_when(DISCARD_SOURCE == 'I' ~ as.integer(n_obs_trips_f)
                            , DISCARD_SOURCE == 'T' ~ n_T
                            , DISCARD_SOURCE == 'A' & n_obs_trips_f_a >= 5 ~ as.integer(n_obs_trips_f_a) # assumed (groundfish, second pass) &  n_obs_trips_f_a >= 5
                            , DISCARD_SOURCE == 'A' & n_obs_trips_f_a < 5  ~ n_A2 # assumed with transition (groundfish, second pass)  & n_obs_trips_p_a >= 5
                            , DISCARD_SOURCE == 'GM' & n_obs_trips_f_a >= 5 ~ as.integer(n_obs_trips_f_a) # Gear Mesh (non-groundfish, second pass)
                            , DISCARD_SOURCE == 'GM' & n_obs_trips_f_a < 5  ~ n_GM2 # Gear Mesh with transition (non-groundfish, second pass) &  n_obs_trips_p_a >= 5
                            , DISCARD_SOURCE == 'B' ~ as.integer(n_B)
                            , DISCARD_SOURCE == 'G' ~ as.integer(n_B)
                            , DISCARD_SOURCE == 'DELTA' ~ NA_integer_ # n_DELTA
                            , DISCARD_SOURCE == 'EM' ~ NA_integer_
                            , TRUE ~ NA_integer_

  ), .after = FULL_STRATA
  )

# Use the individual columns to group and tally unobs subtrips (N)

if (nrow(sidx) > 0) {
  unobs_rows = joined_table |>
    dplyr::ungroup() |>
    dplyr::filter(is.na(LINK1))

  seen_strata <- list()

  for(iloop in seq_len(nrow(sidx))){
    strata_key = sidx$STRATA_USED[iloop]
    dtype = sidx$DISCARD_SOURCE[iloop]
    N_name = paste('N', dtype, sep = '_')

    if (strata_key %in% names(seen_strata)) {
      prev_name = seen_strata[[strata_key]]
      joined_table[[N_name]] = joined_table[[prev_name]]
      next
    }

    svars = str_split(strata_key, ';') |> unlist()

    ntable = unobs_rows |>
      dplyr::distinct(dplyr::across(dplyr::all_of(c(svars, "CAMSID", "SUBTRIP")))) |>
      dplyr::count(dplyr::across(dplyr::all_of(svars)), name = N_name)

    joined_table = joined_table |>
      left_join(ntable, by = svars)

    joined_table[[N_name]] = tidyr::replace_na(joined_table[[N_name]], 0L)
    seen_strata[[strata_key]] = N_name
  }
}

# add columns so case_when doesn't crash

cols <- c(N_I = NA_integer_
          , N_GM = NA_integer_
          , N_G = NA_integer_
          , N_B = NA_integer_
          , N_A = NA_integer_
          , N_DELTA = NA_integer_
          , N_EM = NA_integer_
          , n_I = NA_integer_
          , n_GM = NA_integer_
          , n_G = NA_integer_
          , n_B =  NA_integer_
          , n_A = NA_integer_
          , n_DELTA = NA_integer_
          , n_EM = NA_integer_
)

joined_table = tibble::add_column(joined_table, !!!cols[setdiff(names(cols), names(joined_table))])

# join back to original table using STRATA_USED or DISCARD SOURCE

joined_table = joined_table |>
  mutate(N_USED = dplyr::case_when(DISCARD_SOURCE == 'I' ~ N_I
                                   , DISCARD_SOURCE == 'T' ~ N_I
                                   , DISCARD_SOURCE == 'GM' ~ N_GM
                                   , DISCARD_SOURCE == 'G' ~ N_G
                                   , DISCARD_SOURCE == 'B' ~ N_B
                                   , DISCARD_SOURCE == 'A' ~ N_A
                                   , DISCARD_SOURCE == 'DELTA' ~ NA_integer_
                                   , DISCARD_SOURCE == 'EM' ~ NA_integer_
                                   , TRUE ~ NA_integer_
  )
  )

joined_table

}
