# julia m1probe.jl: main (SIMDMathFunctions) vs r6 vs BigFloat at points where the macos-latest audit
# saw main at 1.5-1.6 ulp; feature detection; FMA-family instruction counts of main's functions
using SIMDMathFunctions, BeamTracking, SIMD, InteractiveUtils
VB = only(m for (k, m) in Base.loaded_modules if k.name == "VectorizationBase")
HC = only(m for (k, m) in Base.loaded_modules if k.name == "HostCPUFeatures")
println(VERSION, " CPU_NAME ", Sys.CPU_NAME, " jl_get_cpu_features ", unsafe_string(ccall(:jl_get_cpu_features, Cstring, ())))
println("VB.fma_fast ", VB.fma_fast(), " register_size ", VB.register_size(), " HC.cpu_name ", try HC.cpu_name() catch e; e end)
println("HC features: ", try join(string.(HC.feature_names()), ",") catch e; sprint(showerror, e) end)
ulp(y, b) = Float64(abs(big(y) - b) / eps(typeof(y)(b)))
pts = [(sin, -0.5330621817816987), (sin, -4.629276729597238e-5), (sin, -2.1934106381550208e7),
       (asin, -0.6499674413263132), (asin, 0.7353426344782354), (asin, -0.8706680504628581),
       (log, 1.7407562932520458e305), (log, 3.445530646828685e185), (log, 4.190556556958649e-255),
       (sin, 0.00044363303f0), (sin, 0.00044363306f0), (sin, 0.0004436331f0)]
for (f, x) in pts
  T = typeof(x); W = T == Float64 ? 8 : 16
  for w in (W, W ÷ 4)
    y = f(Vec{w,T}(x))[1]; r = getfield(BeamTracking.VecMath, Symbol(:_, f))(Vec{w,T}(x), Val(true))[1]
    println(rpad("$f $T W=$w x=$x", 52), " main ", repr(y), " (", round(ulp(y, f(big(x))); digits=4), " ulp)",
            " r6 ", repr(r), " (", round(ulp(r, f(big(x))); digits=4), ") Base ", repr(f(x)))
  end
end
cnt(s) = join(("$k $(count(l -> occursin(Regex("\\b" * k * "\\b"), l), split(s, '\n')))" for k in
  ("fmla", "fmls", "fmadd", "fmsub", "fnmadd", "fnmsub", "fmul", "fadd", "fsub", "vfmadd\\w*", "vfnmadd\\w*", "vmulp[sd]", "vaddp[sd]", "call", "bl")), " ")
for (f, T, W) in ((sin, Float64, 8), (sin, Float64, 2), (asin, Float64, 8), (log, Float64, 8), (sin, Float32, 16), (sin, Float32, 4))
  io = IOBuffer(); code_native(io, f, (Vec{W,T},); debuginfo=:none); s = String(take!(io))
  println("main $f Vec{$W,$T}: ", cnt(s), " lines ", count('\n', s))
  io = IOBuffer(); code_llvm(io, f, (Vec{W,T},); debuginfo=:none); s = String(take!(io))
  println("  llvm: fma ", count("llvm.fma", s), " fmuladd ", count("llvm.fmuladd", s), " contract ", count("contract", s), " fmul ", count(" fmul ", s))
end
