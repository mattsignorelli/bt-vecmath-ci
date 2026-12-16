# julia bit.jl <outdir> <vm|smf>: results of the 11 vector functions, Vec{4,8} Float64 and
# Vec{8,16} Float32, on fixed random inputs (seeded), as raw bits to <outdir>/<f>-<T>-<W>.bin.
# vm: Base's methods (BeamTracking's VecMath, SIMDMathFunctions not loaded); smf: SLEEFPirates
# through SIMDMathFunctions.vmap.
const MODE = ARGS[2]
MODE == "smf" && @eval using SIMDMathFunctions
using BeamTracking, SIMD, Random
const OUT = ARGS[1]; mkpath(OUT)
include(joinpath(@__DIR__, "bitin.jl"))
call(f, v) = MODE == "smf" ? SIMDMathFunctions.vmap(f, v) : f(v)
function run(f::F, x::Vector{T}, ::Val{W}) where {F,T,W}
  n = length(x); o1 = similar(x); o2 = similar(x)
  for k in 0:W:n-W
    r = call(f, vload(Vec{W,T}, x, k + 1))
    if r isa Tuple
      vstore(r[1], o1, k + 1); vstore(r[2], o2, k + 1)
    else
      vstore(r, o1, k + 1)
    end
  end
  f === sincos ? vcat(o1, o2) : o1
end
for T in (Float64, Float32), W in (T === Float64 ? (4, 8) : (8, 16)), f in FUNS
  x = inputs(f, T)
  o = run(f, x, Val(W))
  write(joinpath(OUT, "$(nameof(f))-$T-$W.bin"), o)
end
println("BIT done ", MODE, " ", Sys.CPU_NAME, " ", unsafe_string(Base.JLOptions().cpu_target))
