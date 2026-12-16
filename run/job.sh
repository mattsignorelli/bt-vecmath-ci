#!/bin/bash
# probe job: m1probe.jl in the r6 env (SIMDMathFunctions = main's functions, loaded alongside)
cd "$CI_ROOT" || exit 1
w() { if command -v cygpath >/dev/null; then cygpath -m "$1"; else echo "$1"; fi; }
R=$RESULTS; T=$(w "${RUNNER_TEMP:-/tmp}"); export SRC=$T/src JULIA_PKG_PRECOMPILE_AUTO=0
bash ci/mkenv.sh "$T/envR" "$PWD/trees/bt-r6" > "$R/mkenv.log" 2>&1 || { tail -30 "$R/mkenv.log"; exit 1; }
julia --project="$T/envR" run/pkg/m1probe.jl > "$R/m1probe.log" 2>&1; echo "probe exit $?"; cut -c1-250 "$R/m1probe.log"
