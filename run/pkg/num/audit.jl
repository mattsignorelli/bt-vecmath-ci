# julia -t N audit.jl <out.jls> <f32|f64> (r5 numerics' a/audit.jl, adapted): per entry, point
# set, variant (VARS, default r5,r6) and path (FMS): lanes differing from SIMDMathFunctions (main;
# skipped with MAIN=0) and from VARS[1], max error in ulp (Float64 vs MPFR 256 bits; Float32 vs
# Base's Float64 function, whose error is < 2^-28 Float32 ulp), special lanes (reference not
# finite or result not finite, unequal); main's own max ulp too. Float32 on all 2^32 inputs.
# Lines: entry type set variant fm ≠main ≠v1 maxulp at x spec [examples (x, main, variant)]
using SIMDMathFunctions, BeamTracking, Serialization, Printf, Random
include(joinpath(@__DIR__, "common.jl"))
const OUT, PART = ARGS
const SEL = haskey(ENV, "ENTRIES") ? Symbol.(split(ENV["ENTRIES"], (',', ':'))) : ENTRIES
const MAIN = get(ENV, "MAIN", "1") == "1"
const BTVM = BeamTracking.VecMath
# (plat copy) HALF=1: the half width (Vec{4,Float64}, Vec{8,Float32}, r6's launch! remainder)
# instead of the full one; DEADLINE (unix s): entries starting after it are skipped
const HALF = get(ENV, "HALF", "0") == "1"
const DEADLINE = parse(Float64, get(ENV, "DEADLINE", "Inf"))
println("plat audit: widths ", HALF ? "half (4 F64, 8 F32)" : "full (8 F64, 16 F32)", ", VARS ", VARS)
for (T, W) in ((Float64, 8), (Float32, 16)), n in (:sin, :sincos, :exp, :log)
  m = which(getfield(Base, n), (Vec{W,T},)).module
  m === BTVM && error("Base.$n(::Vec{$W,$T}) is VecMath's")
  println("main $n Vec{$W,$T}: ", m)
end
# MPFR in place
const libmpfr = Base.MPFR.libmpfr
const RM = Base.MPFR.MPFRRoundingMode
const RN = Base.MPFR.MPFRRoundNearest
for f in (:sin, :cos, :asin, :acos, :atan, :exp, :sinh, :cosh, :tanh, :log)
  @eval function mp!(::Val{$(QuoteNode(f))}, z::BigFloat, x::Float64)
    ccall((:mpfr_set_d, libmpfr), Int32, (Ref{BigFloat}, Float64, RM), z, x, RN)
    ccall(($(QuoteNode(Symbol(:mpfr_, f))), libmpfr), Int32, (Ref{BigFloat}, Ref{BigFloat}, RM),
          z, z, RN)
    return z
  end
end
mpname(n) = n === :sincos_s ? :sin : n === :sincos_c ? :cos : n
function ref64!(hi, lo, n, xs)
  z = BigFloat(0; precision=256); t = BigFloat(0; precision=256)
  for i in eachindex(xs)
    mp!(Val(mpname(n)), z, xs[i])
    h = ccall((:mpfr_get_d, libmpfr), Float64, (Ref{BigFloat}, RM), z, RN)
    ccall((:mpfr_sub_d, libmpfr), Int32, (Ref{BigFloat}, Ref{BigFloat}, Float64, RM), t, z, h, RN)
    hi[i] = h
    lo[i] = isfinite(h) ? ccall((:mpfr_get_d, libmpfr), Float64, (Ref{BigFloat}, RM), t, RN) : 0.0
  end
end
# Float32 reference: Base's Float64 function, NaN outside the domain
dom(n, x) = n in (:sin, :cos, :sincos_s, :sincos_c) ? !isinf(x) : n in (:asin, :acos) ? abs(x) <= 1 :
            n === :log ? !(x < 0) : true
function ref32!(r, n, xs)
  f = basef(mpname(n))
  for i in eachindex(xs)
    x = Float64(xs[i]); r[i] = dom(n, x) ? f(x) : NaN
  end
end
ulperr(y::Float64, hi, lo) = abs((hi - y) + lo) / eps(abs(hi))
ulperr(y::Float32, r, _) = abs(Float64(y) - r) / Float64(eps(Float32(abs(r))))
mutable struct St; nmain::Int; nv1::Int; maxe::Float64; xmax::Float64; nspec::Int; ex::Vector{Any}; end
St() = St(0, 0, -1.0, NaN, 0, Any[])
function merge2!(a::St, b::St)
  a.nmain += b.nmain; a.nv1 += b.nv1; a.nspec += b.nspec
  b.maxe > a.maxe && (a.maxe = b.maxe; a.xmax = b.xmax)
  for e in b.ex; length(a.ex) < 6 && push!(a.ex, e); end
end
@inline function acc!(s::St, a, m, a1, x, h, l)
  MAIN && !isequal(a, m) && (s.nmain += 1; length(s.ex) < 6 && push!(s.ex, (x, m, a)))
  isequal(a, a1) || (s.nv1 += 1)
  if isfinite(h) && isfinite(a)
    e = ulperr(a, h, l); e > s.maxe && (s.maxe = e; s.xmax = Float64(x))
  elseif !isequal(a, typeof(a)(h))
    s.nspec += 1
  end
end
include(joinpath(@__DIR__, "sets64.jl"))
const CH = 2^16
const TRIG = (:sin, :cos, :sincos_s, :sincos_c)
trig_limit(::Type{Float64}) = 2.0^32
trig_limit(::Type{Float32}) = 2f0^15
newst() = Dict{Tuple{String,Bool,Int},St}((v, fm, p) => St() for v in [VARS; "main"], fm in (true, false), p in 1:2)
function chunk!(st, n, ::Type{T}, ::Val{W}, xs, smf, fs) where {T,W}
  L = length(xs); ys = Vector{T}(undef, L); y1 = Vector{T}(undef, L); ym = Vector{T}(undef, L)
  hi = Vector{Float64}(undef, L); lo = zeros(L)
  T === Float64 ? ref64!(hi, lo, n, xs) : ref32!(hi, n, xs)
  trig = n in TRIG; lim = trig_limit(T)
  if MAIN
    apply!(ym, smf, xs, Val(W))
    m1 = st[("main", true, 1)]; m2 = st[("main", true, 2)]
    @inbounds for i in 1:L
      acc!(trig && abs(xs[i]) > lim ? m2 : m1, ym[i], ym[i], ym[i], xs[i], hi[i], lo[i])
    end
  end
  for (j, fm) in enumerate(FMS)
    ffs = fs[j]
    apply!(y1, ffs[1], xs, Val(W)) # VARS[1]
    for (k, v) in enumerate(VARS)
      y = k == 1 ? y1 : apply!(ys, ffs[k], xs, Val(W))
      s1 = st[(v, fm, 1)]; s2 = st[(v, fm, 2)]
      @inbounds for i in 1:L
        acc!(trig && abs(xs[i]) > lim ? s2 : s1, y[i], ym[i], y1[i], xs[i], hi[i], lo[i])
      end
    end
  end
end
const RES = Dict{Any,Any}()
function run(n, ::Type{T}, ::Val{W}) where {T,W}
  smf = basef(n)
  fs = [[vmfun(VM[v], n, fm) for v in VARS] for fm in FMS]
  Base.invokelatest(runsets, n, T, Val(W), smf, fs) # (fs defined in a newer world)
end
function runsets(n, ::Type{T}, ::Val{W}, smf, fs) where {T,W}
  sets = T === Float64 ? sets64(n) : [("all 2^32", 2^32, nothing)]
  for (sname, cnt, gen) in sets
    nch = cnt ÷ CH; parts = Vector{Any}(undef, nch)
    t = @elapsed Threads.@threads :dynamic for c in 1:nch
      xs = if T === Float32
        [reinterpret(Float32, UInt32((c - 1) * CH + i - 1)) for i in 1:CH]
      else
        r = Xoshiro(hash((n, sname, c))); [gen(r) for _ in 1:CH]
      end
      st = newst(); chunk!(st, n, T, Val(W), xs, smf, fs); parts[c] = st
    end
    tot = newst(); for p in parts, k in keys(tot); merge2!(tot[k], p[k]); end
    RES[(n, T, sname)] = tot
    for p in 1:2, v in [VARS; "main"], fm in (v == "main" ? (true,) : FMS)
      s = tot[(v, fm, p)]
      v == "main" && !MAIN && continue
      p == 2 && s.nmain + s.nv1 + s.nspec == 0 && s.maxe < 0 && continue
      @printf("%-8s %-7s %-36s %-4s %-5s ≠main %9d  ≠%s %9d  maxulp %.4f at %s  spec %d %s\n",
              n, T, sname * (p == 2 ? " |x|>lim" : ""), v, v == "main" ? "-" : fm, s.nmain,
              VARS[1], s.nv1, s.maxe, repr(s.xmax), s.nspec, s.nmain > 0 ? string(s.ex[1:min(3, end)]) : "")
    end
    println("  ($(round(t, digits=1)) s)"); flush(stdout)
    serialize(OUT, RES)
  end
end
for n in SEL
  time() > DEADLINE && (println("SKIPPED $n (deadline)"); flush(stdout); continue)
  PART == "f64" ? run(n, Float64, Val(HALF ? 4 : 8)) : run(n, Float32, Val(HALF ? 8 : 16))
end
println("done")
