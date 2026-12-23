#!/bin/sh
# Paired stock vs Blood-cached groHMM validation over nascent's 63-fit tuning grid.
# Usage: run.sh WORKDIR STOCK_LIB CACHED_LIB GXF BAM...
# Fits run one at a time, stock first, each in its own Rscript process (matched concurrency 1).
set -eu
work=$1 stock=$2 cached=$3 gxf=$4; shift 4
here=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
mkdir -p "$work"
case "$(uname -s)" in Darwin) timev="-l" ;; *) timev="-v" ;; esac

[ -s "$work/prepared.rds" ] || R_LIBS="$stock" Rscript "$here/prepare.R" "$work/prepared.rds" "$gxf" "$@"

: > "$work/runs.tsv"
for uts in 5 10 15 20 25 30 35 40 45; do
  for lt in -100 -150 -200 -250 -300 -350 -400; do
    for build in stock cached; do
      if [ "$build" = stock ]; then lib=$stock; else lib=$cached; fi
      out="$work/$build/${uts}_${lt}"
      mkdir -p "$work/$build"
      R_LIBS="$lib" /usr/bin/time "$timev" Rscript "$here/fit.R" "$work/prepared.rds" "$uts" "$lt" "$out" \
        2> "$out.rusage" > "$out.log"
      # Peak RSS: macOS reports bytes, GNU time reports KiB.
      rss=$(awk '/maximum resident set size/ {print $1} /Maximum resident set size/ {print $NF * 1024}' "$out.rusage")
      printf '%s\t%s\t%s\t%s\t%s\n' "$build" "$uts" "$lt" "$(cat "$out.time.tsv")" "$rss" >> "$work/runs.tsv"
    done
  done
done
