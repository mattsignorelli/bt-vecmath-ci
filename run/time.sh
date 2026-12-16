#!/bin/bash
# mech timing (indicative: shared VM): every variant x loss cell in a fresh process, 3 rounds,
# variants in a rotated order per round and cell; n_turns per cell from one calibration on main.
# TGT unset: native code (pkgimages); TGT=haswell: AVX2 code like Perlmutter's (--pkgimages=no).
# Then the 22 functions per call (fun22.jl time), 3 rounds.
source run/common.sh
PI=; [ -n "${TGT:-}" ] && { export JULIA_CPU_TARGET=$TGT; PI=--pkgimages=no; }; export PI
log "A envs target ${TGT:-native}"; mkenvs; log warm; warm
log calib; calib
log E timing
V=($VARS)
for k in 1 2 3; do for c in "${CELLS[@]}"; do set -- ${c#*|}; for i in 0 1 2 3 4 5; do
  v=${V[$(( (i + k + ${#c}) % 6 ))]}; read e s < <(envof $v); nt=$(grep -F "NT $c " $R/nt.txt | awk '{print $NF}')
  echo "round $k $v $($JL $PI --project=$e $RUN/tkern.jl "${c%%|*}" $1 $2 $3 ${nt:-100} time $s 2>&1 | grep '^TK\|^INFO\|ERROR' | tr '\n' ' ')"
done; done; done >> $R/timing.txt
log C fun22 time
for k in 1 2 3; do for v in r6 r6inl r5 main; do
  $JL $PI --project=$T/env-$v $RUN/fun22.jl $T/f22t-$v time > $R/fun22-time-$v-$k.log 2>&1
done; done
log done
