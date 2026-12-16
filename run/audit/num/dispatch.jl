# julia dispatch.jl (SIMDMathFunctions NOT loaded): the methods of Base's functions for Vec are
# VecMath's (SIMD.jl's for exp2, log2, log10, ^), and Base.f(Vec) gives VecMath's FMA path where
# the compiled code has FMA, else the path without FMA: per entry, type, width (full, half, 2 and
# 4 lanes) on 2^20 points, lanes differing from _f(x, Val(true)) and from _f(x, Val(false)).
# Control: the lanes where the two paths differ (must be > 0 for some entries, or the check
# cannot tell them apart). Also: every width gives the lanes of the full width
using BeamTracking, SIMD, Printf
@assert !isdefined(Main, :SIMDMathFunctions) && Base.identify_package("SIMDMathFunctions") !== nothing
const VM6 = BeamTracking.VecMath
include(joinpath(@__DIR__, "sets.jl"))
const ENTRIES = [:sin, :cos, :sincos_s, :sincos_c, :asin, :acos, :atan, :exp, :sinh, :cosh, :tanh, :log]
hasfma(::Type{T}) where {T} = Core.Intrinsics.have_fma(T)
println("julia ", VERSION, " cpu ", Sys.CPU_NAME, " have_fma ", hasfma(Float64), " ", hasfma(Float32))
for (T, W) in ((Float64, 8), (Float32, 16))
  ms = [(f, which(getfield(Base, f), (Vec{W,T},)).module) for f in
        (:sin, :cos, :sincos, :asin, :acos, :atan, :exp, :sinh, :cosh, :tanh, :log, :exp2, :log2, :log10, :tan)]
  println("Vec{$W,$T}: ", join(["$f=$m" for (f, m) in ms], " "))
  println("  ^: ", which(^, (Vec{W,T}, Vec{W,T})).module, " hypot: ", which(hypot, (Vec{W,T}, Vec{W,T})).module)
end
vf(n, fm) = n === :sincos_s ? (x -> VM6._sincos(x, fm)[1]) : n === :sincos_c ? (x -> VM6._sincos(x, fm)[2]) :
            (x -> getfield(VM6, Symbol(:_, n))(x, fm))
bf(n) = n === :sincos_s ? (x -> sincos(x)[1]) : n === :sincos_c ? (x -> sincos(x)[2]) : getfield(Base, n)
function ap(f::F, xs::Vector{T}, ::Val{W}) where {F,T,W}
  y = similar(xs)
  @inbounds for i in 1:W:length(xs); vstore(f(vload(Vec{W,T}, xs, i)), y, i); end
  return y
end
ctl = 0
for (T, Wf) in ((Float64, 8), (Float32, 16)), n in ENTRIES
  xs = pts(n, T, 2^20)
  yt = ap(vf(n, Val(true)), xs, Val(Wf)); yf = ap(vf(n, Val(false)), xs, Val(Wf))
  dpath = count(.!isequal.(yt, yf)); global ctl += dpath
  for W in unique((Wf, Wf ÷ 2, 4, 2))
    yb = ap(bf(n), xs, Val(W))
    @printf("%-8s %-7s W=%-2d  Base≠Val(true) %8d  Base≠Val(false) %8d  (Val(true)≠Val(false) %d)\n",
            n, T, W, count(.!isequal.(yb, yt)), count(.!isequal.(yb, yf)), dpath)
  end
end
println("control: lanes where the paths differ, all entries: ", ctl)
