# inputs of bit.jl (shared with cmp.jl)
using Random
const FUNS = (sin, cos, sincos, asin, acos, atan, exp, sinh, cosh, tanh, log)
ranges(f) = f in (sin, cos, sincos) ? ((-6.5, 6.5), (-1e4, 1e4)) : f in (asin, acos) ? ((-1.0, 1.0),) :
            f === atan ? ((-1.5, 1.5), (-100.0, 100.0)) : f === exp ? ((-700.0, 700.0), (-5.0, 5.0)) :
            f in (sinh, cosh, tanh) ? ((-1.0, 1.0), (-30.0, 30.0)) : ((1e-3, 1e3),)
inputs(f, T) = (rng = Xoshiro(20261216); vcat([T.(a .+ (b - a) .* rand(rng, 2^20)) for (a, b) in ranges(f)]...))
