#!/bin/bash
# Checks of the radiation fixes (branch fix-radiation on BeamTracking main 44385db), to run on a
# Linux runner or NERSC (not on the maintainer's Mac). Builds its own trees from the patches here,
# so no git stash touches a shared clone:
#   main     44385db as is                        (bitwise "before")
#   fix      main + fix.patch                     (the change)
#   nofix    main + tests.patch                   (= the fix stashed from src/ and ext/: control)
#   fix1     main + tests.patch + sagan.patch     (Sagan fix only)
#   fix2     main + tests.patch + rad.patch       (Float32 range fix only)
#   m1..m5   fix with one mutation each           (controls: a plausible mistake must fail)
# Usage: WORK=<scratch dir> ./verify.sh [setup] [new] [numbers] [bitwise] [suite]  (default: all)
#   On a GitHub runner of mattsignorelli/bt-vecmath-ci (CI_ROOT set): the environment is made by
#   ci/mkenv.sh (Beamlines e0c758c, SciBmad v0.9.3) and the channel is the julia on PATH
#   BT_REPO, BL_REPO: clones or URLs of BeamTracking.jl and Beamlines.jl (Beamlines main, >= 0.14.2)
#   CHANNELS: juliaup channels or julia commands (default "lts release"; NERSC: "julia" after
#   `module load julia/lts`, and a 1.12+ julia for the second)
#   SUITE_MAIN=1: also run the full suite on main (baseline of pre-existing failures)
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
WORK=${WORK:-$HOME/radfix-verify}
BT_REPO=${BT_REPO:-https://github.com/bmad-sim/BeamTracking.jl}
BL_REPO=${BL_REPO:-https://github.com/bmad-sim/Beamlines.jl}
BASE=44385db
if [ -n "${CI_ROOT:-}" ]; then CHANNELS=${CHANNELS:-julia}; else CHANNELS=${CHANNELS:-"lts release"}; fi
STEPS=${*:-"setup new numbers bitwise suite"}
LOG=$WORK/logs
mkdir -p "$WORK" "$LOG"
export JULIA_PKG_PRECOMPILE_AUTO=0

jl() { # jl <channel> args...: julia of a juliaup channel, or a julia command
  local ch=$1; shift
  if command -v juliaup >/dev/null && [ "$ch" != julia ]; then julia +"$ch" "$@"; else "$ch" "$@"; fi
}

tree() { # tree <name> <patches...>: a copy of main with the patches applied
  local t=$WORK/trees/$1; shift
  git -C "$WORK/bt-repo" worktree remove --force "$t" 2>/dev/null || true
  rm -rf "$t"; mkdir -p "$WORK/trees"; git -C "$WORK/bt-repo" worktree prune
  git -C "$WORK/bt-repo" worktree add --detach "$t" $BASE >/dev/null
  for p in "$@"; do git -C "$t" apply --whitespace=nowarn "$HERE/$p"; done
}

mutate() { # mutate <name> <file> <perl substitution> <grep pattern that must appear>
  tree "$1" fix.patch
  perl -0pi -e "$3" "$WORK/trees/$1/$2"
  grep -q -- "$4" "$WORK/trees/$1/$2" || { echo "mutation $1 not applied"; exit 1; }
}

activate() { # activate <tree>: the developed BeamTracking of every environment (fresh mtimes)
  rm -rf "$WORK/bt-active"; mkdir -p "$WORK/bt-active"
  (cd "$WORK/trees/$1" && tar cf - --exclude=.git .) | (cd "$WORK/bt-active" && tar xf - -m)
}

if [[ $STEPS == *setup* ]]; then
  [ -d "$WORK/bt-repo" ] || git clone -q "$BT_REPO" "$WORK/bt-repo"
  git -C "$WORK/bt-repo" fetch -q origin
  [ -d "$WORK/Beamlines" ] || git clone -q "$BL_REPO" "$WORK/Beamlines"
  echo "Beamlines at $(git -C "$WORK/Beamlines" log --oneline -1)"
  tree main
  tree fix fix.patch
  tree nofix tests.patch
  tree fix1 tests.patch sagan.patch
  tree fix2 tests.patch rad.patch
  # m1: fluctuations on one side of each Sagan multipole kick only (half the length)
  mutate m1 src/kernels/sagan_cavity.jl \
    's/(mass\/P0c, L\)\n\n  if )!isnothing\(rad_fluct_backend\)/$1false/' '  if false$'
  # m2: Float32 fluctuations with gamma0^4; m3: Float32 damping with gamma0^2
  mutate m2 src/kernels/radiation.jl \
    's/q2\/\(mc2\*mc2\) \* gamma0\*gamma0\*gamma0\*gamma0\*gamma0 \*/q2\/(mc2*mc2) * gamma0*gamma0*gamma0*gamma0 */' \
    'q2/(mc2\*mc2) \* gamma0\*gamma0\*gamma0\*gamma0 \* rel_p4'
  mutate m3 src/kernels/radiation.jl 's/\(gamma0\*gamma0\*gamma0\) \* field_2/(gamma0*gamma0) * field_2/' \
    '(gamma0\*gamma0) \* field_2'
  # m4: the Sagan fluctuations at a 5% higher energy (variance x1.28)
  mutate m4 src/kernels/sagan_cavity.jl 's/E0 = sqrt\(P0c\^2 \+ mass\^2\)/E0 = 1.05*sqrt(P0c^2 + mass^2)/' \
    'E0 = 1.05\*sqrt'
  # m5: Float32 gamma0^5 grouped (overflows for electrons above 26 TeV; only numbers.jl sees it)
  mutate m5 src/kernels/radiation.jl \
    's/q2\/\(mc2\*mc2\) \* gamma0\*gamma0\*gamma0\*gamma0\*gamma0 \*/q2\/(mc2*mc2) * (gamma0*gamma0*gamma0*gamma0*gamma0) */' \
    '(gamma0\*gamma0\*gamma0\*gamma0\*gamma0) \* rel_p4'
  activate fix
  for ch in $CHANNELS; do
    env=$WORK/env-$ch; mkdir -p "$env"
    if [ -n "${CI_ROOT:-}" ]; then bash "$CI_ROOT/ci/mkenv.sh" "$env" "$WORK/bt-active" | tail -5; continue; fi
    jl "$ch" --project="$env" -e "using Pkg
      Pkg.develop([PackageSpec(path=\"$WORK/bt-active\"), PackageSpec(path=\"$WORK/Beamlines\")])
      Pkg.add([\"BenchmarkTools\", \"JET\", \"GTPSA\", \"StaticArrays\", \"ReferenceFrameRotations\",
               \"SIMD\", \"KernelAbstractions\", \"ForwardDiff\", \"Distributions\", \"LinearAlgebra\",
               \"Profile\", \"Test\", \"Random\", \"Serialization\", \"AtomicAndPhysicalConstants\"])
      Pkg.precompile()" 2>&1 | tail -3
  done
fi

NEW_TS=("Stochastic radiation" "Stochastic radiation: SaganCavity" "Radiation in Float32")
# Expected per tree: the three testsets above, in order
declare -A EXPECT=(
  [fix]="PASS PASS PASS"   [nofix]="PASS FAIL FAIL" [fix1]="PASS FAIL FAIL" [fix2]="PASS FAIL PASS"
  [m1]="PASS FAIL PASS"    [m2]="PASS FAIL FAIL"    [m3]="PASS PASS FAIL"   [m4]="PASS FAIL PASS")

if [[ $STEPS == *new* ]]; then
  summary=$LOG/new-summary.txt; : > "$summary"
  for ch in $CHANNELS; do
    for t in fix nofix fix1 fix2 m1 m2 m3 m4; do
      activate $t
      f=$LOG/new-$t-$ch.log
      JULIA_NUM_THREADS=1 jl "$ch" --project="$WORK/env-$ch" "$HERE/runnew.jl" "$WORK/bt-active" \
        BeamlinesExt/beamlines_stochastic_test.jl "${NEW_TS[@]}" > "$f" 2>&1 || true
      got=$(for n in "${NEW_TS[@]}"; do
              grep -F "| $n | " "$f" | sed 's/.*| //' | awk '{print $1}' | head -1 | grep . || echo MISSING
            done | tr '\n' ' ' | sed 's/ $//')
      ok=$([ "$got" == "${EXPECT[$t]}" ] && echo OK || echo UNEXPECTED)
      echo "$ch $t: got [$got] expected [${EXPECT[$t]}] $ok" | tee -a "$summary"
      grep "^RESULT" "$f" >> "$summary" || tail -20 "$f" >> "$summary"
    done
    # The fixed tree: the Sagan test files whose inputs changed, whole
    activate fix
    for file in sagan_cavity_tracking_test.jl BeamlinesExt/beamlines_sagan_cavity_test.jl; do
      jl "$ch" --project="$WORK/env-$ch" "$HERE/runnew.jl" "$WORK/bt-active" $file \
        > "$LOG/sagan-$(basename $file .jl)-$ch.log" 2>&1 || true
      grep "^RESULT" "$LOG/sagan-$(basename $file .jl)-$ch.log" | sed "s/^/$ch fix /" | tee -a "$summary" ||
        { echo "$ch fix $file: no RESULT"; tail -5 "$LOG/sagan-$(basename $file .jl)-$ch.log"; }
    done
  done
fi

if [[ $STEPS == *numbers* ]]; then
  for ch in $CHANNELS; do
    for t in fix m5; do
      activate $t
      JULIA_NUM_THREADS=1 jl "$ch" --project="$WORK/env-$ch" "$HERE/numbers.jl" \
        > "$LOG/numbers-$t-$ch.log" 2>&1 || echo "numbers $t failed"
      echo "== $ch $t"; grep -v "^BT:" "$LOG/numbers-$t-$ch.log" | tail -40
    done
  done
fi

if [[ $STEPS == *bitwise* ]]; then
  for ch in $CHANNELS; do
    for run in main:main1 main:main2 fix:fix; do
      t=${run%%:*}; out=${run##*:}
      activate $t
      JULIA_NUM_THREADS=1 jl "$ch" --project="$WORK/env-$ch" "$HERE/bitwise.jl" "$WORK/bt-active" \
        "$LOG/bw-$out-$ch.jls" > "$LOG/bw-$out-$ch.log" 2>&1 || echo "failed: $LOG/bw-$out-$ch.log"
    done
    jl "$ch" --project="$WORK/env-$ch" "$HERE/cmp.jl" "$LOG/bw-main1-$ch.jls" "$LOG/bw-main2-$ch.jls" \
      > "$LOG/bw-determinism-$ch.txt" 2>&1
    jl "$ch" --project="$WORK/env-$ch" "$HERE/cmp.jl" "$LOG/bw-main1-$ch.jls" "$LOG/bw-fix-$ch.jls" \
      > "$LOG/bw-main-vs-fix-$ch.txt" 2>&1
    echo "$ch determinism: $(grep SUMMARY "$LOG/bw-determinism-$ch.txt")"
    echo "$ch main vs fix: $(grep SUMMARY "$LOG/bw-main-vs-fix-$ch.txt")"
    grep "^F64\|Float64" "$LOG/bw-main-vs-fix-$ch.txt" | grep -v "^SUMMARY" | head -40 || true
  done
fi

if [[ $STEPS == *suite* ]]; then
  trees=${SUITE_TREES:-fix}; [ "${SUITE_MAIN:-0}" == 1 ] && trees="main fix"
  for ch in $CHANNELS; do
    for t in $trees; do
      activate $t
      f=$LOG/suite-$t-$ch.log
      jl "$ch" --project="$WORK/env-$ch" -e "include(\"$WORK/bt-active/test/runtests.jl\")" > "$f" 2>&1 \
        && echo "$ch $t suite: PASSED" || echo "$ch $t suite: FAILED (exit $?)"
      grep -E "^Test Summary|Fail|Error|Pass +(Fail|Error)?" "$f" | head -20 || true
    done
  done
fi
