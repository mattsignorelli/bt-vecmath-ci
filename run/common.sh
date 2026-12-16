# Sourced by static.sh, counts.sh, time.sh (run by run.yml from the repo root).
set -u
R=$RESULTS; mkdir -p $R; RUN=$(pwd)/run; T=$RUNNER_TEMP; JL="julia --startup-file=no -t 1"
log() { echo "== $(date +%T) $*" | tee -a $R/stages.txt; }
lscpu > $R/lscpu.txt; grep -m1 "model name" /proc/cpuinfo > $R/cpu-model.txt
CELLS=("sagan_zeroL|F64 1000 false" "time sin cos exp|F64 1000 false" "time sin cos exp|F32 1000 false"
       "bend BK he cylF|F32 1000 false" "bend Exact he|F64 4 false" "bend BK he cylF|F64 4 false"
       "drift|F64 4 false" "implicit potential|F64 4 false" "quad MK strong|F32 1000 true")
VARS="main r6smf r6 r6inl r5 fmaonly"
# envs: main (BT 44385db), r6 (trees/bt-r6), r6inl, r5, fmaonly (trees/bt-r6 with vecmath.jl swapped).
# The first is built alone (package downloads), the others 4 at a time, each with its own clones.
mkenvs() {
  bash ci/variant.sh $RUN/vecmath-r6inl.jl $T/bt-r6inl
  for v in r5 fmaonly; do bash ci/variant.sh vecmath/vecmath-$v.jl $T/bt-$v; done
  declare -A BT=([main]=main [r6]=trees/bt-r6 [r6inl]=$T/bt-r6inl [r5]=$T/bt-r5 [fmaonly]=$T/bt-fmaonly)
  (env -u JULIA_CPU_TARGET SRC=$T/src-main bash ci/mkenv.sh $T/env-main main > $R/build-main.log 2>&1
   echo "env main exit $?" >> $R/stages.txt)
  for v in r6 r6inl r5 fmaonly; do
    (env -u JULIA_CPU_TARGET SRC=$T/src-$v bash ci/mkenv.sh $T/env-$v ${BT[$v]} > $R/build-$v.log 2>&1
     echo "env $v exit $?" >> $R/stages.txt) &
  done; wait
  md5sum $T/bt-*/src/utils/vecmath.jl trees/bt-r6/src/utils/vecmath.jl >> $R/stages.txt
}
# "<env dir> <smf flag>" of a variant (r6smf: the r6 env with SIMDMathFunctions loaded first; its
# Vec{N,Float64/32} methods are more specific than VecMath's: main's vector math, r6's launch!)
envof() { case $1 in r6smf) echo "$T/env-r6 smf";; *) echo "$T/env-$1 -";; esac; }
# Warm-up per env (the caches of the current JULIA_CPU_TARGET and flags $PI), serially
warm() { for v in main r6 r6inl r5 fmaonly; do
  s=$SECONDS; $JL $PI --project=$T/env-$v -e \
    'using BeamTracking, Beamlines, SIMD, Random, Printf, Libdl, InteractiveUtils, BenchmarkTools, SIMDMathFunctions' \
    > $R/warm-$v.log 2>&1; echo "warm $v exit $? $((SECONDS-s)) s" >> $R/stages.txt; done; }
# Cell n_turns: one calibration on main (one track! of about 20 ms)
declare -A NTC
calib() { for c in "${CELLS[@]}"; do set -- ${c#*|}
  NTC[$c]=$($JL $PI --project=$T/env-main $RUN/tkern.jl "${c%%|*}" $1 $2 $3 10 calib 2>&1 | grep '^NT' | cut -d' ' -f2)
  echo "NT ${c} ${NTC[$c]}" >> $R/nt.txt; done; }
# main and r6 (r6smf) envs: HostCPUFeatures a direct dependency with allow_runtime_invalidation, so
# that its CPU features follow the JIT target (-C <cpu>: make_generic; under valgrind: the CPU that
# valgrind reports) instead of staying at the runner's AVX-512 (without it, -C znver3 gave 16-byte
# registers, pick_vector_width(Float64) = 2, and native code under valgrind failed: LLVM ERROR)
hcf() { for v in main r6; do
  JULIA_PKG_PRECOMPILE_AUTO=0 julia --startup-file=no --project=$T/env-$v -e 'using Pkg; Pkg.add("HostCPUFeatures")' >> $R/hcf.log 2>&1
  printf '[HostCPUFeatures]\nallow_runtime_invalidation = true\n' >> $T/env-$v/LocalPreferences.toml
  echo "hcf $v: $(tr '\n' ' ' < $T/env-$v/LocalPreferences.toml)" >> $R/stages.txt; done; }
export R RUN T JL
