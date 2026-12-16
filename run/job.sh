#!/bin/bash
# plat job (run/job.sh; files in run/pkg, steps in run/steps): r6 (trees/bt-r6) vs main (BT 44385db)
# on one runner. Steps (space separated; "x@1" = only on Julia 1):
#   tests   vecmath_test.jl (r6); the BT suite with r6 and with main, one row per file
#   num     specials, dispatch, audit f64 full width (twice: determinism), audit f32 full width all
#           2^32 (DEADLINE), digest (r6 checksums, both paths), negative control (tanh unfused)
#   numhalf audit f64 + f32 at the half width (HALF=1), widths.jl (main's narrower widths), expf32
#   kern    sites.jl M R M2 (+N: r6 without FMA, part 1), cmp, attr main/branch/mix, cmpattr
#   img     KindProbe image (distribution CPU target) vs JIT, have_fma in image code, control
#   diag    SIMD.jl per-lane functions (vecmath_test.jl Per-lane check) lane by lane, r6 and main
#   perf    ESR prepared track! M/R alternated x3, vspeed x3, asm (instruction counts)
# Numerics and image harness: copies of the audit worker's (r6/audit/audit, md5s in
# audit-snapshot-md5.txt) with HALF/DEADLINE (audit.jl), hasfma/KP_FILTER (img) added.
set -o pipefail
cd "$CI_ROOT" || exit 1
START=$(date +%s)
w() { if command -v cygpath >/dev/null; then cygpath -m "$1"; else echo "$1"; fi; }
R=$RESULTS; mkdir -p "$R"; PK=$(w "$PWD/run/pkg"); T=$(w "${RUNNER_TEMP:-/tmp}"); export SRC=$T/src
BTR=$(w "$PWD/trees/bt-r6"); BTM=$SRC/BT-main
STEPS=" $(cat run/steps) "
has() { case "$STEPS" in *" $1 "*|*" $1@$JULIA_LABEL "*) return 0;; esac; return 1; }
NCPU=$(nproc 2>/dev/null || sysctl -n hw.ncpu)
ARCH=$(uname -m); case "$ARCH" in arm64|aarch64) ARM=1;; *) ARM=0;; esac
export JULIA_PKG_PRECOMPILE_AUTO=0 JULIA_PKG_GC_AUTO=0
st() { echo "=== $(date -u +%T) (+$(( $(date +%s) - START ))s) $*" | tee -a "$R/steps.txt"; }
ok() { local s=$?; echo "    exit $s ($1)" | tee -a "$R/steps.txt"; return $s; }
md5f() { (md5sum "$1" 2>/dev/null || md5 -r "$1") | cut -c1-32; }
mk() { [ -d "$T/$1" ] && return 0; st "mkenv $1 $2"; bash ci/mkenv.sh "$T/$1" "$2" > "$R/mkenv-$1.log" 2>&1; ok "mkenv $1"
       grep -E "^(TIME|WARN)" "$R/mkenv-$1.log" | tee -a "$R/steps.txt"; }
echo "steps:$STEPS ncpu $NCPU arch $ARCH julia $JULIA_LABEL runner $RUNNER_LABEL" | tee -a "$R/steps.txt"
mk envR "$PWD/trees/bt-r6" || exit 1
mk envM main || exit 1
echo "vecmath.jl r6 $(md5f trees/bt-r6/src/utils/vecmath.jl) (expect 4a0baefe...); main BT $(git -C "$BTM" rev-parse HEAD)" | tee -a "$R/steps.txt"
julia --project="$T/envR" -e 'using Pkg; Pkg.status(["BeamTracking", "SIMD", "SIMDMathFunctions",
  "SLEEFPirates", "VectorizationBase", "HostCPUFeatures", "JET"]; mode=PKGMODE_MANIFEST)' > "$R/versions.txt" 2>&1
julia --project="$T/envR" -e 'using SIMDMathFunctions, BeamTracking
  VB = only(m for (k, m) in Base.loaded_modules if k.name == "VectorizationBase")
  f(s) = try s() catch e; "n/a" end
  println("main VectorizationBase: fma_fast ", f(() -> VB.fma_fast()), " register_size ", f(() -> VB.register_size()),
          " pick_vector_width F64 ", f(() -> VB.pick_vector_width(Float64)), " F32 ", f(() -> VB.pick_vector_width(Float32)))
  println("r6: _has_fma ", BeamTracking.VecMath._has_fma(Float64), " ", BeamTracking.VecMath._has_fma(Float32),
          "; julia ", VERSION, " CPU_NAME ", Sys.CPU_NAME, " sysimage target ", unsafe_string(Base.JLOptions().cpu_target))' 2>&1 | tail -3 | tee -a "$R/steps.txt"

if has tests; then
  st "vecmath_test r6"
  julia --project="$T/envR" -e "using Test, BeamTracking, SIMD; @testset \"vecmath\" begin include(\"$BTR/test/vecmath_test.jl\") end" \
    > "$R/vt.log" 2>&1; ok vt; grep -A3 "Test Summary" "$R/vt.log" | tee -a "$R/steps.txt"
  for s in R M; do bt=$BTR; [ $s = M ] && bt=$BTM
    st "suite $s ($bt)"
    julia --project="$T/env$s" "$PK/tests/runall.jl" "$bt" > "$R/suite-$s.log" 2>&1; ok "suite $s"
    grep -E "^ *(all|[A-Za-z_]+\.jl) +\|" "$R/suite-$s.log" | tee "$R/suite-$s-rows.txt" | tail -3
  done
fi

if has num || has numhalf; then
  N=$PK/num; mkdir -p "$N/var"
  awk '/^# Methods of Base.s functions/{exit} {print}' vecmath/vecmath-r6.jl > "$N/var/r6.jl"; echo end >> "$N/var/r6.jl"
  sed 's/^  muladd(fma(-zhi, y.hi, x.hi) + fma(-zhi, y.lo, x.lo), invy, zhi)$/  (fma(-zhi, y.hi, x.hi) + fma(-zhi, y.lo, x.lo)) * invy + zhi/' \
    "$N/var/r6.jl" > "$N/var/neg.jl"
  echo "neg differs from r6 in $(diff "$N/var/r6.jl" "$N/var/neg.jl" | grep -c '^>') line(s); var/r6.jl $(md5f "$N/var/r6.jl")" | tee -a "$R/steps.txt"
  cmp vecmath/vecmath-r6.jl trees/bt-r6/src/utils/vecmath.jl && echo "vecmath-r6.jl = trees/bt-r6" | tee -a "$R/steps.txt"
  export VARS=r6
  JL=(julia --project="$T/envR" --color=no)
  aud() { # label part [env...]
    local l=$1 p=$2; st "audit $l"; "${JL[@]}" -t auto "$N/audit.jl" "$R/audit-$l.jls" $p > "$R/audit-$l.log" 2>&1; ok "audit $l"
    tail -n 2 "$R/audit-$l.log" | tee -a "$R/steps.txt"; }
fi
if has num; then
  for s in specials dispatch; do st $s; "${JL[@]}" "$N/$s.jl" > "$R/$s.log" 2>&1; ok $s; tail -n 2 "$R/$s.log"; done
  aud f64 f64
  aud f64-rerun f64
  diff <(grep -v '^  (' "$R/audit-f64.log") <(grep -v '^  (' "$R/audit-f64-rerun.log") > /dev/null \
    && echo "    f64 rerun: identical lines" | tee -a "$R/steps.txt" || echo "    f64 rerun: DIFFERS" | tee -a "$R/steps.txt"
  st digest; "${JL[@]}" -t auto "$N/digest.jl" "$R/digest.jls" - > "$R/digest.log" 2>&1; ok digest; tail -n 3 "$R/digest.log"
  st "negative control (neg = r6 with tanh's quotient unfused)"
  ( export VARS=r6,neg ENTRIES=tanh FMS=true
    "${JL[@]}" -t auto "$N/audit.jl" "$T/neg64.jls" f64 > "$R/neg-tanh.log" 2>&1
    "${JL[@]}" -t auto "$N/audit.jl" "$T/neg32.jls" f32 >> "$R/neg-tanh.log" 2>&1 ); ok neg
  grep "^tanh" "$R/neg-tanh.log" | cut -c1-150
  export DEADLINE=$(( START + ${F32_BUDGET_MIN:-280} * 60 )); aud f32 f32; unset DEADLINE
fi
if has numhalf; then
  export HALF=1
  aud f64-half f64
  st widths; "${JL[@]}" "$N/widths.jl" > "$R/widths.log" 2>&1; ok widths
  export DEADLINE=$(( START + ${F32_BUDGET_MIN:-230} * 60 )); aud f32-half f32; unset DEADLINE
  unset HALF
  if [ $(( $(date +%s) - START )) -lt $(( 230 * 60 )) ]; then
    st expf32; "${JL[@]}" -t auto "$N/expf32.jl" "$R/expf32.jls" > "$R/expf32.log" 2>&1; ok expf32
  else echo "    expf32 skipped (time)" | tee -a "$R/steps.txt"; fi
fi

if has kern; then
  V=$T/vecmath-nofma.jl
  sed 's/^@inline _has_fma(::Type{T}) where {T} = Core.Intrinsics.have_fma(T)$/@inline _has_fma(::Type{T}) where {T} = false/' \
    trees/bt-r6/src/utils/vecmath.jl > "$V"
  grep -q "Core.Intrinsics.have_fma(T)$" "$V" && { echo "nofma sed failed"; exit 1; }
  bash ci/variant.sh "$V" "$T/bt-nofma" "$PWD/trees/bt-r6" | tee -a "$R/steps.txt"; mk envN "$T/bt-nofma" || exit 1
  K=$T/kern; mkdir -p "$K/res"; cp "$PK"/kern/*.jl "$K/"; cd "$K"
  NPART=4; NP=$NCPU; [ $NP -gt 4 ] && NP=4
  part() { julia -t 1 --project="$T/$2" sites.jl res/$1-$3.jls "" $3/$NPART > res/$1-$3.log 2>&1
           echo "    $1 part $3 exit $? $(tail -n 1 res/$1-$3.log)"; }
  export -f part; export T NPART
  st "sites M R M2 (4 parts), N (part 1), $NP at a time"
  { for k in $(seq $NPART); do echo "M envM $k"; echo "R envR $k"; echo "M2 envM $k"; done; echo "N envN 1"; } |
    xargs -P $NP -L 1 bash -c 'part $0 $1 $2' | tee -a "$R/steps.txt"
  for pr in "M R" "M M2" "R N"; do
    set -- $pr; o=res/cmp-$1-$2.txt; : > $o
    ks=$(seq $NPART); [ $2 = N ] && ks=1
    for k in $ks; do julia --project="$T/envM" cmp.jl res/$1-$k.jls res/$2-$k.jls >> $o 2>&1; done
    echo "    cmp $1 vs $2: $(grep -c '^DIFF' $o) differing cases; $(grep '^equal' $o | tr '\n' ' ')" | tee -a "$R/steps.txt"
  done
  cp res/cmp-*.txt "$R/"
  st "attr main, branch"
  for m in main branch; do
    ( julia -t 1 --project="$T/envR" attr.jl res/attr-A-$m.jls $m "" > res/attr-A-$m.log 2>&1; echo "    attr $m exit $?" ) &
  done; wait
  fs=$(grep -E "differing lanes [1-9]" res/attr-A-branch.log | sed -E 's/^\("([^"]+)".*/\1/; s/\.(s|c)$//' | sort -u | tr '\n' ' ')
  st "attr mix: $fs"
  for f in $fs; do echo $f; done | xargs -P $NP -I{} bash -c \
    'n=$(echo {} | tr ":^" "-p"); julia -t 1 --project="$T/envR" attr.jl res/attr-A-mix-$n.jls "mix:{}" "" > res/attr-A-mix-$n.log 2>&1; echo "    mix {} exit $?"'
  julia --project="$T/envR" cmpattr.jl res/M res/R $NPART A > "$R/cmpattr.txt" 2>&1; ok cmpattr
  head -5 "$R/cmpattr.txt"
  grep -h "differing lanes [1-9]" res/attr-A-branch.log | cut -c1-300 > "$R/attr-branch-diffs.txt"
  cp res/*.log "$R/" 2>/dev/null; tar czf "$R/kern-res.tgz" res; cd "$CI_ROOT"
fi

if has img; then
  if [ $ARM = 1 ]; then MT=generic; else MT="generic;sandybridge,-xsaveopt,clone_all;haswell,-rdrnd,base(1)"; fi
  echo "distribution CPU target: $MT" | tee -a "$R/steps.txt"
  rm -rf "$T/KindProbe"; cp -R "$PK/img/KindProbe" "$T/KindProbe"
  julia --project="$T/envR" -e 'using Pkg; Pkg.develop(path=ARGS[1]); Pkg.add("PrecompileTools")' "$T/KindProbe" > "$R/img-dev.log" 2>&1; ok "develop KindProbe"
  H=${JULIA_DEPOT_PATH:-$HOME/.julia}; [ -n "$JULIA_DEPOT_PATH" ] && H=${H%%[:;]*}; H=$(w "$H")
  lnk() { julia -e 'symlink(ARGS[1], ARGS[2]; dir_target=true)' "$1" "$2" || cp -R "$1" "$2"; }
  for d in dZ dJ; do mkdir -p "$T/$d"; for s in packages artifacts registries scratchspaces; do
    [ -e "$H/$s" ] && lnk "$H/$s" "$T/$d/$s"; done; done
  ls -la "$T/dZ" | tee -a "$R/steps.txt"
  st "build Z ($MT)"
  ( export JULIA_CPU_TARGET="$MT" JULIA_DEPOT_PATH="$T/dZ"
    julia --project="$T/envR" -e 'using Pkg; Pkg.precompile(["KindProbe"]; timing=true)' > "$R/build-Z.log" 2>&1 ); ok build-Z
  grep -iE "error|cannot" "$R/build-Z.log" | head -5
  ls -l "$T"/dZ/compiled/v*/{KindProbe,BeamTracking,BeamTrackingBeamlinesExt}/ 2>&1 | tee -a "$R/steps.txt"
  : > "$T/reps.txt"
  irun() { # label depot [julia flags]
    local l=$1 d=$2; shift 2; st "img run $l ($d $*)"
    JULIA_DEPOT_PATH="$T/$d" julia --project="$T/${IENV:-envR}" --color=no --trace-compile="$R/$l.tc" "$@" \
      "$PK/img/run.jl" "$R/$l.jls" "$T/reps.txt" time 1 > "$R/$l.log" 2>&1
    echo "    $l exit $? $(tail -n 1 "$R/$l.log") | run-time compiled: $(wc -l < "$R/$l.tc") total, $(grep -c BeamTracking "$R/$l.tc") BeamTracking, hasfma $(grep -c hasfma "$R/$l.tc")" | tee -a "$R/steps.txt"
    grep -E "HASFMA|cachepath|compiled/" "$R/$l.log" | head -4 | tee -a "$R/steps.txt"; }
  irun ZN dZ; irun ZN2 dZ
  [ $ARM = 0 ] && irun ZS dZ -C sandybridge
  st "Z depot after the runs (a recompiled cache would show here)"
  ls -l "$T"/dZ/compiled/v*/{KindProbe,BeamTracking,BeamTrackingBeamlinesExt}/ 2>&1 | tee -a "$R/steps.txt"
  JULIA_DEPOT_PATH="$T/dJ" julia --project="$T/envR" --pkgimages=no -e 'using KindProbe' > "$R/dJ.log" 2>&1
  irun JN dJ --pkgimages=no
  if [ $ARM = 1 ]; then # control: r6 without FMA (JIT), a subset of the cases
    V=$T/vecmath-nofma.jl
    sed 's/^@inline _has_fma(::Type{T}) where {T} = Core.Intrinsics.have_fma(T)$/@inline _has_fma(::Type{T}) where {T} = false/' \
      trees/bt-r6/src/utils/vecmath.jl > "$V"
    bash ci/variant.sh "$V" "$T/bt-nofma" "$PWD/trees/bt-r6" > /dev/null; mk envN "$T/bt-nofma"
    julia --project="$T/envN" -e 'using Pkg; Pkg.develop(path=ARGS[1]); Pkg.add("PrecompileTools")' "$T/KindProbe" >> "$R/img-dev.log" 2>&1
    mkdir -p "$T/dN"; for s in packages artifacts registries scratchspaces; do
      [ -e "$H/$s" ] && lnk "$H/$s" "$T/dN/$s"; done
    export KP_FILTER='^(bend_exact_small|quad_mk|quad_mk_strong|sagan_thick|rf_sk_sol|rad_bend_bk)$'
    IENV=envN irun NJ dN --pkgimages=no
    IENV=envR irun ZNsub dZ
    unset KP_FILTER
    PAIRS="ZN:ZN2 ZN:JN ZNsub:NJ"
  else PAIRS="ZN:ZN2 ZN:JN ZN:ZS"; fi
  for p in $PAIRS; do a=${p%%:*}; b=${p##*:}
    julia --project="$T/envR" "$PK/img/cmpd.jl" "$R/$a.jls" "$R/$b.jls" > "$R/cmp-$a-$b.txt" 2>&1
    echo "    $(tail -n 1 "$R/cmp-$a-$b.txt")" | tee -a "$R/steps.txt"
  done
fi

if has diag; then
  for s in R M; do st "perlane $s"; julia --project="$T/env$s" "$PK/diag/perlane.jl" > "$R/perlane-$s.log" 2>&1; ok "perlane $s"
    grep -E "failing|FAIL" "$R/perlane-$s.log" | tee -a "$R/steps.txt"; done
fi

if has perf; then
  ESRF=$(w "$PWD/run/pkg/perf")
  for r in 1 2 3; do for s in M R; do
    st "esr $s round $r"
    julia -t 1 --project="$T/env$s" "$ESRF/esr.jl" $s-$r "$R/esr-$s-$r.jls" > "$R/esr-$s-$r.log" 2>&1; ok "esr $s $r"
    grep "^ESR" "$R/esr-$s-$r.log" | cut -c1-200 | tee -a "$R/steps.txt"
  done; done
  julia -e 'using Serialization
    ld(x) = deserialize(joinpath(ARGS[1], "esr-$x.jls")).res
    for (a, b) in (("M-1", "R-1"), ("M-1", "M-2"), ("R-1", "R-2"))
      A, B = ld(a), ld(b)
      println("ESR final coordinates $a vs $b: ", join(("$k " * (isequal(A[k], B[k]) ? "equal" :
        "DIFFERENT ($(count(i -> !isequal(A[k][1][i], B[k][1][i]), eachindex(A[k][1]))) elements, rows $(unique(getindex.(findall(.!isequal.(A[k][1], B[k][1])), 1))[1:min(end, 12)]))") for k in sort(collect(keys(A)))), ", "))
    end' "$R" 2>&1 | tee -a "$R/steps.txt"
  for r in 1 2 3; do
    st "vspeed round $r"; julia -t 1 --project="$T/envR" "$ESRF/vspeed.jl" v$r > "$R/vspeed-$r.log" 2>&1; ok vspeed
  done
  grep -h "^VS" "$R"/vspeed-*.log | sort -k3,3 -k4,4 > "$R/vspeed.txt"
  st asm
  if [ $ARM = 1 ]; then julia --project="$T/envR" "$ESRF/asm_arm.jl" "$R/asm" > "$R/asm.log" 2>&1
  else julia --project="$T/envR" "$ESRF/asm_x86.jl" "$R/asm" > "$R/asm.log" 2>&1; fi; ok asm
  tar czf "$R/asm.tgz" -C "$R" asm && rm -rf "$R/asm"
fi
st done
