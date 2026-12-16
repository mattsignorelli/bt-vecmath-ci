#!/bin/bash
# mech counts: instructions executed by R track! calls of each loss cell (callgrind, collection
# only around the calls: tkern.jl mode cg<R>, vg.c), code for Zen 3 (-C znver3,
# --pkgimages=no as in static.sh). Deterministic on a VM; no hardware counters needed.
source run/common.sh
# (-C, not JULIA_CPU_TARGET: that sets only the target of package images; with -C main's
# HostCPUFeatures is frozen at znver3 (AVX2), matching the JIT target under valgrind)
JL="$JL -C znver3"; PI=--pkgimages=no; export PI JL
log apt; (sudo apt-get update -qq && sudo apt-get install -y -qq valgrind) > $R/apt.log 2>&1 &
log A envs; mkenvs; wait; valgrind --version >> $R/stages.txt
gcc -O1 -shared -fPIC -o $T/libvg.so $RUN/vg.c >> $R/stages.txt 2>&1; export LIBVG=$T/libvg.so
log warm; warm
log calib; calib
VG="valgrind --tool=callgrind --instr-atstart=no --collect-atstart=no --smc-check=all-non-file --error-limit=no"
export VG
# smoke: Julia under valgrind (host CPU as valgrind reports it, JIT target)
s=$SECONDS; timeout 20m $VG --callgrind-out-file=$T/smoke.out $JL $PI -e \
  'println("SMOKE ", Sys.CPU_NAME, " ", unsafe_string(Base.JLOptions().cpu_target))' > $R/smoke.log 2>&1
echo "smoke exit $? $((SECONDS-s)) s $(grep SMOKE $R/smoke.log)" >> $R/stages.txt
# runc "<variant>/<cell>/<R>/<k>": one valgrind process; Ir of the dump "kernel"
runc() { IFS=/ read v c r k <<< "$1"; name=${c%%|*}; set -- ${c#*|}; read e s < <(envof $v)
  nt=$(grep -F "NT $c " $R/nt.txt | awk '{print $NF}'); nt=$(( (${nt:-40} + 3) / 4 ))
  tag=$(echo "$name-$1-$2-$3" | tr -d ' '); o=$R/cg/$v/$tag-R$r-$k; mkdir -p $o; t0=$SECONDS
  timeout 75m $VG --callgrind-out-file=$o/cg.out $JL --gcthreads=1 $PI --project=$e $RUN/tkern.jl \
    "$name" $1 $2 $3 $nt cg$r $s > $o/log.txt 2>&1; x=$?
  ir=$(for f in $o/cg.out*; do grep -q "Client Request: kernel" $f && grep -m1 '^summary:\|^totals:' $f; done | awk '{print $2}' | head -1)
  echo "CG $v $tag nt $nt R $r run $k Ir ${ir:--} exit $x $((SECONDS-t0)) s | $(grep -h '^TK\|^INFO' $o/log.txt | tr '\n' ' ')"
  rm -f $o/cg.out*; }
export -f runc envof
# controls first: determinism (run 2), linearity (R 4 = 2 x R 2), then all variants x cells (R 2)
log D counts
{ for v in main r6; do echo "$v/${CELLS[0]}/2/1"; echo "$v/${CELLS[0]}/2/2"; echo "$v/${CELLS[0]}/4/1"; done
  for c in "${CELLS[@]:1}"; do for v in $VARS; do echo "$v/$c/2/1"; done; done
  for v in r6smf r6inl r5 fmaonly; do echo "$v/${CELLS[0]}/2/1"; done
  echo "r6/${CELLS[1]}/2/2"; echo "main/${CELLS[1]}/2/2"
  for v in r6 r6inl main; do echo "$v/${CELLS[6]}/2/2"; done; } > $R/cg-jobs.txt
xargs -P 4 -I{} bash -c 'runc "{}"' < $R/cg-jobs.txt > $R/counts.txt 2>&1
log done
