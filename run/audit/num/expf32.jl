# julia -t N expf32.jl <out.jls>: exp(Vec{16,Float32}) on all 2^32 inputs, main (SIMDMathFunctions)
# against VecMath r6 (var/r6.jl) on each path (FMS). Lanes that differ, by class of the two results
# (both normal; main 0 and r6 normal / subnormal; both subnormal; other), with count, x range, ulp
# distance between the two (both normal: histogram 1, 2, 3, >3) and the max error of each side in
# ulp of the exact result (Float64 exp as reference; the maxima again against MPFR 256 bits).
# Also per integer bin [k, k+1), k = -104..88: inputs, differing lanes, max distance; and the max
# error of each side over all inputs.
using SIMDMathFunctions, BeamTracking, Serialization, Printf
include(joinpath(@__DIR__, "common.jl"))
const OUT = ARGS[1]
const V6 = VM["r6"]
@assert which(exp, (Vec{16,Float32},)).module !== BeamTracking.VecMath
const CLASSES = ("both normal", "main 0, r6 normal", "main 0, r6 subnormal", "both subnormal",
                 "other")
const KB = -104:88
mutable struct Cl; n::Int; xmin::Float32; xmax::Float32; dh::Vector{Int}; em::Float64; xm::Float32;
  er::Float64; xr::Float32; ex::Vector{Any}; end
Cl() = Cl(0, Inf32, -Inf32, zeros(Int, 4), -1.0, NaN32, -1.0, NaN32, Any[])
mutable struct Acc
  cl::Dict{String,Cl}; bin_n::Vector{Int}; bin_d::Vector{Int}; bin_md::Vector{Int}
  allm::Tuple{Float64,Float32}; allr::Tuple{Float64,Float32}; ndiff::Int
end
Acc() = Acc(Dict(c => Cl() for c in CLASSES), zeros(Int, length(KB)), zeros(Int, length(KB)),
            zeros(Int, length(KB)), (-1.0, NaN32), (-1.0, NaN32), 0)
isnormal32(y) = isfinite(y) && abs(y) >= floatmin(Float32)
issub32(y) = y != 0 && abs(y) < floatmin(Float32)
function err(y::Float32, r::Float64) # (an exact result beyond floatmax(Float32) rounds to Inf)
  r32 = Float32(r)
  (isfinite(r32) && isfinite(y)) || return isequal(y, r32) ? 0.0 : Inf
  return abs(Float64(y) - r) / Float64(eps(r32))
end
function classof(m, a)
  isnormal32(m) && isnormal32(a) && return "both normal"
  m == 0 && isnormal32(a) && return "main 0, r6 normal"
  m == 0 && issub32(a) && return "main 0, r6 subnormal"
  issub32(m) && issub32(a) && return "both subnormal"
  return "other: main " * kind32(m) * ", r6 " * kind32(a)
end
kind32(y) = isnan(y) ? "NaN" : isinf(y) ? (y > 0 ? "+Inf" : "-Inf") : y == 0 ? (signbit(y) ? "-0" : "+0") :
            issub32(y) ? "subnormal" : "normal"
function chunk!(acc, xs, ym, ya)
  @inbounds for i in eachindex(xs)
    x = xs[i]; m = ym[i]; a = ya[i]; r = exp(Float64(x))
    if isfinite(x)
      e = err(m, r); e > acc.allm[1] && (acc.allm = (e, x))
      e = err(a, r); e > acc.allr[1] && (acc.allr = (e, x))
    end
    inb = isfinite(x) && first(KB) <= x < last(KB) + 1
    b = inb ? floor(Int, x) : 0
    inb && (acc.bin_n[b - first(KB) + 1] += 1)
    isequal(m, a) && continue
    acc.ndiff += 1
    c = get!(Cl, acc.cl, classof(m, a))
    c.n += 1; c.xmin = min(c.xmin, x); c.xmax = max(c.xmax, x)
    d = abs(Int64(reinterpret(Int32, a)) - Int64(reinterpret(Int32, m)))
    classof(m, a) == "both normal" && (c.dh[min(d, 4)] += 1)
    em = err(m, r); em > c.em && (c.em = em; c.xm = x)
    er = err(a, r); er > c.er && (c.er = er; c.xr = x)
    length(c.ex) < 4 && push!(c.ex, (x, m, a))
    if inb
      k = b - first(KB) + 1; acc.bin_d[k] += 1; acc.bin_md[k] = max(acc.bin_md[k], d)
    end
  end
end
function mergeacc!(a::Acc, b::Acc)
  for k in keys(b.cl)
    x, y = get!(Cl, a.cl, k), b.cl[k]
    x.n += y.n; x.xmin = min(x.xmin, y.xmin); x.xmax = max(x.xmax, y.xmax); x.dh .+= y.dh
    y.em > x.em && (x.em = y.em; x.xm = y.xm); y.er > x.er && (x.er = y.er; x.xr = y.xr)
    for e in y.ex; length(x.ex) < 4 && push!(x.ex, e); end
  end
  a.bin_n .+= b.bin_n; a.bin_d .+= b.bin_d; a.bin_md .= max.(a.bin_md, b.bin_md)
  b.allm[1] > a.allm[1] && (a.allm = b.allm); b.allr[1] > a.allr[1] && (a.allr = b.allr)
  a.ndiff += b.ndiff
end
bigerr(y::Float32, x::Float32) = isnan(x) ? NaN : (r = exp(BigFloat(x; precision=256));
  Float64(abs(BigFloat(y) - r) / BigFloat(eps(Float32(r)))))
const CH = 2^16
res = Dict{Bool,Acc}()
for fm in FMS
  f6 = vmfun(V6, :exp, fm)
  runall = (f) -> begin
    parts = Vector{Acc}(undef, 2^32 ÷ CH)
    Threads.@threads :dynamic for c in 1:length(parts)
      xs = [reinterpret(Float32, UInt32((c - 1) * CH + i - 1)) for i in 1:CH]
      ym = apply!(similar(xs), exp, xs, Val(16)); ya = apply!(similar(xs), f, xs, Val(16))
      a = Acc(); chunk!(a, xs, ym, ya); parts[c] = a
    end
    tot = Acc(); foreach(p -> mergeacc!(tot, p), parts); tot
  end
  t = @elapsed tot = Base.invokelatest(runall, f6)
  res[fm] = tot
  @printf("== r6 path fm=%s (%.0f s): differing lanes %d of 2^32\n", fm, t, tot.ndiff)
  @printf("max error over all finite inputs: main %.4f ulp at %s (MPFR %.4f), r6 %.4f ulp at %s (MPFR %.4f)\n",
          tot.allm..., bigerr(exp(Vec{16,Float32}(tot.allm[2]))[1], tot.allm[2]), tot.allr...,
          bigerr(Base.invokelatest(f6, Vec{16,Float32}(tot.allr[2]))[1], tot.allr[2]))
  for k in sort(collect(keys(tot.cl)))
    c = tot.cl[k]; c.n == 0 && continue
    @printf("class %-22s lanes %9d  x in [%s, %s]  main max %.4f ulp at %s  r6 max %.4f ulp at %s\n",
            k, c.n, repr(c.xmin), repr(c.xmax), c.em, repr(c.xm), c.er, repr(c.xr))
    k == "both normal" && @printf("      distance 1: %d  2: %d  3: %d  >3: %d\n", c.dh...)
    println("      e.g. (x, main, r6) ", c.ex)
  end
  nin = sum(tot.bin_n); nd = sum(tot.bin_d)
  @printf("x in [-104, 89): inputs %d, differing %d (%.3f%%)\n", nin, nd, 100nd / nin)
  sel = findall(k -> -50 <= k <= 0, collect(KB))
  fr = tot.bin_d[sel] ./ max.(tot.bin_n[sel], 1)
  @printf("x in [-50, 1): differing %d of %d (%.2f%%); per unit bin %.2f%% to %.2f%%\n",
          sum(tot.bin_d[sel]), sum(tot.bin_n[sel]), 100sum(tot.bin_d[sel]) / sum(tot.bin_n[sel]),
          100minimum(fr), 100maximum(fr))
  println("bin k: inputs differing maxdist")
  for (i, k) in enumerate(KB)
    tot.bin_d[i] > 0 && println("  ", k, " ", tot.bin_n[i], " ", tot.bin_d[i], " ", tot.bin_md[i])
  end
  flush(stdout)
end
# The flush threshold of main: largest x where main gives 0 and the smallest normal result
xs = Float32[-87.5f0:0.0001f0:-87.2f0;]
zs = [x for x in xs if exp(Vec{16,Float32}(x))[1] == 0]
println("main exp(x) == 0 for x <= ", maximum(zs; init=-Inf32), "; exp of that (Base) ",
        exp(maximum(zs; init=-Inf32)), "; floatmin(Float32) = ", floatmin(Float32),
        " at x = ", log(Float64(floatmin(Float32))))
serialize(OUT, res)
println("done")
