#!/bin/sh
# Usage: regression.sh STOCK_LIB CACHED_LIB  -- exits non-zero if the cached build differs.
set -eu
here=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
R_LIBS="$1" Rscript "$here/regression.R" "$tmp/stock.rds"
R_LIBS="$2" Rscript "$here/regression.R" "$tmp/cached.rds"
cmp "$tmp/stock.rds" "$tmp/cached.rds"
echo "regression: cached build matches stock ($(wc -c < "$tmp/stock.rds") bytes)"
