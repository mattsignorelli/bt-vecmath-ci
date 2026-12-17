# Sourced by the r7 NERSC job scripts. Variants: main (BeamTracking 44385db), r6 (trees/bt-r6,
# vecmath.jl md5 4a0baefe), r6est (r6 + vecmath-r6est.jl, md5 bad6eb96). Julia version JV (default
# 1.13.4; 1.10.13 for the lts round): base env + depot $W/base-$JV (mkbase.sh: main, Beamlines
# e0c758c, SciBmad fab8be7, workload off), variants $W/<v>-$JV/{env,depot} (mkvariant.sh).
# On a GitHub runner (CI_ROOT set; the smoke test of these scripts): envs $RUNNER_TEMP/env-<v>
# (ci/mkenv.sh), julia from PATH, no pinning, and SMOKE sizes.
unset JULIA_PROJECT JULIA_LOAD_PATH JULIA_DEPOT_PATH JULIA_CPU_TARGET
export JULIA_PKG_PRECOMPILE_AUTO=0 JULIA_PKG_GC_AUTO=0
JV=${JV:-1.13.4}; S=${S:-$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)}  # the scripts
VARIANTS=(main r6 r6est)
if [ -n "${CI_ROOT:-}" ]; then
  W=$RUNNER_TEMP/r7; J=julia; PIN1=; PIN8=; SMOKE=${SMOKE:-1}
  envof() { E=$RUNNER_TEMP/env-$1; D=; }
else
  W=$SCRATCH/vecport/r7; J=$SCRATCH/jl/julia-$JV/bin/julia; PIN1="taskset -c 8"; PIN8="taskset -c 8-15"
  SMOKE=${SMOKE:-0}
  # envof <variant>: E project, D depot path (own depot first, never write into depot1)
  envof() { case $1 in
    main) E=$W/base-$JV/env1; D=$W/dt-$JV/main:$W/base-$JV/depot1;;
    *) E=$W/$1-$JV/env; D=$W/dt-$JV/$1:$W/$1-$JV/depot:$W/base-$JV/depot1;; esac; }
fi
# [PFX=<command prefix>] jl <variant> <julia args...>: julia in the variant's env, after the
# prefix (pinning, perf stat). dt-*: per-variant top depots for anything compiled at run time, so
# the jobs never write into the built depots
jl() { local v=$1; shift; envof $v; [ -n "$D" ] && mkdir -p ${D%%:*}
  env ${D:+JULIA_DEPOT_PATH=$D} ${PFX:-} $J --startup-file=no --project=$E "$@"; }
hdr() { grep -m1 "model name" /proc/cpuinfo; hostname; date; echo "julia $JV $($J --version)"; }
mkdir -p $W/res
