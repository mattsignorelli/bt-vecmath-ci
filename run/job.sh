#!/bin/bash
# Review of the radiation fixes: seed scan, Dual, Pb82+, TPS-gate negative control, fix on r6
set -o pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
W=$RUNNER_TEMP/rr; L=$RESULTS/logs; mkdir -p "$W" "$L"
export JULIA_PKG_PRECOMPILE_AUTO=0 JULIA_NUM_THREADS=1
git clone -q --filter=blob:none https://github.com/bmad-sim/BeamTracking.jl "$W/repo"
git -C "$W/repo" checkout -q 44385dbf6250846fa84d2c4a24ef2d7079085a9c
mk() { # mk <name> <src dir>: a copy with fix.patch applied
  rm -rf "$W/$1"; mkdir -p "$W/$1"
  (cd "$2" && tar cf - --exclude=.git .) | (cd "$W/$1" && tar xf - -m)
  (cd "$W/$1" && git apply --whitespace=nowarn "$HERE/fix.patch") || { echo "patch $1 failed"; exit 1; }
}
mk fix "$W/repo"; mk r6fix "$CI_ROOT/trees/bt-r6"; mk tpsneg "$W/repo"
F=ext/BeamTrackingBeamlinesExt/sagancavity_bl.jl
perl -pi -e 's/fluctuations = isprimitivetype\(eltype\(bunch\.coords\.v\)\) && /fluctuations = /' "$W/tpsneg/$F"
grep -q "^  fluctuations = ele.universalparams.rad_fluctuations$" "$W/tpsneg/$F" || { echo "mutation failed"; exit 1; }
(cd "$W/fix" && md5sum src/kernels/radiation.jl src/kernels/sagan_cavity.jl $F \
  test/BeamlinesExt/beamlines_stochastic_test.jl) > "$RESULTS/md5.txt"
(cd "$W/r6fix" && md5sum src/utils/vecmath.jl src/kernels/radiation.jl) >> "$RESULTS/md5.txt"
activate() { rm -rf "$W/bt-active"; mkdir -p "$W/bt-active"; (cd "$W/$1" && tar cf - .) | (cd "$W/bt-active" && tar xf - -m); }
TS=("Stochastic radiation" "Stochastic radiation: SaganCavity" "Radiation in Float32")
NT=BeamlinesExt/beamlines_stochastic_test.jl
activate fix
bash "$CI_ROOT/ci/mkenv.sh" "$W/env1" "$W/bt-active" | tail -5
julia --project="$W/env1" "$HERE/seeds.jl" > "$L/seeds-fix.log" 2>&1 || echo "seeds fix failed"
julia --project="$W/env1" "$HERE/runnew.jl" "$W/bt-active" $NT "${TS[@]}" > "$L/new-fix.log" 2>&1
activate tpsneg
julia --project="$W/env1" "$HERE/runnew.jl" "$W/bt-active" $NT "${TS[1]}" > "$L/new-tpsneg.log" 2>&1
bash "$CI_ROOT/ci/mkenv.sh" "$W/env2" "$W/r6fix" | tail -5
julia --project="$W/env2" "$HERE/seeds.jl" > "$L/seeds-r6fix.log" 2>&1 || echo "seeds r6fix failed"
julia --project="$W/env2" "$HERE/runnew.jl" "$W/r6fix" $NT "${TS[@]}" > "$L/new-r6fix.log" 2>&1
for f in sagan_cavity_tracking_test.jl BeamlinesExt/beamlines_sagan_cavity_test.jl; do
  julia --project="$W/env2" "$HERE/runnew.jl" "$W/r6fix" $f > "$L/sagan-r6fix-$(basename $f .jl).log" 2>&1
done
{ for f in "$L"/*.log; do echo "== $(basename $f)"; grep -E "^RESULT|^bend|^sagan|^Dual|Pb|^BT:|^  particle" "$f" || tail -15 "$f"; done; } | tee "$RESULTS/summary.txt"
