#!/bin/bash
# mech static: code shape of the loss cells and of the 22 functions, for Perlmutter's CPU (Zen 3,
# AVX2): -C znver3 (HostCPUFeatures of main then frozen at znver3: AVX2, FMA) and
# --pkgimages=no (no native code in the caches, so no clone matching against the runner's CPU).
source run/common.sh
# (JULIA_CPU_TARGET only sets the target of package images, not the JIT's: -C in JL)
JL="$JL -C znver3"; PI=--pkgimages=no; export PI JL
log A envs; mkenvs; log warm; warm
# B. code shape per cell and variant (mech.jl)
log B mech
jobs_b() { for v in $VARS; do for c in "${CELLS[@]}"; do echo "$v/$c"; done; done; }
runb() { v=${1%%/*}; c=${1#*/}; name=${c%%|*}; set -- ${c#*|}; read e s < <(envof $v)
  tag=$(echo "$name-$1-$2-$3" | tr -d ' '); o=$R/mech/$v/$tag; mkdir -p $o
  timeout 30m $JL $PI --project=$e $RUN/mech.jl $o "$name" $1 $2 $3 $s > $o/log.txt 2>&1; echo "mech $v $tag exit $?"; }
export -f runb envof
jobs_b | xargs -P 4 -I{} bash -c 'runb "{}"' >> $R/stages.txt 2>&1
for d in $R/mech/*/*/; do echo "$d $(grep -h '^MECH\|^TOTAL' $d/log.txt | tr '\n' ' ')"; done > $R/mech-summary.txt
for c in $R/mech/main/*/; do tag=$(basename $c); for v in $VARS; do [ $v = main ] && continue
  n=0; m=0; for f in $c/asm/*.s; do g=$R/mech/$v/$tag/asm/$(basename $f); [ -f $g ] || { m=$((m+1)); continue; }
    cmp -s $f $g || n=$((n+1)); done
  echo "ASMDIFF $tag $v vs main: $n differ, $m missing, $(ls $R/mech/$v/$tag/asm 2>/dev/null | wc -l) units"
done; done >> $R/mech-summary.txt
# C. the 22 functions: native code (fun22.jl, no timing here)
log C fun22
for v in main r5 fmaonly r6 r6inl; do
  $JL $PI --project=$T/env-$v $RUN/fun22.jl $R/fun22/$v > $R/fun22-$v.log 2>&1; echo "fun22 $v exit $?" >> $R/stages.txt; done
for v in r6inl r5 fmaonly main; do for f in $R/fun22/r6/*.s; do
  cmp -s $f $R/fun22/$v/$(basename $f) && echo "SAME $(basename $f) r6 $v" || echo "DIFF $(basename $f) r6 $v"
done; done > $R/fun22-cmp.txt
log done
