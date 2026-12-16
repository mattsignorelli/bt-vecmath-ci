# Sourced by the arm jobs (run/<job>.sh, cwd = CI repo root): CPU count, memory, parallelism,
# timestamps, mk (ci/mkenv.sh into $TMP/<name>, log in $RESULTS)
set -o pipefail
T0=$(date +%s)
ts() { echo "== $(date -u +%T) (+$(( $(date +%s) - T0 )) s) $*"; }
if [ "$(uname)" = Darwin ]; then NCPU=$(sysctl -n hw.ncpu); MEMG=$(( $(sysctl -n hw.memsize) / 1073741824 ))
else NCPU=$(nproc); MEMG=$(( $(awk '/MemTotal/{print $2}' /proc/meminfo) / 1048576 )); fi
NP=$(( MEMG / 3 )); [ $NP -gt $NCPU ] && NP=$NCPU; [ $NP -lt 1 ] && NP=1   # parallel Julia processes
TMP=${RUNNER_TEMP:-/tmp}; export SRC=$TMP/src
BTR=$CI_ROOT/trees/bt-r6; BTM=$SRC/BT-main
echo "ncpu $NCPU mem $MEMG GB parallel $NP; $(julia --version); $RUNNER_LABEL julia $JULIA_LABEL; $(uname -a)"
mk() { ts "mkenv $1 $2"; bash ci/mkenv.sh "$TMP/$1" "$2" > "$RESULTS/mkenv-$1.log" 2>&1; local rc=$?
       grep -E "^(TIME|WARN)" "$RESULTS/mkenv-$1.log"; echo "mkenv $1 exit $rc"; return $rc; }
md5f() { (md5sum "$1" 2>/dev/null || md5 -r "$1") | cut -c1-32; }
