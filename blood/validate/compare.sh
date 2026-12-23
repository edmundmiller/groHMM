#!/bin/sh
# Compares a finished run.sh WORKDIR and runs nascent's transcript calling for both builds.
# Usage: compare.sh WORKDIR STOCK_LIB CACHED_LIB GXF NASCENT_CHECKOUT BAM...
# Exits non-zero on any difference.
set -eu
work=$1 stock=$2 cached=$3 gxf=$4 nascent=$5; shift 5
fail=0

# 1. Every fit: serialized fit object and Baum-Welch trace byte-identical.
n=0
for f in "$work"/stock/*.fit.rds; do
  key=$(basename "$f" .fit.rds); n=$((n + 1))
  cmp -s "$f" "$work/cached/$key.fit.rds" || { echo "FIT DIFFERS: $key"; fail=1; }
  cmp -s "$work/stock/$key.em.txt" "$work/cached/$key.em.txt" || { echo "EM TRACE DIFFERS: $key"; fail=1; }
done
echo "fits compared: $n"

# 2. Complete tuning tables, merged in a consistent order (UTS, then LtProbB descending).
for b in stock cached; do
  { head -1 "$(ls "$work/$b"/*.tuning.csv | head -1)"
    for f in "$work/$b"/*.tuning.csv; do tail -n +2 "$f"; done | sort -t, -k2,2n -k1,1nr
  } > "$work/$b.tuning.csv"
done
cmp "$work/stock.tuning.csv" "$work/cached.tuning.csv" && echo "tuning tables identical ($(($(wc -l < "$work/stock.tuning.csv") - 1)) rows)" || fail=1

# 3. Winner refit at threshold 1 with nascent's own script; raw and final calls byte-identical.
for b in stock cached; do
  if [ "$b" = stock ]; then lib=$stock; else lib=$cached; fi
  mkdir -p "$work/call_$b"
  R_LIBS="$lib" Rscript "$nascent/bin/grohmm_transcriptcalling.R" --bam_files "$@" \
    --tuning_file "$work/$b.tuning.csv" --gxf "$gxf" --outdir "$work/call_$b" \
    --outprefix calls --cores 1 > "$work/call_$b.log" 2>&1
  grep -o "minimum uts: *[0-9-]*minimum lt_probb: *[0-9-]*" "$work/call_$b.log" | sed "s/^/$b winner: /"
done
for out in calls.transcripts.txt calls.final.transcripts.bed calls.eval.txt calls.tdFinal_mqc.csv; do
  if cmp -s "$work/call_stock/$out" "$work/call_cached/$out"; then
    echo "identical: $out ($(wc -l < "$work/call_stock/$out") lines)"
  else
    echo "DIFFERS: $out"; fail=1
  fi
done

# 4. Timing summary under matched concurrency (one fit at a time, no queue).
awk -F'\t' '
  { wall[$1] += $4; cpu[$1] += $5; if ($6 > rss[$1]) rss[$1] = $6; if ($1 == "stock") sw[$2" "$3] = $4; else cw[$2" "$3] = $4 }
  END {
    for (k in sw) { r = sw[k] / cw[k]; if (min == "" || r < min) min = r; if (r > max) max = r }
    printf "grid detectTranscripts wall: stock %.1f s, cached %.1f s (%.2fx)\n", wall["stock"], wall["cached"], wall["stock"] / wall["cached"]
    printf "grid detectTranscripts CPU:  stock %.1f s, cached %.1f s (%.2fx)\n", cpu["stock"], cpu["cached"], cpu["stock"] / cpu["cached"]
    printf "per-fit wall speedup: %.2fx to %.2fx\n", min, max
    printf "peak process RSS: stock %.0f MiB, cached %.0f MiB\n", rss["stock"] / 1048576, rss["cached"] / 1048576
  }' "$work/runs.tsv"
exit "$fail"
