#!/usr/bin/env Rscript
# One tuning fit, as in nascent's bin/grohmm_parametertuning.R, on prepared inputs.
# Usage: fit.R PREPARED.rds UTS LTPROBB OUTPREFIX
# Writes OUTPREFIX.tuning.csv, .fit.rds (uncompressed XDR serialization of the full fit),
# .em.txt (groHMM's Baum-Welch trace) and .time.tsv (detectTranscripts wall/CPU seconds).
suppressPackageStartupMessages({ library(GenomicRanges); library(groHMM) })
a <- commandArgs(TRUE)
p <- readRDS(a[1]); uts <- as.integer(a[2]); ltprobb <- as.integer(a[3]); out <- a[4]
em <- file(paste0(out, ".em.txt"), open = "wt")
sink(em)
t <- system.time(hmm <- detectTranscripts(Fp = p$fp, Fm = p$fm, reads = p$alignments,
  LtProbB = ltprobb, UTS = uts))
sink(); close(em)
writeLines(sprintf("%.3f\t%.3f", t[["elapsed"]], t[["user.self"]] + t[["sys.self"]]),
  paste0(out, ".time.tsv"))
con <- file(paste0(out, ".fit.rds"), "wb"); serialize(hmm, con, xdr = TRUE); close(con)
e <- evaluateHMMInAnnotations(hmm$transcripts, p$kg_consensus)
eval_metrics <- as.data.frame(e$eval)
if (is.list(eval_metrics[[1]])) eval_metrics <- as.data.frame(t(sapply(e$eval, unlist)))
write.csv(cbind(data.frame(LtProbB = ltprobb, UTS = uts), eval_metrics),
  paste0(out, ".tuning.csv"), row.names = FALSE)
