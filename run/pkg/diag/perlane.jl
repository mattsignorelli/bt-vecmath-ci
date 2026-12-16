# julia perlane.jl: vecmath_test.jl's "Per-lane functions" check (SIMD.jl's exp2, log2, log10, ^
# per lane) printing every lane where the result is neither ≈ Base's nor NaN where Base's is NaN
using BeamTracking, SIMD
vm_base(f, x) = try f(x) catch; oftype(x, NaN) end
for T in (Float64, Float32)
  xs = T[-Inf, -3, -1, -0.5, -0.0, 0.25, 1, 1.5, 3, 40, Inf, NaN, 0.9, -0.9, 1e-30, -1e30]
  v = Vec{16,T}(Tuple(xs))
  for (nm, f) in (("exp2", exp2), ("log2", log2), ("log10", log10), ("x^1.5", x -> x^T(1.5)),
                  ("(-2)^x", x -> T(-2)^x), ("x^x", x -> x^x))
    y = f(v); bad = 0
    for i in 1:16
      isfinite(xs[i]) || continue
      r = vm_base(f, xs[i]); okl = isnan(r) ? isnan(y[i]) : y[i] ≈ r
      okl || (bad += 1; println("FAIL $T $nm x=$(xs[i]) vec=$(y[i]) base=$r"))
    end
    println("$T $nm: $bad failing lanes; method ", which(f === exp2 || f === log2 || f === log10 ? f : (^), f === exp2 || f === log2 || f === log10 ? (typeof(v),) : (typeof(v), typeof(v))).module)
  end
end
