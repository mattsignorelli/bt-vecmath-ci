# julia attr.jl <out.jls> <main|branch|mix:f:g...> <regex> (envH: the r5 copy plus
# SIMDMathFunctions): every Vec call of the functions below evaluates main's method
# (SIMDMathFunctions, loaded) and r5's (VecMath, or SIMD.jl's for exp2 log2 log10 ^), logs the
# lanes that differ and returns main's result, or r5's for all functions (branch) or for the listed
# ones (mix); then sites.jl's cases matching <regex>. r3's hook.jl, extended to every function
using SIMDMathFunctions, SIMD, Printf
using BeamTracking
const AT_OUT, AT_MODE, AT_RX = ARGS[1], ARGS[2], ARGS[3]
const UN = (:sin, :cos, :asin, :acos, :atan, :exp, :sinh, :cosh, :tanh, :log, :tan, :asinh, :acosh,
            :atanh, :log1p, :expm1, :cbrt, :exp10, :exp2, :log2, :log10)
const MIX = startswith(AT_MODE, "mix:") ? split(AT_MODE, ":")[2:end] :
            AT_MODE == "main" ? String[] : [string.(UN)..., "sincos", "^", "hypot"]
println("r5 results for ", MIX)
const DIFFS = Dict{Any,Vector{Any}}() # (f, N, T, case) => [calls, differing lanes, samples, max |x|]
const HK_CASE = Ref("") # (set by sites.jl per case: the element name)
const LK = ReentrantLock()
function note(f, x, m, b)
  lock(LK)
  try
    e = get!(() -> Any[0, 0, Any[], 0.0], DIFFS, (f, length(m), eltype(m), HK_CASE[]))
    e[1] += 1
    e[4] = max(e[4], maximum(abs, filter(isfinite, Tuple(x)); init=0.0))
    for i in 1:length(m)
      isequal(m[i], b[i]) && continue
      e[2] += 1
      length(e[3]) < 6 && push!(e[3], (x[i], m[i], b[i]))
    end
  finally
    unlock(LK)
  end
end
modof(m) = parentmodule(m.module) === BeamTracking ? :VecMath : nameof(m.module)
function r5method(f, a) # (methods(f, a) hides the methods SIMDMathFunctions' cover)
  app(m) = Tuple{a...} <: Base.tuple_type_tail(m.sig)
  ms = [m for m in methods(f) if m.module === BeamTracking.VecMath && app(m)]
  isempty(ms) && (ms = [m for m in methods(f) if m.module === SIMD && app(m)])
  isempty(ms) && return nothing
  best = ms[1]
  for m in ms
    Base.morespecific(m.sig, best.sig) && (best = m)
  end
  return best
end
for N in (2, 4, 8, 16), T in (Float32, Float64)
  for (f, a) in [[(f, (Vec{N,T},)) for f in UN]; (:sincos, (Vec{N,T},));
                 (:^, (Vec{N,T}, Vec{N,T})); (:^, (Vec{N,T}, T)); (:^, (T, Vec{N,T})); (:hypot, (Vec{N,T}, Vec{N,T}))]
    fn = getfield(Base, f)
    hasmethod(fn, a) || continue
    mm = which(fn, a); mb = r5method(fn, a)
    (N, T) == (8, Float64) && println(f, a, ": main ", modof(mm), ", r5 ",
                                      mb === nothing ? "-" : modof(mb))
    (mb === nothing || mm === mb) && continue
    sm, sb = Base.tuple_type_tail(mm.sig), Base.tuple_type_tail(mb.sig)
    args = [Symbol(:a, i) for i in eachindex(a)]
    xv = a[1] <: Vec ? :a1 : :a2
    @eval @noinline function Base.$f($([:($s::$t) for (s, t) in zip(args, a)]...))
      m = invoke($fn, $sm, $(args...))
      b = invoke($fn, $sb, $(args...))
      if m isa Tuple
        note($(string(f, ".s")), $xv, m[1], b[1]); note($(string(f, ".c")), $xv, m[2], b[2])
      else
        note($(string(f)), $xv, m, b)
      end
      return $(string(f)) in MIX ? b : m
    end
  end
end
empty!(ARGS); append!(ARGS, [AT_OUT, AT_RX])
include(joinpath(@__DIR__, "sites.jl"))
println("Vec math calls: (function, width, type) calls, max|x|, differing lanes, samples (x, main, r5)")
for k in sort(collect(keys(DIFFS)); by=string)
  c, d, s, mx = DIFFS[k]
  println(k, " calls ", c, " max|x| ", mx, " differing lanes ", d, d > 0 ? " e.g. $(s)" : "")
end
