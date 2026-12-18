#!/bin/bash
# Audit item 5: package image vs JIT, bitwise, with VecMath (r6) on x86. KindProbe (cov/kinddist:
# 472 cases, every kernel path, Float64/Float32, spin, prepared track!) precompiled with the
# distribution CPU target (Z image; fresh depot with packages/artifacts/registries linked) and run
#   ZN: the Z image natively (haswell clone), twice (determinism)
#   JN: JIT (--pkgimages=no), native
#   ZS: the Z image under -C sandybridge (its sandybridge clone, no FMA)
#   JS: JIT under -C sandybridge
# Expected ZN == JN, ZS == JS; control ZN vs ZS must differ (FMA vs not). --trace-compile per run
# (run-time compiled BeamTracking methods: few for Z runs if the image code is used).
source run/audit/common.sh
MT="generic;sandybridge,-xsaveopt,clone_all;haswell,-rdrnd,base(1)"
log "mkenv r6"; bash ci/mkenv.sh "$T/env" 38c01d77f58269e91bb0043e6a04ef8e7e6fc5b0 > "$RESULTS/mkenv.log" 2>&1 || { tail -40 "$RESULTS/mkenv.log"; exit 1; }
cp -R "$A/img/KindProbe" "$T/KindProbe"
julia --project="$T/env" -e 'using Pkg; Pkg.develop(path=ARGS[1]); Pkg.add("PrecompileTools")' "$T/KindProbe" 2>&1 | tail -3
H=${JULIA_DEPOT_PATH:-$HOME/.julia}; H=${H%%:*}
for d in dZ dJ; do mkdir -p "$T/$d"; for s in packages artifacts registries scratchspaces; do
  [ -e "$H/$s" ] && ln -sfn "$H/$s" "$T/$d/$s"; done; done
addswap 16G
# one package at a time: the runner (16 GB) was shut down building the multi-target images 4 at a time
log "build Z"; ( export JULIA_CPU_TARGET="$MT" JULIA_DEPOT_PATH="$T/dZ" JULIA_NUM_PRECOMPILE_TASKS=1
  timed build-Z julia --project="$T/env" -e 'using Pkg; Pkg.precompile(["KindProbe"]; timing=true)' > "$RESULTS/build-Z.log" 2>&1 )
grep -iE "error|cannot" "$RESULTS/build-Z.log" | head -5
ls -l "$T"/dZ/compiled/v*/{KindProbe,BeamTracking,BeamTrackingBeamlinesExt}/*.so 2>&1 | tee -a "$RESULTS/steps.txt"
touch "$T/reps.txt"
run() { # run <label> <depot> [julia flags]
  local l=$1 d=$2; shift 2
  JULIA_DEPOT_PATH="$T/$d" julia --project="$T/env" --color=no --trace-compile="$RESULTS/$l.tc" "$@" \
    "$A/img/run.jl" "$RESULTS/$l.jls" "$T/reps.txt" time 1 > "$RESULTS/$l.log" 2>&1
  log "$l exit $? $(tail -n 1 "$RESULTS/$l.log") | run-time compiled: $(wc -l < "$RESULTS/$l.tc") total, $(grep -c BeamTracking "$RESULTS/$l.tc") BeamTracking"
  grep -m3 "cachepath\|compiled/" "$RESULTS/$l.log" | tee -a "$RESULTS/steps.txt"
}
run ZN dZ; run ZN2 dZ; run ZS dZ -C sandybridge
log "Z depot after the runs (a cache recompiled for sandybridge would show here)"
ls -l --time-style=+%T "$T"/dZ/compiled/v*/{KindProbe,BeamTracking,BeamTrackingBeamlinesExt}/ 2>&1 | tee -a "$RESULTS/steps.txt"
log "JIT caches (no native code)"; JULIA_DEPOT_PATH="$T/dJ" julia --project="$T/env" --pkgimages=no -e 'using KindProbe' 2>&1 | tail -2
run JN dJ --pkgimages=no; run JS dJ --pkgimages=no -C sandybridge
for p in "ZN ZN2" "ZN JN" "ZS JS" "ZN ZS"; do set -- $p
  julia --project="$T/env" "$A/img/cmpd.jl" "$RESULTS/$1.jls" "$RESULTS/$2.jls" > "$RESULTS/cmp-$1-$2.txt" 2>&1
  log "$(tail -n 1 "$RESULTS/cmp-$1-$2.txt")"
done
log done
