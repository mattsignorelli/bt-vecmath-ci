# Shared by the numerics scripts (r5 numerics' a/common.jl, adapted): variants var/<name>.jl
# (vecmath.jl without the Base methods, made by common.sh strip_vm) as modules, functions on Vec
# built with @eval so that the module is a constant
using SIMD
const VARDIR = joinpath(@__DIR__, "var")
const VARS = String.(split(get(ENV, "VARS", "r5,r6"), (',', ':')))
const VM = Dict{String,Module}()
for v in VARS
  w = Module(Symbol("V_", v)); Base.include(w, joinpath(VARDIR, "$v.jl"))
  VM[v] = Base.invokelatest(getproperty, w, :VecMath)
end
const ENTRIES = [:sin, :cos, :sincos_s, :sincos_c, :asin, :acos, :atan, :exp, :sinh, :cosh,
                 :tanh, :log]
const FMS = parse.(Bool, split(get(ENV, "FMS", "true,false"), ','))
# VecMath function of entry n, path fm (Val(true) / Val(false))
function vmfun(m::Module, n::Symbol, fm::Bool)
  n === :sincos_s && return @eval x -> $(m)._sincos(x, $(Val(fm)))[1]
  n === :sincos_c && return @eval x -> $(m)._sincos(x, $(Val(fm)))[2]
  g = Symbol(:_, n)
  return @eval x -> $(m).$g(x, $(Val(fm)))
end
basef(n) = n === :sincos_s ? (x -> sincos(x)[1]) : n === :sincos_c ? (x -> sincos(x)[2]) :
           getfield(Base, n)
function apply!(y::Vector{T}, f::F, xs::Vector{T}, ::Val{W}) where {T,F,W}
  @inbounds for i in 1:W:length(xs)
    vstore(f(vload(Vec{W,T}, xs, i)), y, i)
  end
  return y
end
hasfma(::Type{T}) where {T} = Core.Intrinsics.have_fma(T) # compiled: the JIT target's answer
println("julia ", VERSION, " cpu ", Sys.CPU_NAME, " threads ", Threads.nthreads(), " have_fma ",
        hasfma(Float64), " ", hasfma(Float32), " VARS ", VARS, " FMS ", FMS)
