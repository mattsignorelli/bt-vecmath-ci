# Sourced by the audit jobs (cwd = CI repo root, this directory = run/audit). Sets A (this dir),
# T (scratch), helpers; every step is logged to $RESULTS/steps.txt
set -o pipefail
A=$PWD/run/audit; T=${RUNNER_TEMP:-/tmp}; RESULTS=${RESULTS:-$T/results}; mkdir -p "$RESULTS"
export JULIA_PKG_PRECOMPILE_AUTO=0 JULIA_PKG_GC_AUTO=0
log() { echo "== $(date +%T) $*" | tee -a "$RESULTS/steps.txt"; }
sums() { md5sum "$@" | tee -a "$RESULTS/steps.txt"; }
# strip_vm <vecmath.jl> <out>: the module without the methods of Base's functions (as r5 numerics)
strip_vm() { awk '/^# Methods of Base.s functions/{exit} {print}' "$1" > "$2"; echo end >> "$2"; }
# timed <label> <cmd...>: wall s and peak RSS (largest process) into $RESULTS/time.txt
timed() { local l=$1; shift; local s=$(date +%s.%N) e
  if [ -x /usr/bin/time ] && /usr/bin/time -f %M true >/dev/null 2>&1; then /usr/bin/time -f "$l maxrss_kB %M" -a -o "$RESULTS/time.txt" "$@"; e=$?
  else echo "$l maxrss_kB n/a (no /usr/bin/time)" >> "$RESULTS/time.txt"; "$@"; e=$?; fi
  echo "$l wall_s $(awk -v a="$s" -v b="$(date +%s.%N)" 'BEGIN{printf "%.1f", b-a}') exit $e" >> "$RESULTS/time.txt"; return $e; }
# versions of the vector-math packages main resolves to (header: SMF 0.1.3, SLEEFPirates 0.6.46,
# VectorizationBase 0.21.74)
pkgver() { awk '/^\[\[deps\./{p=$0} /^version = /{if (p ~ /SIMDMathFunctions|SLEEFPirates|VectorizationBase|HostCPUFeatures|deps\.SIMD\]/) print p, $3}' \
  "$1/Manifest.toml" | tee -a "$RESULTS/steps.txt"; }
sums vecmath/vecmath-r5.jl vecmath/vecmath-r6.jl trees/bt-r6/src/utils/vecmath.jl
# addswap [size]: extra swap on Linux runners (a runner out of memory is shut down without results)
addswap() { [ "$(uname)" = Linux ] && command -v sudo > /dev/null || return 0
  sudo fallocate -l "${1:-16G}" /mnt/audit.swap && sudo chmod 600 /mnt/audit.swap &&
    sudo mkswap /mnt/audit.swap > /dev/null && sudo swapon /mnt/audit.swap
  free -m | tee -a "$RESULTS/steps.txt"; }
