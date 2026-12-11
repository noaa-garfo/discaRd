#' Estimate discard rates (and other attributes) by strata
#'
#' For each stratum, returns the Cochran ratio estimate of discard rate along with its CV and sample size requirement for a given target CV.  Also returns other
#' stratum-specific attributes including N, K, n, and k for a set of total trips and observed trips.
#' @param bydat Observed trips
#' @param trips Total trips (e.g., DMIS data from GARFO)
#' @param targCV Target CV for sample size determination (default = 0.3)
#' @param strata_name The name of the strata column (defaul = 'STRATA').
#' @param strata_complete NOT OPTIONAL! A vector of all unique strata :)
#' desired from the output (including unobserved).
#' @details Each data frame input MUST have a stratification column that matches. This may be numeric, logical, factor or character
#' @return a list of Cochran ratio estimaes by strata, Discards, Total Discard in the fishery, Total Cv for the fishery, Required Seadays by strata
#' @export
#'
#' @examples calc_cochran_rate_strata

calc_cochran_rate_strata <- function(bydat
                                     , trips
                                     , targCV = 0.3,
                                     strata_name = "STRATA",
                                     strata_complete = c('dredge','trawl')
){

  # standardize the strata names
  names(bydat)[which(names(bydat)==strata_name)] <- "STRATA"
  names(trips)[which(names(trips)==strata_name)] <- "STRATA"

  # browser()


  byout = bydat |>
    dplyr::mutate(alln = n()
                  , allk = sum(KALL, na.rm = T)
    ) |>
    group_by(STRATA) |>
    dplyr::summarise(alln = alln[1]
                     , allk = allk[1]
                     , d = sum(BYCATCH)
                     , n_orig = n_distinct(LINK1)
                     , n = n_distinct(paste(CAMSID,SUBTRIP,sep="_"))
                     , k = sum(KALL)
                     # , avg_seadays = mean(SEADAYS, na.rm=T)
    )

  # byout = ddply(bydat, "STRATA", function(x) data.frame(
  #   alln = nrow(bydat)
  #   ,allk = sum(bydat$KALL)
  #   ,d = sum(x$BYCATCH)
  #   ,n = nrow(x)
  #   ,k = sum(x$KALL)
  #   ,avg_seadays = mean(x$SEADAYS, na.rm=T)
  # ))

  # tout = ddply(trips, "STRATA", function(x) data.frame(
  #   allN = length(unique(trips$DOCID))
  #   ,allK = sum(trips$LIVE_POUNDS, na.rm=T)
  #   ,N = length(unique(x$DOCID))
  #   ,K = sum(x$LIVE_POUNDS, na.rm=T)
  # ))


  tout = trips |>
    dplyr::mutate(allN = n_distinct(CAMSID)
                  , allK = sum(LIVE_POUNDS, na.rm=T)) |>
    group_by(STRATA) |>
    dplyr::summarise( allN = allN[1]
                      , allK = allK[1]
                      , N = n_distinct(CAMSID)
                      , K = sum(LIVE_POUNDS, na.rm=T)
    )


  #btidx = match(byout$strata, tout$strata)
  #tout = tout[btidx,]

  if(!is.null(strata_complete)){
    tout <- tout |>
      complete(STRATA = strata_complete, fill = list(N = 0, K = 0))
  }

  tout$n <- 0

  midx = match(bydat$STRATA, tout$STRATA)

  bydat$N = tout$N[midx]
  bydat$K = tout$K[midx]
  bydat$allN = tout$allN[midx]
  bydat$allK = tout$allK[midx]

  # run cochran on each component and unstratified
  # calculate number of trips for each strata to achieve a CV30 in each strata...
  CVTOT <- rTOT <- NA

  C = data.frame(STRATA = strata_complete
                 ,  N = 0
                 , n = 0
                 , RE_mean= 0
                 , RE_var= 0
                 , RE_se= 0
                 , RE_rse = 0
                 , CV_TARG = 0
                 , REQ_SAMPLES = 0
                 , REQ_COV= 0
                 , REQ_SEADAYS= 0
                 , D= 0
                 , K = 0
  )

  if(nrow(tout)>0){
    midx_ck = match(C$STRATA, tout$STRATA)
    C$K = tout$K[midx_ck]
    C$N = tout$N[midx_ck]
  }




  if(nrow(bydat) > 0 ) {
    # C = ddply(bydat, "STRATA", function(x) cochran_calc_ss(x, x$N[1], targCV))

    C = bydat |>
      dplyr::group_by(STRATA) |>
      dplyr::mutate(n_obs = n_distinct(CAMSID, SUBTRIP)) |>
      dplyr::group_modify(~ calc_cochran_rate(
        df = .x,
        n_trips = as.numeric(.x$N[1]),
        n_obs = as.numeric(.x$n_obs[1]),
        CV_targ = targCV
      ),
      .keep = TRUE
      ) |>
      ungroup()
    # dplyr::group_modify(.f = calc_cochran_rate(l_N = .$N[1], l_CVtarg = targCV))
    # dplyr::summarise(calc_cochran_rate(.$N[1], targCV))

    # C = bydat |>
    #   dplyr::group_by(STRATA) |>
    #   dplyr::summarise(calc_cochran_rate(.$N[1], targCV))
    # group_map(~ calc_cochran_rate(.x, .$N[1], targCV) , .keep = T)

    # C$REQ_SEADAYS = C$REQ_SAMPLES*byout$avg_seadays

    # fill in missing strata from tout
    C <- C |>
      as.data.frame() |>
      tidyr::complete(STRATA = tout$STRATA, fill=list(n=0))

    # fill in observed trips for tout by STRATA
    tout <- tout |>
      dplyr::select(-dplyr::any_of("n")) |>
      dplyr::left_join(C |> dplyr::select(STRATA, n), by = "STRATA")

    # calculate discard aligned by STRATA
    C <- C |>
      dplyr::select(-dplyr::any_of(c("K", "N"))) |>
      dplyr::left_join(tout |> dplyr::select(STRATA, K, N), by = "STRATA") |>
      dplyr::mutate(D = K * RE_mean)

    # calculate a TOTAL CV from individual results
    if(sum(C$D, na.rm=TRUE) > 0) {
      CVTOT = sqrt(sum(C$K^2 * C$RE_var, na.rm=TRUE))/sum(C$D, na.rm=TRUE)
    } else {
      CVTOT = NA
    }

    rTOT = (sum(tout$N)*sum(byout$d/byout$n))/(sum(tout$N)*sum(byout$k/byout$n))

  }

  list(C = C, tout=tout, CVTOT = CVTOT, rTOT = rTOT)
}



