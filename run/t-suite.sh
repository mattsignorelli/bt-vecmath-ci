#!/bin/bash
#SBATCH -A m5089 -C cpu -q regular -N 1 --exclusive -t 02:30:00 -J r7-suite -o out/%x-%j.out
# SciBmad's benchmark SUITE (fab8be7: twiss esr, esr chrom=2, FODO order 2 / spin / parametric,
# find_closed_orbit esr, track esr, dynamic_aperture esr) A/B in steady state (suite.jl, SEC s of
# back-to-back samples per benchmark, GC time and pauses): main r6 r6est alternated in fresh
# processes, order rotated, 3 rounds, core 8, 1 thread. Writes $W/res/suite-$JV.txt.
set -u
S=${S:-$SCRATCH/vecport/r7/e}; source $S/common.sh; hdr
O=$W/res/suite-$JV.txt; ROUNDS=${ROUNDS:-3}; SEC=${SEC:-20}
[ $SMOKE = 1 ] && { ROUNDS=1; SEC=0.5; }
for k in $(seq $ROUNDS); do for i in 0 1 2; do v=${VARIANTS[$(( (i + k) % 3 ))]}
  PFX="$PIN1" jl $v -t 1 $S/suite.jl "$v-r$k" $SEC 2>&1 | tee -a $W/res/suite-full-$JV.log | grep '^SUITE\|^INFO\|ERROR\|rror:'
done; done | tee -a $O
date
