#!/bin/bash
source run/lib.sh
cm() { if command -v cygpath >/dev/null; then cygpath -m "$1"; else echo "$1"; fi; }
mkdir -p $TMP/bt && cp -r trees/bt-r6/. $TMP/bt/
cp run/vecmath.jl $TMP/bt/src/utils/vecmath.jl
cp run/vecmath_test.jl $TMP/bt/test/vecmath_test.jl
echo "md5 new vecmath $(md5f run/vecmath.jl) test $(md5f run/vecmath_test.jl) oldtest $(md5f run/vecmath_test-r6.jl) repo-old-test $(md5f trees/bt-r6/test/vecmath_test.jl)"
diff <(grep -v '^\s*#' trees/bt-r6/src/utils/vecmath.jl) <(grep -v '^\s*#' run/vecmath.jl) > $RESULTS/codediff.txt
echo "codelines diff rc $? lines $(wc -l < $RESULTS/codediff.txt)"
mk env $TMP/bt || exit 1
cat > $TMP/pred.jl <<'EOT'
using Test
ok(y, r, T) = isapprox(y, r; rtol=sqrt(eps(T)), atol=floatmin(T))
@testset "predicate" for T in (Float32, Float64)
  s = nextfloat(zero(T))
  @test ok(zero(T), s, T); @test ok(nextfloat(one(T)), one(T), T)
  @test !ok(2floatmin(T), s, T); @test !ok(T(1.001), one(T), T); @test !(zero(T) ≈ s)
end
EOT
BTD=$(cm $TMP/bt)
ts fixed
julia --project=$TMP/env -e "using Test, BeamTracking, SIMD; @testset \"vecmath\" begin include(\"$BTD/test/vecmath_test.jl\") end" > $RESULTS/fixed.log 2>&1; echo "fixed exit $?"
grep -A40 "Test Summary" $RESULTS/fixed.log | head -40
ts old
cp run/vecmath_test-r6.jl $TMP/old_test.jl
julia --project=$TMP/env -e "using Test, BeamTracking, SIMD; @testset \"vecmath\" begin include(\"$(cm $TMP/old_test.jl)\") end" > $RESULTS/old.log 2>&1; echo "old exit $?"
grep -A40 "Test Summary" $RESULTS/old.log | head -40
grep -B3 -A12 "Test Failed" $RESULTS/old.log | head -60
ts pred
julia --project=$TMP/env $(cm $TMP/pred.jl) > $RESULTS/pred.log 2>&1; echo "pred exit $?"; grep -A6 "Test Summary" $RESULTS/pred.log
ts done
