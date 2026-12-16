#!/bin/bash
# Radiation fixes: runs verify.sh (next to this script, with its patches) with the steps in ./steps
set -o pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
STEPS=$(cat "$HERE/steps")
if [[ $RUNNER_LABEL == *arm* && $JULIA_LABEL == lts ]]; then echo "arm: Julia 1 only" > "$RESULTS/skipped.txt"; exit 0; fi
[[ $RUNNER_LABEL == *arm* ]] && STEPS=${STEPS//suite/}
export WORK=$RUNNER_TEMP/w
[ -f "$HERE/suite_trees" ] && export SUITE_TREES=$(cat "$HERE/suite_trees")
cd "$CI_ROOT"
bash "$HERE/verify.sh" $STEPS 2>&1 | tee "$RESULTS/verify.log"; st=$?
mkdir -p "$RESULTS/logs"; cp -R "$WORK/logs/." "$RESULTS/logs/" 2>/dev/null
exit $st
