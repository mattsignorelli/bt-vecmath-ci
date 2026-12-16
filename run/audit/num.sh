#!/bin/bash
# Audit item 1, numerics (x86 ubuntu-latest; matrix julia lts,1). NUM_CPU = "" (native, both paths)
# or "sandybridge" (julia -C sandybridge: the clone without FMA; only the Val(false) path, main
# only for Float64). Run as jobs/num-native.sh / jobs/num-sandy.sh (they set NUM_CPU).
# Results ($RESULTS): dispatch.log, specials.log, widths.log (native), audit-{f64,f32}.log/.jls,
# audit-f64-rerun.log (determinism), expf32.log (native), neg-tanh.log (negative control), time.txt
source run/audit/common.sh
N=$A/num; mkdir -p "$N/var"
strip_vm vecmath/vecmath-r5.jl "$N/var/r5.jl"; strip_vm vecmath/vecmath-r6.jl "$N/var/r6.jl"
# negative control: r6 without the fused last product of tanh's quotient (change T undone in its
# FMA path): tanh must then differ from main again (round 5: 512 Float32 lanes)
sed 's/^  muladd(fma(-zhi, y.hi, x.hi) + fma(-zhi, y.lo, x.lo), invy, zhi)$/  (fma(-zhi, y.hi, x.hi) + fma(-zhi, y.lo, x.lo)) * invy + zhi/' \
  "$N/var/r6.jl" > "$N/var/neg.jl"
log "neg differs from r6 in $(diff "$N/var/r6.jl" "$N/var/neg.jl" | grep -c '^>') line(s)"
cmp vecmath/vecmath-r6.jl trees/bt-r6/src/utils/vecmath.jl && log "trees/bt-r6 vecmath.jl = vecmath-r6.jl"
sums "$N"/var/*.jl
log mkenv; bash ci/mkenv.sh "$T/env" trees/bt-r6 > "$RESULTS/mkenv.log" 2>&1 || { tail -40 "$RESULTS/mkenv.log"; exit 1; }
pkgver "$T/env"
CPU=(); [ -n "$NUM_CPU" ] && CPU=(-C "$NUM_CPU")
JL=(julia --project="$T/env" --color=no "${CPU[@]}") # (an array: timed runs a program, not a function)
jl() { "${JL[@]}" "$@"; }
jl -e 'using SIMDMathFunctions; H = only(m for (k, m) in Base.loaded_modules if k.name == "HostCPUFeatures")
  println("HostCPUFeatures (main) fma: ", H.has_feature(Val(:x86_64_fma)), " avx2: ", H.has_feature(Val(:x86_64_avx2)))' 2>&1 | tail -2 | tee -a "$RESULTS/steps.txt"
# FULL: both paths, widths, exp classes, negative control (native, or -C haswell: AVX2 + FMA,
# r6's FMA clone at AVX2 width. HostCPUFeatures does NOT follow -C: with any -C it falls back to
# generic x86, so main then runs its no-FMA 16-byte code (run 49845693695); main's AVX2+FMA path
# is only measured natively on a host without AVX-512: jobs/num-native-avx2.sh)
FULL=; { [ -z "$NUM_CPU" ] || [ "$NUM_CPU" = haswell ]; } && FULL=1
[ -z "$FULL" ] && export FMS=false
[ -n "$SKIP_D32" ] || { log dispatch32; timed dispatch32 "${JL[@]}" -t auto "$N/dispatch32.jl" > "$RESULTS/dispatch32.log" 2>&1
  grep -v "^[│└┌ ]" "$RESULTS/dispatch32.log" | tail -n 10 | cut -c1-200; }
for s in dispatch specials $([ -n "$FULL" ] && echo widths); do
  log $s; timed $s "${JL[@]}" "$N/$s.jl" > "$RESULTS/$s.log" 2>&1; tail -n 3 "$RESULTS/$s.log"
done
log audit f64; timed audit-f64 "${JL[@]}" -t auto "$N/audit.jl" "$RESULTS/audit-f64.jls" f64 > "$RESULTS/audit-f64.log" 2>&1
tail -n 2 "$RESULTS/audit-f64.log"
log "audit f64 rerun (determinism)"
jl -t auto "$N/audit.jl" "$T/rerun.jls" f64 > "$RESULTS/audit-f64-rerun.log" 2>&1
diff <(grep -v '^  (' "$RESULTS/audit-f64.log") <(grep -v '^  (' "$RESULTS/audit-f64-rerun.log") > /dev/null \
  && log "f64 rerun: identical lines" || log "f64 rerun: DIFFERS"
log audit f32; ( timed audit-f32 "${JL[@]}" -t auto "$N/audit.jl" \
  "$RESULTS/audit-f32.jls" f32 > "$RESULTS/audit-f32.log" 2>&1 ); tail -n 2 "$RESULTS/audit-f32.log"
if [ -n "$FULL" ]; then
  log expf32; timed expf32 "${JL[@]}" -t auto "$N/expf32.jl" "$RESULTS/expf32.jls" > "$RESULTS/expf32.log" 2>&1
  tail -n 2 "$RESULTS/expf32.log"
  log "negative control (neg = r6 with tanh's quotient unfused)"
  ( export VARS=r6,neg ENTRIES=tanh FMS=true
    timed neg-tanh "${JL[@]}" -t auto "$N/audit.jl" "$T/neg.jls" f32 > "$RESULTS/neg-tanh.log" 2>&1
    jl -t auto "$N/audit.jl" "$T/neg64.jls" f64 >> "$RESULTS/neg-tanh.log" 2>&1 )
  grep tanh "$RESULTS/neg-tanh.log" | cut -c1-140
fi
log done
