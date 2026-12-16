#!/bin/bash
# cmp.jl on the bitwise results of an earlier run (same Julia version), then verify.sh <steps>
set -o pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
julia "$HERE/cmp.jl" "$HERE/bw-main1.jls" "$HERE/bw-fix.jls" > "$RESULTS/cmp.txt" 2>&1
export WORK=$RUNNER_TEMP/w
cd "$CI_ROOT"
bash "$HERE/verify.sh" $(cat "$HERE/steps") 2>&1 | tee "$RESULTS/verify.log"; st=$?
mkdir -p "$RESULTS/logs"; cp -R "$WORK/logs/." "$RESULTS/logs/" 2>/dev/null
exit $st
