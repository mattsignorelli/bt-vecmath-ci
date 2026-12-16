#!/bin/bash
# Audit item 6 (indicative: shared VMs): compile cost main vs r6 vs pc vs r6inl. pc = vecmath-pc.jl
# = r5 + the precompile block (31109bb1); r6inl = r6 with the Base methods calling
# _f(x, Val(false)) inline instead of the @noinline nofma (mech's vecmath-r6inl.jl, 940d20e5):
# r6 vs r6inl is the cost of nofma.
# Each variant in its own depot (so its compiled/ holds only its caches): mkenv (Pkg.precompile,
# workload off), .so sizes; then 3 rounds alternated (order reversed in round 2), fresh processes:
# first calls (first.jl: load, first and second call of track F64/F32, prepared track!, twiss on
# the ESR; "Precompiling" in the output would mean a stale cache), then Base.compilecache of
# BeamTracking (wall, peak RSS, .so size).
source run/audit/common.sh
bash ci/variant.sh vecmath/vecmath-pc.jl "$T/bt-pc" | tee -a "$RESULTS/steps.txt"
log "r6inl = r6 without the @noinline nofma wrapper (mech; 940d20e5): $(diff vecmath/vecmath-r6.jl "$A/compile/vecmath-r6inl.jl" | grep -c '^[<>]') lines differ (expect 7)"
bash ci/variant.sh "$A/compile/vecmath-r6inl.jl" "$T/bt-r6inl" | tee -a "$RESULTS/steps.txt"
declare -A SRCT=([r6]=$PWD/trees/bt-r6 [main]=main [pc]=$T/bt-pc [r6inl]=$T/bt-r6inl)
for v in main r6 pc r6inl; do
  log "mkenv $v"; ( export JULIA_DEPOT_PATH="$T/d-$v"
    timed mkenv-$v bash ci/mkenv.sh "$T/env-$v" "${SRCT[$v]}" > "$RESULTS/mkenv-$v.log" 2>&1 ) || { tail -30 "$RESULTS/mkenv-$v.log"; exit 1; }
  ls -l "$T"/d-$v/compiled/v*/{BeamTracking,BeamTrackingBeamlinesExt,SciBmad}/*.so 2>&1 | awk -v v=$v '{print "SO", v, $5, $NF}' | tee -a "$RESULTS/steps.txt"
done
SB=${SRC:-$T/src}/SciBmad/julia
CC='id = Base.identify_package("BeamTracking"); t = @elapsed p = Base.compilecache(id)
so = p isa Tuple ? p[2] : nothing; println("COMPILECACHE ", round(t; digits=1), " s so ", so === nothing ? 0 : filesize(so))'
# first calls first: compilecache replaces BeamTracking's cache, after which SciBmad's is stale
for r in 1 2 3; do
  VS="main r6 pc r6inl"; [ $r = 2 ] && VS="r6inl pc r6 main"
  for v in $VS; do for m in f64 f32 prep twiss; do
    JULIA_DEPOT_PATH="$T/d-$v" julia --project="$T/env-$v" "$A/compile/first.jl" $m "$SB" 2>&1 |
      grep -E "FIRST|rror|Precompiling" | head -3 | sed "s/^/r$r $v /" | tee -a "$RESULTS/compile.txt"
  done; done
done
for r in 1 2 3; do
  VS="main r6 pc r6inl"; [ $r = 2 ] && VS="r6inl pc r6 main"
  for v in $VS; do
    ( export JULIA_DEPOT_PATH="$T/d-$v"; timed "cc-$v-r$r" julia --project="$T/env-$v" -e "$CC" ) 2>&1 |
      grep COMPILECACHE | sed "s/^/r$r $v /" | tee -a "$RESULTS/compile.txt"
  done
done
unset JULIA_DEPOT_PATH
grep -E "^cc-|^mkenv-" "$RESULTS/time.txt"
log done
