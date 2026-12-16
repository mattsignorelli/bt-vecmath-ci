#!/bin/bash
# dispatch32.jl natively, under -C haswell and -C sandybridge (r6 env)
source run/audit/common.sh
log mkenv; bash ci/mkenv.sh "$T/env" trees/bt-r6 > "$RESULTS/mkenv.log" 2>&1 || { tail -40 "$RESULTS/mkenv.log"; exit 1; }
for c in native haswell sandybridge; do
  log "dispatch32 $c"; timed d32-$c julia --project="$T/env" --color=no -C $c -t auto "$A/num/dispatch32.jl" > "$RESULTS/dispatch32-$c.log" 2>&1
  grep -v "^[│└┌ ]" "$RESULTS/dispatch32-$c.log" | tail -n 10 | cut -c1-220
done; log done
