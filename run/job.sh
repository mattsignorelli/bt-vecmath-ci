#!/bin/bash
# mech round 3: is the native loss of the narrow (remainder) lanes Horner's latency? AVX2 code
# (-C haswell, --pkgimages=no; main's and SIMDMathFunctions' HostCPUFeatures follow it: hcf), as
# on Perlmutter's Zen 3. Variants: main, r6, r6smf (r6 + all SIMDMathFunctions), r6 + SLEEF for
# one group of functions only (swT sin,cos,sincos; swA asin,acos,atan; swH exp,sinh,cosh,tanh,log),
# r6est (r6 + Estrin for <= 32-byte vectors at SLEEFPirates' estrin sites, job3/vecmath-r6est.jl).
#  S: native code (fun4.jl) r6 vs r6est; B: bitwise, functions (bit.jl, cmp.jl) and kernels
#  (tkern3.jl dump); E: timing (3 rounds, rotated order); L: latency (lat.jl).
set -u
R=$RESULTS; mkdir -p $R; RUN=$(pwd)/run; T=$RUNNER_TEMP
JL="julia --startup-file=no -t 1 -C haswell --pkgimages=no"
log() { echo "== $(date +%T) $*" | tee -a $R/stages.txt; }
lscpu > $R/lscpu.txt; grep -m1 "model name" /proc/cpuinfo > $R/cpu-model.txt
log A envs
bash ci/variant.sh $RUN/vecmath-r6est.jl $T/bt-r6est >> $R/stages.txt
(env -u JULIA_CPU_TARGET SRC=$T/src-main bash ci/mkenv.sh $T/env-main main > $R/build-main.log 2>&1; echo "env main exit $?" >> $R/stages.txt)
(env -u JULIA_CPU_TARGET SRC=$T/src-r6 bash ci/mkenv.sh $T/env-r6 trees/bt-r6 > $R/build-r6.log 2>&1; echo "env r6 exit $?" >> $R/stages.txt) &
(env -u JULIA_CPU_TARGET SRC=$T/src-r6est bash ci/mkenv.sh $T/env-r6est $T/bt-r6est > $R/build-r6est.log 2>&1; echo "env r6est exit $?" >> $R/stages.txt) &
wait
md5sum $T/bt-r6est/src/utils/vecmath.jl trees/bt-r6/src/utils/vecmath.jl >> $R/stages.txt
for v in main r6; do   # hcf: HostCPUFeatures follows the JIT target (-C haswell)
  JULIA_PKG_PRECOMPILE_AUTO=0 julia --startup-file=no --project=$T/env-$v -e 'using Pkg; Pkg.add("HostCPUFeatures")' >> $R/hcf.log 2>&1
  printf '[HostCPUFeatures]\nallow_runtime_invalidation = true\n' >> $T/env-$v/LocalPreferences.toml; done
log warm
for v in main r6 r6est; do s=$SECONDS
  $JL --project=$T/env-$v -e 'using BeamTracking, Beamlines, SIMD, Random, Printf, BenchmarkTools, SIMDMathFunctions, InteractiveUtils' > $R/warm-$v.log 2>&1
  echo "warm $v exit $? $((SECONDS-s)) s" >> $R/stages.txt; done
$JL --project=$T/env-main -e 'using HostCPUFeatures; println("HCF ", Sys.CPU_NAME, " pvw64 ", pick_vector_width(Float64), " fma ", fma_fast())' >> $R/stages.txt 2>&1
log S code
for v in r6 r6est; do $JL --project=$T/env-$v $RUN/fun4.jl $R/fun4/$v > $R/fun4-$v.log 2>&1; echo "fun4 $v exit $?" >> $R/stages.txt; done
for f in $R/fun4/r6/*.s; do cmp -s $f $R/fun4/r6est/$(basename $f) && echo "SAME $(basename $f)" || echo "DIFF $(basename $f)"; done > $R/fun4-cmp.txt
log B bitwise
$JL --project=$T/env-r6 $RUN/bit.jl $T/bit/r6 vm > $R/bit-r6.log 2>&1
$JL --project=$T/env-r6 $RUN/bit.jl $T/bit/r6b vm > $R/bit-r6b.log 2>&1
$JL --project=$T/env-r6 $RUN/bit.jl $T/bit/smf smf > $R/bit-smf.log 2>&1
$JL --project=$T/env-r6est $RUN/bit.jl $T/bit/r6est vm > $R/bit-r6est.log 2>&1
for p in "r6 r6b" "r6est r6" "r6est smf" "r6 smf"; do set -- $p
  $JL --project=$T/env-r6 $RUN/cmp.jl $T/bit/$1 $T/bit/$2 "$1-$2" >> $R/bitcmp.txt 2>&1; done
KC=("bend Exact he|F64 4 false" "bend BK he cylF|F64 4 false" "implicit potential|F64 4 false"
    "sagan_zeroL|F64 1000 false" "time sin cos exp|F64 1000 false" "bend BK he cylF|F64 7 false"
    "quad MK strong|F32 1000 true")
for c in "${KC[@]}"; do set -- ${c#*|}; tag=$(echo "${c%%|*}-$1-$2-$3" | tr -d ' ')
  for v in r6/- r6b/- r6est/- r6smf/smf; do e=${v%%/*}; e=${e%b}; e=${e%smf}; [ $v = r6smf/smf ] && e=r6
    echo "$tag ${v%%/*} $($JL --project=$T/env-$e $RUN/tkern3.jl "${c%%|*}" $1 $2 $3 20 dump ${v#*/} $T/kd-$tag-${v%%/*}.bin 2>&1 | grep '^TK\|ERROR' | tr '\n' ' ')"
  done
  for p in "r6 r6b" "r6est r6" "r6est r6smf" "r6 r6smf"; do set -- $p
    cmp -s $T/kd-$tag-$1.bin $T/kd-$tag-$2.bin && echo "KBIT $tag $1 $2 SAME" || echo "KBIT $tag $1 $2 DIFF $(cmp -l $T/kd-$tag-$1.bin $T/kd-$tag-$2.bin 2>/dev/null | wc -l) bytes"; done
done > $R/kbit.txt 2>&1
log E timing
CELLS=("sagan_zeroL|F64 1000 false" "time sin cos exp|F64 1000 false" "time sin cos exp|F32 1000 false"
       "bend BK he cylF|F32 1000 false" "bend Exact he|F64 4 false" "bend BK he cylF|F64 4 false"
       "implicit potential|F64 4 false" "drift|F64 4 false")
V=("main -" "r6 -" "r6 smf" "r6est -" "r6 smf:sin,cos,sincos" "r6 smf:asin,acos,atan" "r6 smf:exp,sinh,cosh,tanh,log")
for c in "${CELLS[@]}"; do set -- ${c#*|}
  echo "NT ${c} $($JL --project=$T/env-main $RUN/tkern3.jl "${c%%|*}" $1 $2 $3 10 calib - 2>&1 | grep '^NT' | cut -d' ' -f2)" >> $R/nt.txt; done
for k in 1 2 3; do for c in "${CELLS[@]}"; do set -- ${c#*|}; nt=$(grep -F "NT $c " $R/nt.txt | awk '{print $NF}')
  for i in 0 1 2 3 4 5 6; do read e s <<< "${V[$(( (i + k + ${#c}) % 7 ))]}"
    echo "round $k $e $s $($JL --project=$T/env-$e $RUN/tkern3.jl "${c%%|*}" $1 $2 $3 ${nt:-100} time $s 2>&1 | grep '^TK\|ERROR' | tr '\n' ' ')"
done; done; done >> $R/timing.txt
log L latency
for k in 1 2 3; do for v in main r6 r6est; do
  $JL --project=$T/env-$v $RUN/lat.jl > $R/lat-$v-$k.log 2>&1; echo "lat $v $k exit $?" >> $R/stages.txt; done; done
log done
