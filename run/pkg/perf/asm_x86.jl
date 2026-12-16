# julia asm.jl <outdir>: code_native of main's (SIMDMathFunctions, the methods of Base's functions)
# and r6's (VecMath._f(x, Val(true)), the FMA path) functions on Vec{8,Float64}, Vec{16,Float32},
# Vec{4,Float64}: instructions, those using zmm / ymm / xmm registers, calls, FMAs; asm saved
using SIMDMathFunctions, BeamTracking, SIMD, InteractiveUtils, Printf
const VM = BeamTracking.VecMath
const OUT = ARGS[1]; mkpath(OUT)
println("CPU ", Sys.CPU_NAME, ", sin(Vec{8,Float64}) from ", which(sin, (Vec{8,Float64},)).module)
function stats(f, tt, file)
  io = IOBuffer(); code_native(io, f, tt; debuginfo=:none); s = String(take!(io)); write(file, s)
  ins = filter(l -> occursin(r"^\s+[a-z]", l) && !startswith(strip(l), "."), split(s, '\n'))
  c(r) = count(l -> occursin(r, l), ins)
  (length(ins), c("zmm"), c("ymm"), c("xmm"), c(r"^\s+call"), c(r"^\s+vfn?m(add|sub)"))
end
@printf("%-7s %-16s %-4s %6s %5s %5s %5s %5s %5s\n", "f", "V", "side", "instr", "zmm", "ymm", "xmm",
        "call", "fma")
for V in (Vec{8,Float64}, Vec{16,Float32}, Vec{4,Float64}),
    n in (:sin, :cos, :sincos, :asin, :atan, :exp, :sinh, :tanh, :log)
  for side in ("main", "r6")
    f, tt = side == "main" ? (getfield(Base, n), (V,)) : (getfield(VM, Symbol(:_, n)), (V, Val{true}))
    r = stats(f, tt, joinpath(OUT, "$n-$(eltype(V))-$(length(V))-$side.s"))
    @printf("%-7s %-16s %-4s %6d %5d %5d %5d %5d %5d\n", n, "Vec{$(length(V)),$(eltype(V))}", side, r...)
  end
end
