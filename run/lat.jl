# julia lat.jl: latency of the 11 vector functions (dependent chain x <- x0 + 1e-30 f(x), so each
# call waits for the previous result; values stay at x0) for Vec{W,T} with the widths of launch!
# (64 and 32 bytes), as a kernel with few particles sees them; min of 7 samples, ns per call.
using BeamTracking, SIMD, BenchmarkTools, Printf
sc(x) = ((s, c) = sincos(x); s + c)
const FUNS = (sin, cos, sc, asin, acos, atan, exp, sinh, cosh, tanh, log)
const NAMES = ("sin", "cos", "sincos", "asin", "acos", "atan", "exp", "sinh", "cosh", "tanh", "log")
rng(n) = n in ("asin", "acos") ? (-0.95, 0.95) : n == "log" ? (0.05, 20.0) :
         n in ("exp", "sinh", "cosh", "tanh") ? (-5.0, 5.0) : (-6.0, 6.0)
function chain(f::F, x0::V, n) where {F,V}
  x = x0; e = V(1f-30)
  for _ in 1:n
    x = muladd(e, f(x), x0)
  end
  x
end
for (T, Ws) in ((Float64, (8, 4)), (Float32, (16, 8))), W in Ws, (n, f) in zip(NAMES, FUNS)
  a, b = rng(n)
  x0 = Vec{W,T}(ntuple(i -> T(a + (b - a)*((i*0.6180339887498949) % 1)), W))
  chain(f, x0, 10)
  t = @belapsed chain($f, $x0, 1000) samples=7 evals=1
  @printf("LAT %-7s %-7s W %2d ns/call %.3f\n", n, T, W, 1e9*t/1000)
end
