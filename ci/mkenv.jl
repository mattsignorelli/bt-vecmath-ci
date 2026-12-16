# Run by mkenv.sh: julia mkenv.jl <env> <BeamTracking> <Beamlines> <SciBmad/julia>
using Pkg
E, bt, bl, sb = ARGS
Pkg.activate(E)
t = @elapsed begin
  Pkg.develop([PackageSpec(path=bt), PackageSpec(path=bl), PackageSpec(path=sb)])
  Pkg.add(["Test", "BenchmarkTools", "Distributions", "GTPSA", "StaticArrays", "LinearAlgebra",
           "Profile", "DelimitedFiles", "SIMD", "SIMDMathFunctions", "KernelAbstractions",
           "ForwardDiff", "ReferenceFrameRotations", "Serialization", "Random",
           "AtomicAndPhysicalConstants", "Printf", "InteractiveUtils"])
  try
    Pkg.add("JET")
  catch e
    println("WARN JET not added: ", sprint(showerror, e)[1:min(end, 300)])
  end
end
println("TIME resolve+install ", round(t; digits=1), " s")
Pkg.status(; mode=PKGMODE_MANIFEST)
println("TIME precompile ", round(@elapsed(Pkg.precompile()); digits=1), " s")
