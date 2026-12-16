#!/bin/bash
#SBATCH -A m5089 -C cpu -q regular -N 1 --exclusive -t 01:30:00 -J r7-perf -o out/%x-%j.out
# User-space instruction and cycle counts (perf stat) of R=5 track! calls of each cell of
# cells.txt (counters on only around the calls: --control fifo, tk.jl mode 5), main r6 r6est,
# 2 rounds, core 8. Without --control support: R=1 and R=6 processes, the difference / 5.
# Writes $W/res/perf-$JV.txt (lines "PERF <variant> <cell> ... <count>,<event> ...").
set -u
S=${S:-$SCRATCH/vecport/r7/e}; source $S/common.sh; hdr
O=$W/res/perf-$JV.txt; EV=${PERF_EVENTS:-instructions:u,cycles:u}; T=$(mktemp -d)
PS="perf stat"; command -v perf > /dev/null ||
  { [ $SMOKE = 1 ] || { echo "no perf"; exit 1; }; PS=; echo "SMOKE: no perf, Julia part only"; }
perf --version; perf stat -x, -e $EV true > $T/probe.txt 2>&1; cat $T/probe.txt
if grep -q "not supported\|not counted\|<not" $T/probe.txt || ! grep -q "," $T/probe.txt; then
  [ $SMOKE = 1 ] || { echo "no counters for $EV"; exit 1; }
  EV=task-clock; echo "SMOKE: counters unavailable, software event $EV (protocol check only)"; fi
CTL=1; [ -z "$PS" ] && CTL=0; touch $T/p.txt; rm -f $T/c $T/a; mkfifo $T/c $T/a
timeout 30 perf stat -x, -e $EV --delay=-1 --control fifo:$T/c,$T/a -o $T/p.txt true > /dev/null 2>&1 || CTL=0
echo "perf --control: $CTL; events $EV" | tee -a $O
mapfile -t CELLS < <(grep -v '^#' $S/cells.txt); NR=2
[ $SMOKE = 1 ] && { NR=1; CELLS=("${CELLS[0]}" "${CELLS[-1]}"); }
for k in $(seq $NR); do for c in "${CELLS[@]}"; do set -- ${c#*|}; nt=$4; name=${c%%|*}
  [ $SMOKE = 1 ] && nt=$(( nt/100 > 0 ? nt/100 : 1 ))
  for v in ${VARIANTS[@]}; do
    if [ $CTL = 1 ]; then rm -f $T/c $T/a; mkfifo $T/c $T/a
      PFX="env PERF_CTL=$T/c:$T/a perf stat -x, -e $EV -o $T/p.txt --delay=-1 --control fifo:$T/c,$T/a $PIN1" \
        jl $v -t 1 $S/tk.jl "$name" $1 $2 $3 $nt 5 > $T/o.txt 2>&1
      echo "PERF $v $name $1 N$2 spin$3 nt$nt R5 round$k $(grep -v '^#' $T/p.txt | grep . | cut -d, -f1,3 | tr '\n' ' ') $(grep -o 'alive.*\|ERROR.*' $T/o.txt | head -n 1)"
    else for R in 1 6; do
      PFX="${PS:+$PS -x, -e $EV -o $T/p.txt} $PIN1" jl $v -t 1 $S/tk.jl "$name" $1 $2 $3 $nt $R > $T/o.txt 2>&1
      echo "PERFDIFF $v $name $1 N$2 spin$3 nt$nt R$R round$k $(grep -v '^#' $T/p.txt | grep . | cut -d, -f1,3 | tr '\n' ' ') $(grep -o 'alive.*\|ERROR.*' $T/o.txt | head -n 1)"
    done; fi
  done; done; done | tee -a $O
rm -rf $T; date
