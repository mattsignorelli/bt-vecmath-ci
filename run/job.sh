#!/bin/bash
# The timing-ratio tests of performance_test.jl (lines "min_time(ramp_ring...) / t_static < 1.5 / 4") printed as numbers, fin (38c01d7) vs main
# (mkenv's main = BT 44385db), R repetitions each in fresh processes, alternating, on the same runner.
set -o pipefail
FIN=38c01d77f58269e91bb0043e6a04ef8e7e6fc5b0; R=${R:-5}
T=${RUNNER_TEMP:-/tmp}; RESULTS=${RESULTS:-$T/results}; mkdir -p "$RESULTS"
log() { echo "== $(date +%T) $*" | tee -a "$RESULTS/steps.txt"; }
export JULIA_PKG_PRECOMPILE_AUTO=0 JULIA_PKG_GC_AUTO=0 SRC=$T/src
for v in main fin; do b=main; [ $v = fin ] && b=$FIN
  log "mkenv $v"; bash ci/mkenv.sh "$T/env-$v" $b > "$RESULTS/mkenv-$v.log" 2>&1 || { tail -30 "$RESULTS/mkenv-$v.log"; exit 1; }
  BTD=$(julia --project="$T/env-$v" -e 'using BeamTracking; print(pkgdir(BeamTracking))'); echo "$v $BTD" | tee -a "$RESULTS/steps.txt"
  P=$BTD/test
  sed 's/^foreach(include, TEST_FILES)$/include(ENV["PERF_FILE"])/' "$P/runtests.jl" > "$P/perfrun.jl"
  sed -e 's|^    @test min_time(ramp_ring) / t_static < 1.5$|    r1 = min_time(ramp_ring) / t_static; println("RATIO ramp ", r1); @test r1 < 1.5|' \
      -e 's|^    @test min_time(ramp_ring; ramp_update_each_particle=true) / t_static < 4$|    r2 = min_time(ramp_ring; ramp_update_each_particle=true) / t_static; println("RATIO ramp_each ", r2); @test r2 < 4|' \
      "$P/performance_test.jl" > "$P/perf_ratio.jl"
  echo "$v probes: $(grep -c 'println("RATIO' "$P/perf_ratio.jl")" | tee -a "$RESULTS/steps.txt"
done
for k in $(seq $R); do for v in main fin; do
  BTD=$(julia --project="$T/env-$v" -e 'using BeamTracking; print(pkgdir(BeamTracking))')
  log "run $k $v"; ( cd "$BTD/test" && PERF_FILE=perf_ratio.jl julia --project="$T/env-$v" --color=no -e 'using Test; include("perfrun.jl")' ) \
    > "$RESULTS/perf-$v-$k.log" 2>&1; echo "run $k $v exit $? $(grep RATIO "$RESULTS/perf-$v-$k.log" | tr '\n' ' ')" | tee -a "$RESULTS/steps.txt"
done; done
