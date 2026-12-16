#!/bin/bash
# r7/e validation on a runner: (1) envs main, r6, r6est; (2) n_turns of ~20 ms per cell (main,
# tk.jl calib, sequential); (3) alive counts after nt and 3 nt of the old, new and neighbouring
# cells, main and r6; (4) the NERSC scripts t-cells, t-perf, t-suite, t-mt in SMOKE mode (tiny
# sizes, 1 round) on all three variants, with the calibrated n_turns.
set -u
R=$RESULTS; mkdir -p $R; RUN=$(pwd)/run; T=$RUNNER_TEMP
export S=$T/nersc; mkdir -p $S; cp $RUN/{cells.jl,cells.txt,tk.jl,suite.jl,mt.jl,cmp-mt.jl,common.sh,t-*.sh,vecmath-r6est.jl} $S/
export TK_CELLS=$RUN/scan.jl
log() { echo "== $(date +%T) $*" | tee -a $R/stages.txt; }
lscpu > $R/lscpu.txt
log A envs
md5sum $S/vecmath-r6est.jl trees/bt-r6/src/utils/vecmath.jl >> $R/stages.txt
bash ci/variant.sh $S/vecmath-r6est.jl $T/bt-r6est >> $R/stages.txt
(SRC=$T/src-main bash ci/mkenv.sh $T/env-main main > $R/build-main.log 2>&1; echo "env main exit $?" >> $R/stages.txt) &
(SRC=$T/src-r6 bash ci/mkenv.sh $T/env-r6 trees/bt-r6 > $R/build-r6.log 2>&1; echo "env r6 exit $?" >> $R/stages.txt) &
(SRC=$T/src-r6est bash ci/mkenv.sh $T/env-r6est $T/bt-r6est > $R/build-r6est.log 2>&1; echo "env r6est exit $?" >> $R/stages.txt) &
wait
JL() { local v=$1; shift; julia --startup-file=no --project=$T/env-$v "$@"; }
for v in main r6 r6est; do echo "$v: $(JL $v -e 'using SciBmad; BT = SciBmad.BeamTracking; println(pathof(BT), " VecMath ", isdefined(BT, :VecMath), " SMF loaded ", any(m -> nameof(m) === :SIMDMathFunctions, values(Base.loaded_modules)))' 2>&1 | tail -n 1)" >> $R/stages.txt; done
# cells: timed (cells.txt), old, neighbours
OLD=("bend Exact he|F64 4 false" "bend BK he cylF|F64 4 false" "bend BK he cylF|F32 1000 false"
     "quad MK strong|F32 1000 true")
NB=("bend Exact he e04|F64 4 false" "bend Exact he e06|F64 4 false" "bend BK he cylF e04|F64 4 false"
    "bend BK he cylF e06|F64 4 false" "bend BK he cylF e04|F32 1000 false" "bend BK he cylF e06|F32 1000 false"
    "quad MK 14.48 ampS|F32 1000 true" "quad MK strong amp0/100|F32 1000 true")
mapfile -t NEW < <(grep -v '^#' $S/cells.txt | sed 's/ NT$//')
log B calib
for c in "${NEW[@]}" "${OLD[@]}" "${NB[@]}"; do set -- ${c#*|}
  echo "NT ${c}|$(JL main -t 1 $S/tk.jl "${c%%|*}" $1 $2 $3 10 calib 2>&1 | grep '^NT\|ERROR' | tr '\n' ' ')"
done > $R/nt.txt 2>&1
ntof() { grep -F "NT $1|" $R/nt.txt | sed 's/.*|NT //' | tr -d ' '; }
log C alive
for c in "${NEW[@]}" "${OLD[@]}" "${NB[@]}"; do set -- ${c#*|}; nt=$(ntof "$c"); for v in main r6; do
  echo "$v|${c%%|*}|$1 $2 $3 ${nt:-100}"; done; done |
  xargs -P 3 -d '\n' -I{} bash -c 'IFS="|" read v n a <<< "{}"; set -- $a
    echo "$v $(julia --startup-file=no --project='$T'/env-$v '$S'/tk.jl "$n" $1 $2 $3 $4 alive 2>&1 | grep "^ALIVE\|ERROR" | tr "\n" " ")"' \
  > $R/alive.txt 2>&1
sort -o $R/alive.txt $R/alive.txt
log D smoke
unset TK_CELLS
for c in "${NEW[@]}"; do echo "$c $(ntof "$c")"; done > $S/cells.txt   # the calibrated n_turns
cp $S/cells.txt $R/cells-calibrated.txt
sudo sysctl -w kernel.perf_event_paranoid=-1 > /dev/null 2>&1
(sudo apt-get update -qq && sudo apt-get install -y -qq linux-tools-common linux-tools-$(uname -r)) > $R/apt.log 2>&1
for t in t-cells t-perf t-suite t-mt; do s=$SECONDS
  bash $S/$t.sh > $R/smoke-$t.log 2>&1; echo "$t exit $? $((SECONDS-s)) s" >> $R/stages.txt; done
cp -r $RUNNER_TEMP/r7/res $R/smoke-res
for v in r6 r6est; do JL main $S/cmp-mt.jl $T/r7/res/mt-main-r1-*.jls $T/r7/res/mt-$v-r1-*.jls > $R/cmp-mt-main-$v.txt 2>&1; done
rm -f $R/smoke-res/*.jls
log done
