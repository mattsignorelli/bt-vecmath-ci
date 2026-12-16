#!/bin/bash
# Audit item 4: kernel-level bitwise r6 vs main with cov/sites' sites.jl (all 4,867 cases; 4
# single-threaded parts in parallel), main twice (determinism); differing cases attributed with
# attr.jl (r6 env plus SIMDMathFunctions: hook returning main's / r6's methods, then r6's result
# of one function at a time) and cmpattr.jl. Results: cmp-*.txt, cmpattr.txt, attr-*.log, *.log
source run/audit/common.sh
S=$A/sites; W=$T/sites; mkdir -p "$W/res"; cd "$W"
log "mkenv r6 + main"
bash "$OLDPWD/ci/mkenv.sh" "$T/envR" "$OLDPWD/trees/bt-r6" > "$RESULTS/mkenv-r6.log" 2>&1 || { tail -40 "$RESULTS/mkenv-r6.log"; exit 1; }
bash "$OLDPWD/ci/mkenv.sh" "$T/envM" main > "$RESULTS/mkenv-main.log" 2>&1 || { tail -40 "$RESULTS/mkenv-main.log"; exit 1; }
pkgver "$T/envM"
NP=4
bw() { # bw <tag> <env>: sites.jl in NP parts
  for k in $(seq 1 $NP); do
    ( julia --project="$2" --color=no -t 1 "$S/sites.jl" res/$1-$k.jls "" $k/$NP > res/$1-$k.log 2>&1
      echo "== $1 part $k exit $? $(tail -n 1 res/$1-$k.log)" ) &
  done; wait
}
for t in main r6 main2; do # (main2: main again, determinism)
  s0=$(date +%s); log "sites $t"; bw $t "$T/env$([ $t = r6 ] && echo R || echo M)"; log "sites $t wall $(( $(date +%s)-s0 )) s"
done
cmpall() { : > "$RESULTS/cmp-$1-$2.txt"
  for k in $(seq 1 $NP); do julia --project="$T/envM" "$S/cmp.jl" res/$1-$k.jls res/$2-$k.jls >> "$RESULTS/cmp-$1-$2.txt" 2>&1; done
  log "cmp $1 $2: $(grep '^equal' "$RESULTS/cmp-$1-$2.txt" | tr '\n' ' ')"; }
cmpall main main2; cmpall main r6
RX=$(julia --project="$T/envM" "$S/difnames.jl" res/main res/r6 $NP 2> "$RESULTS/difnames.txt"); cat "$RESULTS/difnames.txt"
if [ "$RX" != NONE ]; then
  MODES="main branch mix:sin:cos mix:sin mix:cos mix:sincos mix:exp mix:sinh mix:cosh mix:tanh mix:asin mix:acos mix:atan mix:log mix:^ mix:tan mix:asinh mix:acosh mix:atanh mix:log10 mix:log2 mix:exp2 mix:hypot mix:log1p mix:expm1 mix:cbrt mix:exp10"
  log "attr modes: $MODES"; i=0
  for m in $MODES; do
    n=$(echo $m | tr ':' '-')
    ( julia --project="$T/envR" --color=no -t 1 "$S/attr.jl" res/attr-A-$n.jls $m "$RX" > res/attr-A-$n.log 2>&1
      echo "== attr $m exit $?" ) &
    i=$((i+1)); [ $((i % 4)) = 0 ] && wait
  done; wait
  julia --project="$T/envM" "$S/cmpattr.jl" res/main res/r6 $NP A > "$RESULTS/cmpattr.txt" 2>&1; head -n 5 "$RESULTS/cmpattr.txt"
fi
cp res/*.log "$RESULTS/" 2>/dev/null; mkdir -p "$RESULTS/jls"; cp res/*.jls "$RESULTS/jls/"
log done
