# julia [-C cpu] -t N dispatch32.jl: Base.f(Vec{W,Float32}) (VecMath's methods, SIMDMathFunctions
# not loaded) against VecMath's _f(x, Val(true)) and _f(x, Val(false)) on all 2^32 inputs, W = 16
# and 8 (bitwise, isequal), for the entries whose two paths differ somewhere: Base must equal the
# FMA path where the compiled code has FMA, else the path without FMA. Also whether SIMD.jl's fma
# of a Vec is fused in this process (a*b+c rounds to 0 for these inputs; fused: -2^-60)
using BeamTracking, SIMD, Printf
const VM6 = BeamTracking.VecMath
const CH = 2^16
a = Vec{8,Float64}(1 + 2.0^-30); b = Vec{8,Float64}(1 - 2.0^-30)
println("julia ", VERSION, " cpu ", Sys.CPU_NAME, " have_fma ", Core.Intrinsics.have_fma(Float64), " ",
        Core.Intrinsics.have_fma(Float32), "; fma(Vec): ", fma(a, b, Vec{8,Float64}(-1.0))[1],
        " muladd(Vec): ", muladd(a, b, Vec{8,Float64}(-1.0))[1], " scalar fma: ", fma(1 + 2.0^-30, 1 - 2.0^-30, -1.0))
vf(n, fm) = n === :sincos_s ? (x -> VM6._sincos(x, fm)[1]) : (x -> getfield(VM6, Symbol(:_, n))(x, fm))
bf(n) = n === :sincos_s ? (x -> sincos(x)[1]) : getfield(Base, n)
function ap!(y, f::F, xs::Vector{T}, ::Val{W}) where {F,T,W}
  @inbounds for i in 1:W:length(xs); vstore(f(vload(Vec{W,T}, xs, i)), y, i); end
  return y
end
for n in (:sin, :cos, :sincos_s, :asin, :atan, :sinh, :cosh, :tanh, :log)
  ft, ff, fb = vf(n, Val(true)), vf(n, Val(false)), bf(n)
  cnt = zeros(Int, 5, CH) # paths differ; Base16 vs true, vs false; Base8 vs true, vs false
  t = @elapsed Threads.@threads :dynamic for c in 1:2^32 ÷ CH
    xs = [reinterpret(Float32, UInt32((c - 1) * CH + i - 1)) for i in 1:CH]
    yt = ap!(similar(xs), ft, xs, Val(16)); yf = ap!(similar(xs), ff, xs, Val(16))
    b16 = ap!(similar(xs), fb, xs, Val(16)); b8 = ap!(similar(xs), fb, xs, Val(8))
    cnt[1, mod1(c, CH)] += count(.!isequal.(yt, yf))
    cnt[2, mod1(c, CH)] += count(.!isequal.(b16, yt)); cnt[3, mod1(c, CH)] += count(.!isequal.(b16, yf))
    cnt[4, mod1(c, CH)] += count(.!isequal.(b8, yt)); cnt[5, mod1(c, CH)] += count(.!isequal.(b8, yf))
  end
  s = sum(cnt; dims=2)
  @printf("%-8s Float32 all 2^32: Val(true)≠Val(false) %8d  W=16 Base≠Val(true) %8d Base≠Val(false) %8d  W=8 Base≠Val(true) %8d Base≠Val(false) %8d (%.0f s)\n",
          n, s..., t); flush(stdout)
end
