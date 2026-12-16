# julia cmp.jl <dirA> <dirB> <label>: per function/type/width, lanes that differ (isequal), and for
# those the max error of A and of B in ulps of the BigFloat result (inputs as bit.jl)
using Printf
include(joinpath(@__DIR__, "bitin.jl"))
A, B, L = ARGS
for T in (Float64, Float32), W in (T === Float64 ? (4, 8) : (8, 16)), f in FUNS
  fa, fb = joinpath(A, "$(nameof(f))-$T-$W.bin"), joinpath(B, "$(nameof(f))-$T-$W.bin")
  (isfile(fa) && isfile(fb)) || (println("CMP $L $(nameof(f)) $T W $W missing"); continue)
  a = reinterpret(T, read(fa)); b = reinterpret(T, read(fb)); x = inputs(f, T)
  f === sincos && (x = vcat(x, x))
  d = findall(i -> !isequal(a[i], b[i]), eachindex(a))
  ea = eb = 0.0
  for i in d
    xi = big(x[i]); y = f === sincos ? (i <= length(x) ÷ 2 ? sin(xi) : cos(xi)) : f(xi)
    u = eps(T(y)); ea = max(ea, Float64(abs(a[i] - y)/u)); eb = max(eb, Float64(abs(b[i] - y)/u))
  end
  @printf("CMP %-12s %-6s %-7s W %2d differ %7d of %8d  maxulp A %.3f B %.3f\n", L, nameof(f), T, W,
          length(d), length(a), ea, eb)
end
