#!/bin/bash
# IR + native asm of main's and fin's (38c01d7) vector sin/cos/sincos/sinh/cosh/exp on this runner (see run/irmf.jl). Results: $RESULTS/{main,fin}/.
set -o pipefail
FIN=38c01d77f58269e91bb0043e6a04ef8e7e6fc5b0; T=${RUNNER_TEMP:-/tmp}; RESULTS=${RESULTS:-$T/results}; mkdir -p "$RESULTS"
export JULIA_PKG_PRECOMPILE_AUTO=0 JULIA_PKG_GC_AUTO=0 SRC=$T/src
for v in main fin; do b=main; [ $v = fin ] && b=$FIN
  echo "== $(date +%T) mkenv $v" | tee -a "$RESULTS/steps.txt"
  bash ci/mkenv.sh "$T/env-$v" $b > "$RESULTS/mkenv-$v.log" 2>&1 || { tail -30 "$RESULTS/mkenv-$v.log"; exit 1; }
  mkdir -p "$RESULTS/$v"; julia --project="$T/env-$v" run/irmf.jl "$RESULTS/$v" $v 2>&1 | tee -a "$RESULTS/steps.txt"
done
ls "$RESULTS/main" | wc -l; ls "$RESULTS/fin" | wc -l
