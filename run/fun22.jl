# julia fun22.jl <outdir> [time]: the 22 vector functions (11 x Vec{8,Float64} / Vec{16,Float32},
# 64 bytes) of BeamTracking's vector math, inlined in a SIMD loop (as r5/compile/asm.jl): the
# normalized native code per function to <outdir>/<f>-<T>.s and its instruction mix; with "time",
# the time per call (min of 7 samples of a loop over 4096 inputs that sums every output lane, so
# no output is dead; sincos sums both).
using BeamTracking, SIMD, InteractiveUtils, Printf, BenchmarkTools
const OUT = ARGS[1]; mkpath(OUT)
sc(x) = ((s, c) = sincos(x); s + c)
const FUNS = (sin, cos, sc, asin, acos, atan, exp, sinh, cosh, tanh, log)
const NAMES = ("sin", "cos", "sincos", "asin", "acos", "atan", "exp", "sinh", "cosh", "tanh", "log")
# inputs per function: the ranges the kernels use (trig over several quadrants)
rng(n) = n in ("asin", "acos") ? (-0.95, 0.95) : n == "log" ? (0.05, 20.0) :
         n in ("exp", "sinh", "cosh", "tanh") ? (-5.0, 5.0) : (-6.0, 6.0)
function run!(o::Vector{T}, f::F, x::Vector{T}, ::Val{W}) where {T,F,W}
  lane = SIMD.VecRange{W}(0)
  @inbounds for i in 1:W:length(x)
    o[lane + i] = f(x[lane + i])
  end
  o
end
function acc(f::F, x::Vector{T}, ::Val{W}) where {T,F,W}
  lane = SIMD.VecRange{W}(0)
  s = Vec{W,T}(0)
  @inbounds for i in 1:W:length(x)
    s += f(x[lane + i])
  end
  sum(s)
end
for (T, W) in ((Float64, 8), (Float32, 16)), (n, f) in zip(NAMES, FUNS)
  io = IOBuffer()
  code_native(io, run!, (Vector{T}, typeof(f), Vector{T}, Val{W}); debuginfo=:none, syntax=:intel)
  ls = String[]
  for l in split(String(take!(io)), '\n')
    l = strip(replace(l, r"[#;].*$" => ""))
    (isempty(l) || startswith(l, ".") || endswith(l, ":")) && continue
    push!(ls, replace(l, r"0x[0-9a-f]+" => "ADDR", r"_\d+" => "_N", r"\.LBB\d+_\d+" => "LBB"))
  end
  write(joinpath(OUT, "$n-$T.s"), join(ls, '\n'))
  c(p) = count(l -> occursin(p, l), ls)
  st = count(l -> occursin(r"^\S+\s+\w+ ptr \[r[sb]p", l), ls)
  ld = c(r"ptr \[r[sb]p") - st
  t = "-"
  if length(ARGS) > 1 && ARGS[2] == "time"
    a, b = rng(n)
    x = T[a + (b - a)*((i*0.6180339887498949) % 1) for i in 1:4096]
    acc(f, x, Val(W))
    t = @sprintf("%.3f", 1e9*(@belapsed acc($f, $x, Val($W)) samples=7 evals=1)/(4096 ÷ W))
  end
  @printf("FUN %-7s %-7s instr %5d call %3d fma %4d ymm %5d zmm %5d stack st %4d ld %4d | ns/call %s\n",
          n, T, length(ls), c(r"^call"), c(r"^vf(n)?m(add|sub)"), c(r"\bymm\d"), c(r"\bzmm\d"),
          st, ld, t)
end
