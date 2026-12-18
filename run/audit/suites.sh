#!/bin/bash
# Audit items 2-3: BeamTracking test suite (groups core, symplectic, batch_time, each in a fresh
# process), SciBmad tests (origin/v0.9.3 julia/test/runtests.jl) and the body of SciBmad's
# precompile workload (wl.jl), for SUITE_BT = r6 (trees/bt-r6) or main (BT 44385db). For r6 also
# the allocation counts of test/performance_test.jl with `local b` and without it (control).
# Results: bt-<group>.log, sb.log, wl.log, perf-{local,nolocal}.log, summary.txt
source run/audit/common.sh
case "$SUITE_BT" in r6) BT=$PWD/trees/bt-r6;; main) BT=main;; fin) BT=38c01d77f58269e91bb0043e6a04ef8e7e6fc5b0;; *) echo "SUITE_BT?"; exit 2;; esac
log "mkenv $SUITE_BT"; bash ci/mkenv.sh "$T/env" "$BT" > "$RESULTS/mkenv.log" 2>&1 || { tail -40 "$RESULTS/mkenv.log"; exit 1; }
pkgver "$T/env"
JL=(julia --project="$T/env" --color=no) # (an array: timed runs a program, not a function)
jl() { "${JL[@]}" "$@"; }
cm() { if command -v cygpath >/dev/null; then cygpath -m "$1"; else echo "$1"; fi; }
BTD=$(cm "$(jl -e 'using BeamTracking; print(pkgdir(BeamTracking))')"); log "BeamTracking at $BTD"
sums "$BTD/src/utils/vecmath.jl" 2>/dev/null || log "no vecmath.jl (main)"
SB=$(cm "${SRC:-$T/src}/SciBmad/julia"); git -C "$SB" rev-parse HEAD | tee -a "$RESULTS/steps.txt"
log "vecmath_test"; jl -e "using Test, BeamTracking, SIMD; @testset \"vecmath\" begin include(\"$BTD/test/vecmath_test.jl\") end"   > "$RESULTS/vecmath.log" 2>&1; log "vecmath_test exit $?"; grep -A40 "Test Summary" "$RESULTS/vecmath.log" | head -40
for g in core symplectic batch_time; do
  log "BT group $g"
  BEAMTRACKING_TEST_GROUP=$g timed bt-$g "${JL[@]}" -e "using Test; @testset \"BT $g\" begin include(\"$BTD/test/runtests.jl\") end" \
    > "$RESULTS/bt-$g.log" 2>&1; log "BT group $g exit $?"
done
log "SciBmad tests"; ( cd "$SB/test" && timed sb "${JL[@]}" -e "using Test; @testset \"SciBmad\" begin include(\"$SB/test/runtests.jl\") end" ) \
  > "$RESULTS/sb.log" 2>&1; log "SciBmad exit $?"
log "workload"; timed wl "${JL[@]}" "$A/suites/wl.jl" > "$RESULTS/wl.log" 2>&1; log "workload exit $?"
if [ "$SUITE_BT" = r6 ]; then
  P=$BTD/test
  sed 's/^foreach(include, TEST_FILES)$/include(ENV["PERF_FILE"])/' "$P/runtests.jl" > "$P/perfrun.jl"
  grep -q 'PERF_FILE' "$P/perfrun.jl" || log "perfrun.jl: replacement FAILED"
  sed -e '/^  allocs = Dict(name => allocations(bl, 1; kw...) for (name, bl, kw) in cases)$/a\
  println("ALLOCS N=1 ", sort(collect(allocs))); println("ALLOCS N=100 ", sort([name => allocations(bl, 100; kw...) for (name, bl, kw) in cases]))' \
      -e '/^  @test prepared_allocations(100) == prepared_allocations(1)$/i\
  println("PREPARED N=1 ", prepared_allocations(1), " N=100 ", prepared_allocations(100))' \
      -e '/^    @test ramp_allocations(100) == ramp_allocations(1)$/i\
    println("RAMP upd=", upd, " N=1 ", ramp_allocations(1), " N=100 ", ramp_allocations(100))' \
      "$P/performance_test.jl" > "$P/perf_local.jl"
  sed 's/local b = /b = /' "$P/perf_local.jl" > "$P/perf_nolocal.jl"
  log "perf_local: $(grep -c 'ALLOCS\|PREPARED\|RAMP' "$P/perf_local.jl") probes, $(grep -c 'local b' "$P/perf_local.jl") local b; perf_nolocal: $(grep -c 'local b' "$P/perf_nolocal.jl") local b"
  for v in local nolocal local; do # (local twice: run-to-run determinism of the counts)
    log "perf $v"; PERF_FILE=perf_$v.jl jl -e "using Test; include(\"$P/perfrun.jl\")" >> "$RESULTS/perf-$v.log" 2>&1
    log "perf $v exit $?"
  done
  grep -h "ALLOCS\|PREPARED\|RAMP\|Performance " "$RESULTS"/perf-*.log | cut -c1-300
fi
{ for f in "$RESULTS/vecmath.log" "$RESULTS"/bt-*.log "$RESULTS/sb.log"; do echo "## $f"; grep -A12 "Test Summary" "$f" | grep -E "^(Test Summary|BT|SciBmad|  [A-Za-z])" | head -40; done
  grep -h "WORKLOAD\|workload statements" "$RESULTS/wl.log"; } > "$RESULTS/summary.txt"
cat "$RESULTS/summary.txt" | head -60
log done
