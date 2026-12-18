#!/bin/bash
# Step 3 item 3: vecmath_test.jl and the BeamTracking suite of PR #425 (vecmath-b 38c01d7) on one runner x Julia version.
# NOCPU (env var, default none): "sandybridge" runs both with julia -C sandybridge (the clone without FMA of the
# package images built natively by mkenv). Results in $RESULTS: steps.txt, cpu.txt, vm.log, suite.log, versions.txt.
set -o pipefail; NOCPU=sandybridge
SHA=38c01d77f58269e91bb0043e6a04ef8e7e6fc5b0
T=${RUNNER_TEMP:-/tmp}; RESULTS=${RESULTS:-$T/results}; mkdir -p "$RESULTS"
log() { echo "== $(date +%T) $*" | tee -a "$RESULTS/steps.txt"; }
log "mkenv BeamTracking $SHA"
bash ci/mkenv.sh "$T/env" $SHA > "$RESULTS/mkenv.log" 2>&1 || { tail -40 "$RESULTS/mkenv.log"; exit 1; }
BT=$T/src/BT-$SHA; git -C "$BT" rev-parse HEAD | tee -a "$RESULTS/steps.txt"
w() { if command -v cygpath >/dev/null; then cygpath -m "$1"; else echo "$1"; fi; }
CPU=(); [ -n "${NOCPU:-}" ] && CPU=(-C "$NOCPU")
JL=(julia --project="$(w "$T/env")" --color=no "${CPU[@]}")
"${JL[@]}" -e 'using InteractiveUtils; versioninfo(); println("fma sample: ", Base.Math.fma(1.0, 2.0, 3.0))
  using BeamTracking; println(pathof(BeamTracking))' 2>&1 | tee "$RESULTS/versions.txt" | tail -n 4
log "vecmath_test"; "${JL[@]}" "$(w "$BT/test/vecmath_test.jl")" > "$RESULTS/vm.log" 2>&1; echo "vecmath_test exit $?" | tee -a "$RESULTS/steps.txt"
tail -n 25 "$RESULTS/vm.log"
log "BT suite"; "${JL[@]}" -e 'include(ARGS[1])' "$(w "$BT/test/runtests.jl")" > "$RESULTS/suite.log" 2>&1
echo "BT suite exit $?" | tee -a "$RESULTS/steps.txt"; grep -E "Test Summary|Pass|Fail|Error" "$RESULTS/suite.log" | tail -n 12
