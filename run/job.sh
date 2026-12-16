#!/bin/bash
# Float32 audit (all 2^32) under -C sandybridge with main included (HostCPUFeatures reports no FMA
# there, so main runs its no-FMA path): r5, r6 (Val(false)) and main
source run/audit/common.sh
N=$A/num; mkdir -p "$N/var"; strip_vm vecmath/vecmath-r5.jl "$N/var/r5.jl"; strip_vm vecmath/vecmath-r6.jl "$N/var/r6.jl"
log mkenv; bash ci/mkenv.sh "$T/env" trees/bt-r6 > "$RESULTS/mkenv.log" 2>&1 || { tail -40 "$RESULTS/mkenv.log"; exit 1; }
pkgver "$T/env"
JL=(julia --project="$T/env" --color=no -C sandybridge)
"${JL[@]}" -e 'using SIMDMathFunctions; H = only(m for (k, m) in Base.loaded_modules if k.name == "HostCPUFeatures")
  println("HostCPUFeatures (main) fma: ", H.has_feature(Val(:x86_64_fma)), " avx2: ", H.has_feature(Val(:x86_64_avx2)), " avx: ", H.has_feature(Val(:x86_64_avx)))' 2>&1 | tail -1 | tee -a "$RESULTS/steps.txt"
log "audit f32 sandybridge with main"; FMS=false timed audit-f32 "${JL[@]}" -t auto "$N/audit.jl" "$RESULTS/audit-f32.jls" f32 > "$RESULTS/audit-f32.log" 2>&1
tail -n 2 "$RESULTS/audit-f32.log"; log done
