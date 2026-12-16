#!/bin/bash
# r6 digest of ENTRIES against run/ref.jls (digest.jl: differing chunks saved / compared lane by lane)
set -o pipefail; cd "$CI_ROOT" || exit 1
w() { if command -v cygpath >/dev/null; then cygpath -m "$1"; else echo "$1"; fi; }
R=$RESULTS; PK=$(w "$PWD/run/pkg"); T=$(w "${RUNNER_TEMP:-/tmp}"); export SRC=$T/src JULIA_PKG_PRECOMPILE_AUTO=0
bash ci/mkenv.sh "$T/envR" "$PWD/trees/bt-r6" > "$R/mkenv.log" 2>&1 || { tail -30 "$R/mkenv.log"; exit 1; }
N=$PK/num; mkdir -p "$N/var"
awk '/^# Methods of Base.s functions/{exit} {print}' vecmath/vecmath-r6.jl > "$N/var/r6.jl"; echo end >> "$N/var/r6.jl"
export VARS=r6 ENTRIES=${ENTRIES:-asin,acos,sin,cos}
julia --project="$T/envR" -t auto "$N/digest.jl" "$R/digest-out.jls" "$(w "$PWD/run/ref.jls")" > "$R/digest.log" 2>&1; echo "digest exit $?"
grep -E "^(KEY|LANES)" "$R/digest.log" | grep -vE "differ +0 " | cut -c1-400
