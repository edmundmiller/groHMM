#!/usr/bin/env Rscript
# Regression fixture for the dgamma cache through groHMM's real C path.
# Observations reach dGAMMA as count + 1, so the counts below cover: repeated values, the first
# cached observation (1), the last two (4095 and 4096), the first uncached one (4097), a
# fractional observation (2.5) and long runs of zeros. Three fits in one process change parameters and
# then return to the first set, so stale cache entries would show up as differences.
# Usage: regression.R OUT.rds  (run under stock and cached groHMM, then cmp the outputs)
suppressPackageStartupMessages({ library(GenomicRanges); library(groHMM) })
set.seed(249)
background <- rpois(4000, 0.2)
body <- rpois(3000, 30)
edges <- rep(c(0, 4094, 4095, 4096, 1.5, 4096, 4095, 4094, 0), each = 25)
counts <- c(background, body, edges, background, rev(body))
fp <- list(chrT = as.double(counts))
fm <- list(chrT = as.double(rev(counts)))
fits <- lapply(list(c(5, -200), c(30, -150), c(5, -200)), function(p) {
  capture.output(h <- detectTranscripts(Fp = fp, Fm = fm, UTS = p[1], LtProbB = p[2]))
  h
})
con <- file(commandArgs(TRUE)[1], "wb"); serialize(fits, con, xdr = TRUE); close(con)
