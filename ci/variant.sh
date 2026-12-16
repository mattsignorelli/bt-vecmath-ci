#!/bin/bash
# Copies a BeamTracking tree with another src/utils/vecmath.jl swapped in.
#   bash ci/variant.sh <vecmath.jl> <new tree> [base tree, default trees/bt-r6]
set -e
V=$1; OUT=$2; BASE=${3:-$(dirname "$0")/../trees/bt-r6}
[ -f "$V" ] && [ -f "$BASE/src/utils/vecmath.jl" ] || { echo "usage: variant.sh <vecmath.jl> <out> [base]"; exit 1; }
rm -rf "$OUT"; mkdir -p "$OUT"; cp -R "$BASE"/. "$OUT"/
cp "$V" "$OUT/src/utils/vecmath.jl"
echo "variant $OUT: $(basename "$BASE") + $V ($( (md5sum "$V" 2>/dev/null || md5 -q "$V") | cut -c1-32))"
