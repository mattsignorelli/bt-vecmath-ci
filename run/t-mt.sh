#!/bin/bash
#SBATCH -A m5089 -C cpu -q regular -N 1 --exclusive -t 01:00:00 -J r7-mt -o out/%x-%j.out
# Multithreaded prepared track! (mt.jl: ESR 2 turns and "bend Exact he e05" 223 turns, 4003
# particles F64/F32, n_chunks 1, 4, 8), julia -t 8 on cores 8-15 (one Zen 3 CCD), main r6 r6est
# alternated, 3 rounds. Writes $W/res/mt-$JV.txt and the final coordinates $W/res/mt-<v>-r<k>-$JV.jls.
set -u
S=${S:-$SCRATCH/vecport/r7/e}; source $S/common.sh; hdr
O=$W/res/mt-$JV.txt; ROUNDS=${ROUNDS:-3}; ARGS_MT="4003 2 223"
[ $SMOKE = 1 ] && { ROUNDS=1; ARGS_MT="203 1 5"; }
for k in $(seq $ROUNDS); do for i in 0 1 2; do v=${VARIANTS[$(( (i + k) % 3 ))]}
  PFX="$PIN8" jl $v -t 8 $S/mt.jl "$v-r$k" $W/res/mt-$v-r$k-$JV.jls $ARGS_MT 2>&1 | tee -a $W/res/mt-full-$JV.log | grep '^MT\|^INFO\|ERROR\|rror:'
done; done | tee -a $O
date
