#' Unite by source
#' This function gets a `STRATA_USED_DESC` for a data frame. This must be used with a specific `DISCARD_SOURCE` and `GF` grouping.
#' @param mytable input table from discard estimation
#' @author Benjamin Galuardi
#' @return table with STRATA_USED_DESC column
#' @export
#'
#' @examples
#' \dontrun{
#' tab_list =joined_table |>
#' group_split(DISCARD_SOURCE, GF) |>   # group_split may be deprecated in the future..
#'   lapply(unite_by_source)
#'
#' joined_table = do.call(rbind, tab_list) |>
#'   as_tibble()
#' }
#'
unite_by_source = function(mytable){
  cols_used = unlist(str_split(mytable$STRATA_USED, pattern =';')) |>
    unique()

  if(length(cols_used) == 0 || is.na(cols_used[1]) || cols_used[1] == ""){
    mytable$STRATA_USED_DESC = ""
  } else {
    mytable = mytable |>
      tidyr::unite(col = 'STRATA_USED_DESC', dplyr::all_of(cols_used), remove = FALSE, sep = ';')
  }

  mytable

}
