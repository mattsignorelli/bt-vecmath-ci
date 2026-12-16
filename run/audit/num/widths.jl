# julia widths.jl: main (SIMDMathFunctions) at the narrower widths against its full width (8 lanes
# Float64, 16 Float32), per entry on 2^14 and 2^20 points: differing lanes, max ulp distance, max
# error of each width on the 2^14 set (MPFR 256 bits, rounded to Float64 for Float32). Header:
# "up to 410 of 2^14 lanes differed there from the full width, within the same maximum error"
using SIMDMathFunctions, SIMD, Printf
include(joinpath(@__DIR__, "sets.jl"))
const ENTRIES = [:sin, :cos, :sincos_s, :sincos_c, :asin, :acos, :atan, :exp, :sinh, :cosh, :tanh, :log]
bf(n) = n === :sincos_s ? (x -> sincos(x)[1]) : n === :sincos_c ? (x -> sincos(x)[2]) : getfield(Base, n)
bn(n) = n === :sincos_s ? sin : n === :sincos_c ? cos : getfield(Base, n)
function ap(f::F, xs::Vector{T}, ::Val{W}) where {F,T,W}
  y = similar(xs)
  @inbounds for i in 1:W:length(xs); vstore(f(vload(Vec{W,T}, xs, i)), y, i); end
  return y
end
ud(a::T, b::T) where {T} = isfinite(a) && isfinite(b) && signbit(a) == signbit(b) ?
  abs(Int(reinterpret(Signed, a)) - Int(reinterpret(Signed, b))) : (isequal(a, b) ? 0 : typemax(Int))
function maxerr(y::Vector{T}, xs, n) where {T}
  e = 0.0
  for i in eachindex(xs)
    r = bn(n)(BigFloat(xs[i]; precision=256)); r64 = T(r)
    (isfinite(r64) && isfinite(y[i])) || continue
    e = max(e, Float64(abs(BigFloat(y[i]) - r) / BigFloat(eps(r64))))
  end
  return e
end
for (T, Wf) in ((Float64, 8), (Float32, 16)), n in ENTRIES, len in (2^14, 2^20)
  xs = pts(n, T, len, 2); yf = ap(bf(n), xs, Val(Wf))
  for W in unique((Wf ÷ 2, Wf ÷ 4, 2))
    yw = ap(bf(n), xs, Val(W)); d = findall(.!isequal.(yw, yf))
    s = @sprintf("%-8s %-7s n=%-7d W=%-2d vs W=%d: differ %6d  max dist %s", n, T, len, W, Wf, length(d),
                 isempty(d) ? "0" : string(maximum(ud.(yw[d], yf[d]))))
    len == 2^14 && (s *= @sprintf("  maxerr W=%d %.4f  W=%d %.4f", W, maxerr(yw, xs, n), Wf, maxerr(yf, xs, n)))
    println(s)
  end
end
