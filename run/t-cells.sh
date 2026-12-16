#!/bin/bash
#SBATCH -A m5089 -C cpu -q regular -N 1 --exclusive -t 02:00:00 -J r7-cells -o out/%x-%j.out
# Single-thread timing of the cells in cells.txt (cov cells with surviving particles, ESR prepared
# track! F64 and F32, 1000 particles): main, r6, r6est alternated in fresh processes, order
# rotated per round and cell, 3 rounds (ROUNDS), core 8; tk.jl "time" (@belapsed samples=7
# evals=1 of one track! of the fixed n_turns). Writes $W/res/cells-$JV.txt (lines "round k
# <variant> TK ...").
set -u
S=${S:-$SCRATCH/vecport/r7/e}; source $S/common.sh; hdr
O=$W/res/cells-$JV.txt; ROUNDS=${ROUNDS:-3}; [ $SMOKE = 1 ] && ROUNDS=1
mapfile -t CELLS < <(grep -v '^#' $S/cells.txt)
for k in $(seq $ROUNDS); do for c in "${CELLS[@]}"; do set -- ${c#*|}; nt=$4
  [ $SMOKE = 1 ] && nt=$(( nt/100 > 0 ? nt/100 : 1 ))
  for i in 0 1 2; do v=${VARIANTS[$(( (i + k + ${#c}) % 3 ))]}
    echo "round $k $v $(PFX="$PIN1" jl $v -t 1 $S/tk.jl "${c%%|*}" $1 $2 $3 $nt time 2>&1 | tee -a $W/res/cells-full-$JV.log | grep '^TK\|ERROR' | tr '\n' ' ')"
  done; done; done | tee -a $O
date
