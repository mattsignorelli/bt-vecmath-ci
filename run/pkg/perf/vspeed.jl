# julia vspeed.jl <label>: ns per Vec of main (SIMDMathFunctions' methods of Base's functions,
# loaded) and of r6 (VecMath._f(x, Val(true))) in a run!-like loop that stores every output
# (sincos: s + c), Vec{8,Float64} and Vec{16,Float32}, interleaved, minimum of 15 x (20 loops);
# also whether the outputs are equal. From round 5's perf/vspeed.jl
using SIMDMathFunctions, BeamTracking, SIMD, Printf
const VM = BeamTracking.VecMath
const LABEL = ARGS[1]
println("cpu ", Sys.CPU_NAME, ", main = sin(Vec{8,Float64}) from ", which(sin, (Vec{8,Float64},)).module,
        ", r6 _has_fma ", VM._has_fma(Float64))
function run!(out::Vector{T}, f::F, x::Vector{T}, ::Val{W}) where {T,F,W}
  lane = SIMD.VecRange{W}(0)
  @inbounds for i in 1:W:length(x)
    out[lane + i] = f(x[lane + i])
  end
  out
end
const FN = Symbol.(split(get(ENV, "FN", "sin,cos,sincos,asin,acos,atan,exp,sinh,cosh,tanh,log"), (',', ':')))
funr6(n) = n === :sincos ? (@eval @inline x -> ((s, c) = $(VM)._sincos(x, Val(true)); s + c)) :
           (@eval @inline x -> $(VM).$(Symbol(:_, n))(x, Val(true)))
funmain(n) = n === :sincos ? (@eval @inline x -> ((s, c) = sincos(x); s + c)) : (@eval @inline x -> $n(x))
function bench(n, ::Type{T}, ::Val{W}, fs) where {T,W}
  x = T[0.3 + 0.4 * sin(1.7i) + (n === :log) for i in 1:8192]
  os = [run!(similar(x), f, x, Val(W)) for f in fs]
  neq = count(i -> !isequal(os[1][i], os[2][i]), eachindex(x))
  best = fill(Inf, length(fs)); o = similar(x)
  for _ in 1:15, (k, f) in enumerate(fs)
    t = @elapsed(for _ in 1:20; run!(o, f, x, Val(W)); end) / 20 / (8192 ÷ W) * 1e9
    best[k] = min(best[k], t)
  end
  @printf("VS %s %-7s %-7s main=%.2f r6=%.2f ratio %.3f  lanes ≠ %d\n", LABEL, n, T, best[1], best[2],
          best[2] / best[1], neq)
  flush(stdout)
end
for (T, W) in ((Float64, 8), (Float32, 16)), n in FN
  Base.invokelatest(bench, n, T, Val(W), [funmain(n), funr6(n)])
end
