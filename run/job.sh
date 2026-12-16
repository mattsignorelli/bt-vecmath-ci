#!/bin/bash
# c7: attribution of r6's extra full-width sin/cos/sincos instructions (mech-8's callgrind setup,
# vg.sh stage D). Variants: main (BT 44385db, SMF; its HostCPUFeatures following the CPU valgrind
# reports), r6 (trees/bt-r6), r6-noblend, r6-nocheck, r6-neither (trees/bt-r6 + run/vecmath-*.jl).
# Cells and n_turns as mech-8 (nt.txt of run 49865621755, not recalibrated).
set -u
R=$RESULTS; mkdir -p $R; RUN=$(pwd)/run; T=$RUNNER_TEMP; JL="julia --startup-file=no -t 1"
PI=--pkgimages=no
log() { echo "== $(date +%T) $*" | tee -a $R/stages.txt; }
lscpu > $R/lscpu.txt; grep -m1 "model name" /proc/cpuinfo > $R/cpu-model.txt
CELLS=("sagan_zeroL|F64 1000 false" "time sin cos exp|F64 1000 false" "time sin cos exp|F32 1000 false"
       "bend BK he cylF|F32 1000 false")
printf '%s\n' "NT sagan_zeroL|F64 1000 false 1461" "NT time sin cos exp|F64 1000 false 78" \
  "NT time sin cos exp|F32 1000 false 205" "NT bend BK he cylF|F32 1000 false 553" > $R/nt.txt
VARS="main r6 r6-noblend r6-nocheck r6-neither"
log apt; (sudo apt-get update -qq && sudo apt-get install -y -qq valgrind) > $R/apt.log 2>&1 &
log A envs
for v in noblend nocheck neither; do bash ci/variant.sh $RUN/vecmath-r6-$v.jl $T/bt-r6-$v >> $R/stages.txt; done
declare -A BT=([main]=main [r6]=trees/bt-r6 [r6-noblend]=$T/bt-r6-noblend [r6-nocheck]=$T/bt-r6-nocheck
               [r6-neither]=$T/bt-r6-neither)
(env -u JULIA_CPU_TARGET SRC=$T/src-main bash ci/mkenv.sh $T/env-main main > $R/build-main.log 2>&1
 echo "env main exit $?" >> $R/stages.txt)
for v in r6 r6-noblend r6-nocheck r6-neither; do
  (env -u JULIA_CPU_TARGET SRC=$T/src-$v bash ci/mkenv.sh $T/env-$v ${BT[$v]} > $R/build-$v.log 2>&1
   echo "env $v exit $?" >> $R/stages.txt) &
done; wait
md5sum $T/bt-*/src/utils/vecmath.jl trees/bt-r6/src/utils/vecmath.jl $RUN/vecmath-*.jl >> $R/stages.txt
for v in noblend nocheck neither; do echo "--- diff r6 $v"; diff trees/bt-r6/src/utils/vecmath.jl $T/bt-r6-$v/src/utils/vecmath.jl; done > $R/diffs.txt
# HostCPUFeatures a direct dependency with allow_runtime_invalidation in every env (as mech-8's hcf)
for v in $VARS; do
  JULIA_PKG_PRECOMPILE_AUTO=0 julia --startup-file=no --project=$T/env-$v -e 'using Pkg; Pkg.add("HostCPUFeatures")' >> $R/hcf.log 2>&1
  printf '[HostCPUFeatures]\nallow_runtime_invalidation = true\n' >> $T/env-$v/LocalPreferences.toml
  echo "hcf $v: $(tr '\n' ' ' < $T/env-$v/LocalPreferences.toml)" >> $R/stages.txt; done
wait; valgrind --version >> $R/stages.txt
gcc -O1 -shared -fPIC -o $T/libvg.so $RUN/vg.c >> $R/stages.txt 2>&1; export LIBVG=$T/libvg.so
log warm
for v in $VARS; do s=$SECONDS; $JL $PI --project=$T/env-$v -e \
  'using BeamTracking, Beamlines, SIMD, Random, Printf, Libdl, InteractiveUtils, HostCPUFeatures' \
  > $R/warm-$v.log 2>&1; echo "warm $v exit $? $((SECONDS-s)) s" >> $R/stages.txt; done
VG="valgrind --tool=callgrind --instr-atstart=no --collect-atstart=no --smc-check=all-non-file --error-limit=no"
VN="valgrind --tool=none --smc-check=all-non-file"
s=$SECONDS; timeout 20m $VN $JL $PI --project=$T/env-main -e \
  'using HostCPUFeatures; println("SMOKE ", Sys.CPU_NAME, " ", unsafe_string(Base.JLOptions().cpu_target), " pvw64 ", pick_vector_width(Float64), " fma ", fma_fast())' > $R/smoke.log 2>&1
echo "smoke exit $? $((SECONDS-s)) s $(grep SMOKE $R/smoke.log)" >> $R/stages.txt
export R RUN T JL PI VG
runc() { IFS=/ read v c r k <<< "$1"; name=${c%%|*}; set -- ${c#*|}; e=$T/env-$v
  nt=$(grep -F "NT $c " $R/nt.txt | awk '{print $NF}'); nt=$(( (${nt:-40} + 3) / 4 ))
  tag=$(echo "$name-$1-$2-$3" | tr -d ' '); o=$R/cg/$v/$tag-R$r-$k; mkdir -p $o; t0=$SECONDS
  timeout 75m $VG --callgrind-out-file=$o/cg.out $JL --gcthreads=1 $PI --project=$e $RUN/tkern.jl \
    "$name" $1 $2 $3 $nt cg$r > $o/log.txt 2>&1; x=$?
  ir=$(for f in $o/cg.out*; do grep -q "Client Request: kernel" $f && grep -m1 '^summary:\|^totals:' $f; done | awk '{print $2}' | head -1)
  echo "CG $v $tag nt $nt R $r run $k Ir ${ir:--} exit $x $((SECONDS-t0)) s | $(grep -h '^TK\|^INFO\|^HASH' $o/log.txt | tr '\n' ' ')"
  rm -f $o/cg.out*; }
export -f runc
log D counts
{ for v in main r6; do echo "$v/${CELLS[0]}/2/1"; echo "$v/${CELLS[0]}/2/2"; done
  for v in main r6 r6-neither; do echo "$v/${CELLS[0]}/4/1"; done
  for v in r6-noblend r6-nocheck r6-neither; do echo "$v/${CELLS[0]}/2/1"; done
  for c in "${CELLS[@]:1}"; do for v in $VARS; do echo "$v/$c/2/1"; done; done
  for v in main r6; do echo "$v/${CELLS[2]}/2/2"; done; } > $R/cg-jobs.txt
xargs -P 4 -I{} bash -c 'runc "{}"' < $R/cg-jobs.txt > $R/counts.txt 2>&1
log done
