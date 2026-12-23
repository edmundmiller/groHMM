#!/usr/bin/env Rscript
# Prepares the inputs every tuning fit shares, once, so stock and cached fits read identical data.
# Usage: prepare.R OUT.rds GXF BAM...
suppressPackageStartupMessages({
  library(GenomicFeatures); library(GenomicAlignments); library(groHMM)
})
a <- commandArgs(TRUE)
out <- a[1]; gxf <- a[2]; bams <- a[-(1:2)]
alignments <- c()
for (bam in bams) {
  alignments <- append(alignments, as(readGAlignments(bam), "GRanges"))
  alignments <- keepStandardChromosomes(alignments, pruning.mode = "coarse")
}
kg_tx <- transcripts(makeTxDbFromGFF(gxf), columns = c("gene_id", "tx_id", "tx_name"))
kg_consensus <- makeConsensusAnnotations(kg_tx, mc.cores = 1)
fp <- windowAnalysis(alignments, strand = "+", windowSize = 50)
fm <- windowAnalysis(alignments, strand = "-", windowSize = 50)
saveRDS(list(alignments = alignments, kg_consensus = kg_consensus, fp = fp, fm = fm), out)
