#!/bin/bash
# Makes a Julia environment developing a BeamTracking tree, Beamlines and SciBmad (julia/) from
# GitHub, plus BeamTracking's test deps and BenchmarkTools, JET, Serialization, SIMD,
# SIMDMathFunctions, Profile. Precompiles it (timed). The SciBmad precompile workload is off
# unless --workload is given.
#   bash ci/mkenv.sh <env dir> <BT: tree path | main | git sha of BeamTracking.jl> [--workload]
# Writes <env dir>/build.txt (commits, wall times) and copies it to $RESULTS/env-<name>.txt.
set -eo pipefail
E=$1; BT=$2; WL=$3
BT_MAIN=44385dbf6250846fa84d2c4a24ef2d7079085a9c          # BeamTracking origin/main
BL_REF=${BL_REF:-e0c758c3e654ba7c562fb13d2fba5fd0cb87e6c3} # Beamlines origin/main (0.14.2)
SB_REF=${SB_REF:-fab8be7c7c7a9c4790e8a518a6d1dcb2dad057d5} # SciBmad origin/v0.9.3
SRC=${SRC:-${RUNNER_TEMP:-/tmp}/src}
mkdir -p "$E" "$SRC"
clone() { # url dir sha
  [ -d "$2/.git" ] || git clone -q --filter=blob:none "$1" "$2"
  git -C "$2" checkout -q "$3" 2>/dev/null || { git -C "$2" fetch -q origin "$3"; git -C "$2" checkout -q "$3"; }
}
clone https://github.com/bmad-sim/Beamlines.jl "$SRC/Beamlines" $BL_REF
clone https://github.com/bmad-sim/SciBmad "$SRC/SciBmad" $SB_REF
case "$BT" in
  main) clone https://github.com/bmad-sim/BeamTracking.jl "$SRC/BT-main" $BT_MAIN; BT=$SRC/BT-main;;
  [0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f]*)
    [ -d "$BT" ] || { clone https://github.com/bmad-sim/BeamTracking.jl "$SRC/BT-$BT" $BT; BT=$SRC/BT-$BT; };;
esac
w() { if command -v cygpath >/dev/null; then cygpath -m "$1"; else (cd "$1" && pwd); fi; }
if [ "$WL" = --workload ]; then rm -f "$E/LocalPreferences.toml"
else printf '[SciBmad]\nprecompile_workload = false\n' > "$E/LocalPreferences.toml"; fi
export JULIA_PKG_PRECOMPILE_AUTO=0 JULIA_PKG_GC_AUTO=0
julia --color=no "$(w "$(dirname "$0")")/mkenv.jl" "$(w "$E")" "$(w "$BT")" "$(w "$SRC/Beamlines")" \
  "$(w "$SRC/SciBmad")/julia" 2>&1 | tee "$E/build.log"
{ echo "env $E  julia $(julia --version)  workload ${WL:-off}"
  echo "BeamTracking $BT $(git -C "$BT" rev-parse HEAD 2>/dev/null || echo '(tree, no git)')"
  echo "Beamlines $BL_REF  SciBmad $SB_REF"
  grep -E '^(TIME|WARN)' "$E/build.log" || true; } > "$E/build.txt"
cat "$E/build.txt"
[ -n "$RESULTS" ] && mkdir -p "$RESULTS" && cp "$E/build.txt" "$RESULTS/env-$(basename "$E").txt" || true
