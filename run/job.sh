#!/bin/bash
set -o pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
W=$RUNNER_TEMP/rr; mkdir -p "$W"
export JULIA_PKG_PRECOMPILE_AUTO=0 JULIA_NUM_THREADS=1
bash "$CI_ROOT/ci/mkenv.sh" "$W/env" main | tail -3
julia --project="$W/env" "$HERE/sagan32.jl" 2>&1 | tee "$RESULTS/sagan32.txt"
