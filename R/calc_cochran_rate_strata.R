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
                     , n = n_distinct(CAMSID, SUBTRIP)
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
    C = bydat |>
      dplyr::group_by(STRATA) |>
      dplyr::summarise(
        N = as.numeric(N[1]),
        n = as.numeric(dplyr::n_distinct(CAMSID, SUBTRIP)),
        sum_d = sum(BYCATCH),
        sum_k = sum(KALL),
        sum_d2 = sum(BYCATCH^2),
        sum_k2 = sum(KALL^2),
        sum_dk = sum(BYCATCH * KALL),
        .groups = "drop"
      ) |>
      dplyr::mutate(
        RE_mean = sum_d / sum_k,
        dsq_term = pmax(0, sum_d2 + (RE_mean^2) * sum_k2 - 2 * RE_mean * sum_dk) / (n - 1),
        N_term = dplyr::if_else(N < n, 0, (N - n) / (N * n)),
        K_term = 1 / ((sum_k / n)^2),
        RE_var = N_term * K_term * dsq_term,
        RE_se = sqrt(RE_var),
        RE_rse = dplyr::if_else(RE_mean == 0, 0, RE_se / RE_mean),
        CV_TARG = targCV,
        REQ_SAMPLES = if (is.na(targCV)) {
          NA_real_
        } else {
          T1 <- dsq_term * K_term
          T1 / ((targCV * RE_mean)^2 + (T1 / N))
        },
        REQ_COV = REQ_SAMPLES / N
      ) |>
      dplyr::select(STRATA, N, n, RE_mean, RE_var, RE_se, RE_rse, CV_TARG, REQ_SAMPLES, REQ_COV)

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
      dplyr::mutate(D = K * RE_mean) |>
      dplyr::select(STRATA, N, n, RE_mean, RE_var, RE_se, RE_rse, CV_TARG, REQ_SAMPLES, REQ_COV, D, K)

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



