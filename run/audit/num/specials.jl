# julia specials.jl: special and edge inputs per entry, Float64 (Vec{8}) and Float32 (Vec{16}):
# Base's scalar function (NaN where it throws), main (SIMDMathFunctions), r5 and r6 on each path.
# Prints every input where a result differs from Base's or where r6 differs from main; then the
# module of the method of each Base function for Vec (SIMDMathFunctions loaded: must win)
using SIMDMathFunctions, BeamTracking, Printf
include(joinpath(@__DIR__, "common.jl"))
sbase(f, x) = try f(x) catch; oftype(x, NaN) end
function inputs(n, ::Type{T}) where {T}
  s = T[0, -0.0, Inf, -Inf, NaN, floatmin(T), -floatmin(T), nextfloat(zero(T)), -nextfloat(zero(T)),
        1, -1, 0.5, -0.5, 2, 1e-30, -1e-30]
  if n in (:sin, :cos, :sincos_s, :sincos_c)
    l = T === Float64 ? 2.0^32 : 2.0f0^15
    append!(s, T[l, prevfloat(l), nextfloat(l), -l, 1e15, 1e16, 2.0^38, 1e20, floatmax(T), -floatmax(T)])
  elseif n === :exp
    append!(s, T === Float64 ? [-708.5, -709.0, -720.0, -745.0, -745.2, -746.0, 709.7, 709.79, 710.0] :
                Float32[-87.0, -87.3, -87.33, -87.34, -87.4, -90.0, -100.0, -103.9, -104.0, 88.7, 88.72, 88.73, 89.0])
  elseif n in (:sinh, :cosh)
    append!(s, T === Float64 ? [709.7, 709.78, 709.79, 710.0, 710.4, 710.48, 711.0, -710.4, -711.0] :
                Float32[88.7, 88.72, 88.73, 89.0, 89.2, 89.41, 89.42, 90.0, -89.2, -90.0])
  elseif n === :tanh
    append!(s, T[18.0, 18.714973875, 19.0, -19.0, 9.0, 1e-8])
  elseif n in (:asin, :acos)
    append!(s, T[prevfloat(one(T)), -prevfloat(one(T)), nextfloat(one(T)), 1.5, -1.5])
  elseif n === :atan
    append!(s, T[1e30, -1e30, floatmax(T)])
  elseif n === :log
    append!(s, T[floatmax(T), 1e-40, 2, prevfloat(one(T)), nextfloat(one(T))])
  end
  return s
end
nd = 0
for (T, W) in ((Float64, 8), (Float32, 16)), n in ENTRIES
  bf = basef(n)
  fs = Dict((v, fm) => vmfun(VM[v], n, fm) for v in VARS, fm in FMS)
  xs = inputs(n, T); pad = (W - length(xs) % W) % W; append!(xs, fill(T(0.25), pad))
  ref = [sbase(bf, x) for x in xs]
  mn = apply!(similar(xs), bf, xs, Val(W))
  outs = Dict(k => Base.invokelatest(apply!, similar(xs), f, xs, Val(W)) for (k, f) in fs)
  for i in 1:length(xs) - pad
    r6 = [outs[("r6", fm)][i] for fm in FMS]
    others = [outs[k][i] for k in keys(outs)]
    if !all(isequal(ref[i]), [mn[i]; others]) || !all(isequal(mn[i]), r6)
      global nd += 1
      println(rpad("$n $T x=$(repr(xs[i]))", 44), " Base ", repr(ref[i]), "  main ", repr(mn[i]),
              join(["  $(k[1])/$(k[2] ? "fma" : "nofma") $(repr(outs[k][i]))" for k in sort(collect(keys(outs)))]))
    end
  end
end
println("inputs with a difference: ", nd)
using SIMD
for (T, W) in ((Float64, 8), (Float64, 4), (Float32, 16), (Float32, 8))
  ms = [(f, which(getfield(Base, f), (Vec{W,T},)).module) for f in
        (:sin, :cos, :sincos, :asin, :acos, :atan, :exp, :sinh, :cosh, :tanh, :log, :exp2, :log2, :log10, :tan)]
  println("Vec{$W,$T} with SIMDMathFunctions loaded: ", join(["$f=$m" for (f, m) in ms], " "))
end
