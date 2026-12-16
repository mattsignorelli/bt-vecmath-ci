#!/bin/bash
# Audit item 1b (any x86 runner with FMA; matrix julia lts,1): VecMath r6 (var/r6.jl, both paths)
# compiled for the host (native; AVX-512 on ubuntu-latest) and with -C haswell, bitwise, by
# checksums per chunk of 2^16 inputs (digest.jl: Float64 audit.jl's sets, Float32 all 2^32).
# Results: digest-{native,haswell,native2}.log, time.txt. DIG_CPU overrides haswell.
source run/audit/common.sh
N=$A/num; mkdir -p "$N/var"; strip_vm vecmath/vecmath-r6.jl "$N/var/r6.jl"; sums "$N"/var/*.jl
log mkenv; bash ci/mkenv.sh "$T/env" trees/bt-r6 > "$RESULTS/mkenv.log" 2>&1 || { tail -40 "$RESULTS/mkenv.log"; exit 1; }
JL=(julia --project="$T/env" --color=no)
# r6 compiled for haswell (AVX2 + FMA: the distribution's clone, Zen 3's ISA) against the native
# code: checksums per chunk; native again classifies haswell's differing chunks lane by lane
# and repeats native (determinism: same digests as the first native run)
log "digest native, -C ${DIG_CPU:-haswell}, native again"
( export VARS=r6
  timed dig-native "${JL[@]}" -t auto "$N/digest.jl" "$T/dig-n.jls" - > "$RESULTS/digest-native.log" 2>&1
  timed dig-haswell julia --project="$T/env" --color=no -C ${DIG_CPU:-haswell} -t auto "$N/digest.jl" "$T/dig-h.jls" \
    "$T/dig-n.jls" > "$RESULTS/digest-haswell.log" 2>&1
  timed dig-native2 "${JL[@]}" -t auto "$N/digest.jl" "$T/dig-n2.jls" "$T/dig-h.jls" > "$RESULTS/digest-native2.log" 2>&1 )
cmp <(grep ^KEY "$RESULTS/digest-native.log" | sed 's/ differ .* digest / /; s/ (.*//') \
    <(grep ^KEY "$RESULTS/digest-native2.log" | sed 's/ differ .* digest / /; s/ (.*//') \
  && log "digest: native runs identical" || log "digest: native runs DIFFER"
log "haswell vs native: $(grep ^KEY "$RESULTS/digest-haswell.log" | grep -cv ' differ  *0 ') keys with differing chunks of $(grep -c ^KEY "$RESULTS/digest-haswell.log")"
grep -h "registers\|control\|^LANES\|saved" "$RESULTS"/digest-*.log | cut -c1-220
log done
