#!/bin/bash
# r7/e validation 2: the final cells.txt (fixed n_turns). Envs main, r6, r6est; alive after nt and
# 3 nt for every timed cell and variant; then t-cells.sh and t-mt.sh at full size, 1 round
# (SMOKE=0; runner, so no timing conclusions; checks alive counts and that the jobs complete).
set -u
R=$RESULTS; mkdir -p $R; RUN=$(pwd)/run; T=$RUNNER_TEMP
export S=$T/nersc; mkdir -p $S; cp $RUN/{cells.jl,cells.txt,tk.jl,suite.jl,mt.jl,cmp-mt.jl,common.sh,t-*.sh,vecmath-r6est.jl} $S/
log() { echo "== $(date +%T) $*" | tee -a $R/stages.txt; }
log A envs
md5sum $S/vecmath-r6est.jl trees/bt-r6/src/utils/vecmath.jl $S/cells.jl $S/cells.txt >> $R/stages.txt
bash ci/variant.sh $S/vecmath-r6est.jl $T/bt-r6est >> $R/stages.txt
(SRC=$T/src-main bash ci/mkenv.sh $T/env-main main > $R/build-main.log 2>&1; echo "env main exit $?" >> $R/stages.txt) &
(SRC=$T/src-r6 bash ci/mkenv.sh $T/env-r6 trees/bt-r6 > $R/build-r6.log 2>&1; echo "env r6 exit $?" >> $R/stages.txt) &
(SRC=$T/src-r6est bash ci/mkenv.sh $T/env-r6est $T/bt-r6est > $R/build-r6est.log 2>&1; echo "env r6est exit $?" >> $R/stages.txt) &
wait
log B alive
grep -v '^#' $S/cells.txt | while IFS= read -r c; do for v in main r6 r6est; do echo "$v|$c"; done; done |
  xargs -P 3 -d '\n' -I{} bash -c 'IFS="|" read v n a <<< "{}"; set -- $a
    echo "$v $(julia --startup-file=no --project='$T'/env-$v '$S'/tk.jl "$n" $1 $2 $3 $4 alive 2>&1 | grep "^ALIVE\|ERROR" | tr "\n" " ")"' \
  > $R/alive.txt 2>&1
sort -o $R/alive.txt $R/alive.txt
log C full-size t-cells, t-mt
for t in t-cells t-mt; do s=$SECONDS
  SMOKE=0 ROUNDS=1 bash $S/$t.sh > $R/full-$t.log 2>&1; echo "$t exit $? $((SECONDS-s)) s" >> $R/stages.txt; done
cp -r $RUNNER_TEMP/r7/res $R/full-res
for v in r6 r6est; do julia --startup-file=no --project=$T/env-main $S/cmp-mt.jl $T/r7/res/mt-main-r1-*.jls $T/r7/res/mt-$v-r1-*.jls > $R/cmp-mt-main-$v.txt 2>&1; done
rm -f $R/full-res/*.jls
log done
