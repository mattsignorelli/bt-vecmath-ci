#!/bin/bash
# mech under valgrind, native target = the CPU valgrind reports (Haswell: AVX2, FMA, no AVX-512),
# so all variants, main's HostCPUFeatures included (hcf), see an AVX2 CPU like Perlmutter's Zen 3.
#  D: instructions of R track! calls per loss cell (callgrind, tkern.jl cg<R>, vg.c)
#  B': code shape (mech.jl) and the 22 functions (fun22.jl) under valgrind --tool=none
source run/common.sh
PI=--pkgimages=no; export PI
log apt; (sudo apt-get update -qq && sudo apt-get install -y -qq valgrind) > $R/apt.log 2>&1 &
log A envs; mkenvs; hcf; wait; valgrind --version >> $R/stages.txt
gcc -O1 -shared -fPIC -o $T/libvg.so $RUN/vg.c >> $R/stages.txt 2>&1; export LIBVG=$T/libvg.so
log warm; warm
log calib; calib
VG="valgrind --tool=callgrind --instr-atstart=no --collect-atstart=no --smc-check=all-non-file --error-limit=no"
VN="valgrind --tool=none --smc-check=all-non-file"
export VG VN
s=$SECONDS; timeout 20m $VN $JL $PI --project=$T/env-main -e \
  'using HostCPUFeatures; println("SMOKE ", Sys.CPU_NAME, " ", unsafe_string(Base.JLOptions().cpu_target), " pvw64 ", pick_vector_width(Float64), " fma ", fma_fast())' > $R/smoke.log 2>&1
echo "smoke exit $? $((SECONDS-s)) s $(grep SMOKE $R/smoke.log)" >> $R/stages.txt
runc() { IFS=/ read v c r k <<< "$1"; name=${c%%|*}; set -- ${c#*|}; read e s < <(envof $v)
  nt=$(grep -F "NT $c " $R/nt.txt | awk '{print $NF}'); nt=$(( (${nt:-40} + 3) / 4 ))
  tag=$(echo "$name-$1-$2-$3" | tr -d ' '); o=$R/cg/$v/$tag-R$r-$k; mkdir -p $o; t0=$SECONDS
  timeout 75m $VG --callgrind-out-file=$o/cg.out $JL --gcthreads=1 $PI --project=$e $RUN/tkern.jl \
    "$name" $1 $2 $3 $nt cg$r $s > $o/log.txt 2>&1; x=$?
  ir=$(for f in $o/cg.out*; do grep -q "Client Request: kernel" $f && grep -m1 '^summary:\|^totals:' $f; done | awk '{print $2}' | head -1)
  echo "CG $v $tag nt $nt R $r run $k Ir ${ir:--} exit $x $((SECONDS-t0)) s | $(grep -h '^TK\|^INFO' $o/log.txt | tr '\n' ' ')"
  rm -f $o/cg.out*; }
runb() { v=${1%%/*}; c=${1#*/}; name=${c%%|*}; set -- ${c#*|}; read e s < <(envof $v)
  tag=$(echo "$name-$1-$2-$3" | tr -d ' '); o=$R/mech/$v/$tag; mkdir -p $o
  timeout 60m $VN $JL $PI --project=$e $RUN/mech.jl $o "$name" $1 $2 $3 $s > $o/log.txt 2>&1; echo "mech $v $tag exit $?"; }
export -f runc runb envof
log D counts
{ for v in main r6; do echo "$v/${CELLS[0]}/2/1"; echo "$v/${CELLS[0]}/2/2"; echo "$v/${CELLS[0]}/4/1"; done
  for c in "${CELLS[@]:1}"; do for v in $VARS; do echo "$v/$c/2/1"; done; done
  for v in r6smf r6inl r5 fmaonly; do echo "$v/${CELLS[0]}/2/1"; done
  for v in r6 r6inl main; do echo "$v/${CELLS[6]}/2/2"; done; } > $R/cg-jobs.txt
xargs -P 4 -I{} bash -c 'runc "{}"' < $R/cg-jobs.txt > $R/counts.txt 2>&1
log "B' mech under valgrind"
for v in main r6smf r6 r6inl; do for c in "${CELLS[@]}"; do echo "$v/$c"; done; done |
  xargs -P 4 -I{} bash -c 'runb "{}"' >> $R/stages.txt 2>&1
for d in $R/mech/*/*/; do echo "$d $(grep -h '^MECH\|^TOTAL' $d/log.txt | tr '\n' ' ')"; done > $R/mech-summary.txt
log "C' fun22 under valgrind"
for v in main r6 r6inl; do
  timeout 40m $VN $JL $PI --project=$T/env-$v $RUN/fun22.jl $R/fun22/$v > $R/fun22-$v.log 2>&1; echo "fun22 $v exit $?" >> $R/stages.txt; done
for f in $R/fun22/r6/*.s; do for v in r6inl main; do
  cmp -s $f $R/fun22/$v/$(basename $f) && echo "SAME $(basename $f) r6 $v" || echo "DIFF $(basename $f) r6 $v"; done
done > $R/fun22-cmp.txt
log done
