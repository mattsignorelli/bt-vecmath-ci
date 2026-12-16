#!/bin/bash
# rev6b: Windows lts image -C sandybridge gave NONFINITE F64 rad cases (plat B-1). r6 vs main,
# image (distribution target) native / -C sandybridge, JIT native / -C sandybridge; rad cases plus
# FMA-sensitive controls (KindProbe workload filtered by KP_FILTER at build and run).
set -o pipefail
cd "$CI_ROOT" || exit 1
START=$(date +%s)
w() { if command -v cygpath >/dev/null; then cygpath -m "$1"; else echo "$1"; fi; }
R=$RESULTS; mkdir -p "$R"; PK=$(w "$PWD/run/img"); T=$(w "${RUNNER_TEMP:-/tmp}"); export SRC=$T/src
export JULIA_PKG_PRECOMPILE_AUTO=0 JULIA_PKG_GC_AUTO=0
export KP_FILTER='rad|^time_kick$|^quad_mk$|^bend_exact_small$'
st() { echo "=== $(date -u +%T) (+$(( $(date +%s) - START ))s) $*" | tee -a "$R/steps.txt"; }
H=${JULIA_DEPOT_PATH:-$HOME/.julia}; [ -n "$JULIA_DEPOT_PATH" ] && H=${H%%[:;]*}; H=$(w "$H")
lnk() { julia -e 'symlink(ARGS[1], ARGS[2]; dir_target=true)' "$1" "$2" || cp -R "$1" "$2"; }
MT="generic;sandybridge,-xsaveopt,clone_all;haswell,-rdrnd,base(1)"
for s in R M; do
  bt="$PWD/trees/bt-r6"; [ $s = M ] && bt=main
  st "mkenv $s"; bash ci/mkenv.sh "$T/env$s" "$bt" > "$R/mkenv-$s.log" 2>&1; echo "    exit $?" | tee -a "$R/steps.txt"
  cp -R "$PK/KindProbe" "$T/KP$s"
  julia --project="$T/env$s" -e 'using Pkg; Pkg.develop(path=ARGS[1]); Pkg.add("PrecompileTools")' "$T/KP$s" > "$R/dev-$s.log" 2>&1
  for d in dZ$s dJ$s; do mkdir -p "$T/$d"; for x in packages artifacts registries scratchspaces; do
    [ -e "$H/$x" ] && lnk "$H/$x" "$T/$d/$x"; done; done
  st "build image $s"
  ( export JULIA_CPU_TARGET="$MT" JULIA_DEPOT_PATH="$T/dZ$s"
    julia --project="$T/env$s" -e 'using Pkg; Pkg.precompile(["KindProbe"]; timing=true)' > "$R/build-$s.log" 2>&1 )
  JULIA_DEPOT_PATH="$T/dJ$s" julia --project="$T/env$s" --pkgimages=no -e 'using KindProbe' > "$R/dJ-$s.log" 2>&1
  irun() { local l=$1 d=$2; shift 2; st "run $l$s ($d$s $*)"
    JULIA_DEPOT_PATH="$T/$d$s" julia --project="$T/env$s" --color=no --trace-compile="$R/$l$s.tc" "$@" \
      "$PK/run.jl" "$R/$l$s.jls" "$T/reps.txt" time 1 > "$R/$l$s.log" 2>&1
    echo "    exit $? | $(grep -c NONFINITE "$R/$l$s.log") NONFINITE | rt-compiled BT $(grep -c BeamTracking "$R/$l$s.tc")" | tee -a "$R/steps.txt"; }
  : > "$T/reps.txt"
  irun ZN dZ; irun ZS dZ -C sandybridge; irun JN dJ --pkgimages=no; irun JS dJ --pkgimages=no -C sandybridge
done
st compare
for p in ZNR:ZSR ZNR:JNR ZSR:JSR ZNM:ZSM ZNM:JNM ZSM:JSM ZNR:ZNM ZSR:ZSM JSR:JSM JNR:JNM; do a=${p%%:*}; b=${p##*:}
  [ -f "$R/$a.jls" ] && [ -f "$R/$b.jls" ] || continue
  julia --project="$T/envR" "$PK/cmpd.jl" "$R/$a.jls" "$R/$b.jls" > "$R/cmp-$a-$b.txt" 2>&1
  echo "  $(tail -n 1 "$R/cmp-$a-$b.txt")" | tee -a "$R/steps.txt"
done
grep -h "NONFINITE" "$R"/Z?[RM].log "$R"/J?[RM].log > /dev/null; for f in "$R"/[ZJ][NS][RM].log; do echo "== $(basename $f): $(grep -m1 HASFMA $f)"; grep "Float64.*NONFINITE" "$f"; done | tee -a "$R/steps.txt"
