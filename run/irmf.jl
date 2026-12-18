# irmf.jl <outdir> <tag>: for the PUBLIC method f(::Vec) the kernels call (main: SIMDMathFunctions via BeamTracking; fin: VecMath's Base methods),
# f in sin cos sincos sinh cosh exp, Float64 N = 8, 4 and Float32 N = 16, 8: optimized LLVM IR (<tag>-<f>-<T>x<N>.ll) and the native assembly Julia
# emits on THIS host (<tag>-...s), tc(x) = f(x) @noinline. Same source line for both variants. Also cpu.txt.
using SIMD, BeamTracking, InteractiveUtils
open(joinpath(ARGS[1], "cpu-$(ARGS[2]).txt"), "w") do io
  println(io, "CPU_NAME ", Sys.CPU_NAME, "  ", Sys.cpu_info()[1].model, "  julia ", VERSION, "  BeamTracking ", pathof(BeamTracking))
end
for f in (:sin, :cos, :sincos, :sinh, :cosh, :exp), (T, N) in ((Float64, 8), (Float64, 4), (Float32, 16), (Float32, 8))
  @eval @noinline tc(x) = $f(x)
  b = joinpath(ARGS[1], "$(ARGS[2])-$(f)-$(T)x$N")
  open(io -> code_llvm(io, tc, (Vec{N,T},); raw=false, dump_module=true, optimize=true, debuginfo=:none), b * ".ll", "w")
  open(io -> code_native(io, tc, (Vec{N,T},); debuginfo=:none), b * ".s", "w")
end
println("done ", ARGS[2], " ", Sys.CPU_NAME)
