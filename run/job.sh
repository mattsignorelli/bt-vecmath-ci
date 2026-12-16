#!/bin/bash
# mech latency: lat.jl (dependent chains) and fun22.jl time (throughput), 3 alternating rounds in
# fresh processes on one runner, native code
source run/common.sh
PI=; export PI
log A envs; mkenvs; log warm; warm
log lat
for k in 1 2 3; do for v in main r6 r6inl r5 fmaonly; do
  $JL --project=$T/env-$v $RUN/lat.jl > $R/lat-$v-$k.log 2>&1; echo "lat $v $k exit $?" >> $R/stages.txt
  $JL --project=$T/env-$v $RUN/fun22.jl $T/f22-$v time > $R/fun22-time-$v-$k.log 2>&1
done; done
log done
