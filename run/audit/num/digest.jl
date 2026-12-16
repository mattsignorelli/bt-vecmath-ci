# julia [-C <cpu>] -t N digest.jl <out.jls> <ref.jls | -> (VARS=r6): the results of VecMath (var/
# r6.jl) per entry, path (FMS), type and point set (Float64: audit.jl's sets64, Float32: all 2^32)
# as one checksum per chunk of 2^16 inputs, to compare the code compiled for different CPUs (e.g.
# native AVX-512 against -C haswell: the same operations at another register width).
# With a reference digest: the chunks whose checksum differs from it are saved with their inputs
# and results (at most 32 per key), and the differing chunks saved in the reference are recomputed
# here and compared lane by lane (count, ulp distance, error of each side: Float64 vs MPFR 256
# bits, Float32 vs Base's Float64 function). Lines: KEY <entry> <T> <path> <set> chunks <n>
# differ <d> digest <hex>; LANES ...; control: keys where the two paths' digests differ.
using SIMD, Serialization, Printf
include(joinpath(@__DIR__, "common.jl"))
include(joinpath(@__DIR__, "sets64.jl"))
const OUT, REFF = ARGS
const REF = REFF == "-" ? nothing : deserialize(REFF)
const SEL = haskey(ENV, "ENTRIES") ? Symbol.(split(ENV["ENTRIES"], (',', ':'))) : ENTRIES
const CH = 2^16
const V = VM[VARS[1]]
function cks(y::AbstractVector{T}) where {T}
  h = 0x243f6a8885a308d3
  for u in reinterpret(T === Float64 ? UInt64 : UInt32, y)
    h = (h ⊻ UInt64(u)) * 0x9e3779b97f4a7c15; h ⊻= h >> 29
  end
  return h
end
inputs(::Type{Float32}, n, sname, gen, c) = [reinterpret(Float32, UInt32((c - 1) * CH + i - 1)) for i in 1:CH]
inputs(::Type{Float64}, n, sname, gen, c) = (r = Xoshiro(hash((n, sname, c))); [gen(r) for _ in 1:CH])
function runkey(f::F, n, ::Type{T}, ::Val{W}, sname, cnt, gen, ref) where {F,T,W}
  nch = cnt ÷ CH; h = Vector{UInt64}(undef, nch); dif = Vector{Any}(undef, nch); fill!(dif, nothing)
  nsaved = Threads.Atomic{Int}(0) # (saves at most 32 chunks: memory)
  Threads.@threads :dynamic for c in 1:nch
    xs = inputs(T, n, sname, gen, c); y = apply!(similar(xs), f, xs, Val(W)); h[c] = cks(y)
    ref !== nothing && ref[c] != h[c] && Threads.atomic_add!(nsaved, 1) < 32 && (dif[c] = (c, xs, y))
  end
  return h, filter(!isnothing, dif), ref === nothing ? 0 : count(h .!= ref)
end
mpref(n, x::Float64) = (b = BigFloat(x; precision=256); n in (:sin, :sincos_s) ? sin(b) :
  n in (:cos, :sincos_c) ? cos(b) : getfield(Base, n)(b))
refval(n, x::Float64) = try mpref(n, x) catch; big(NaN) end
refval(n, x::Float32) = (f = basef(n === :sincos_s ? :sin : n === :sincos_c ? :cos : n);
  try big(f(Float64(x))) catch; big(NaN) end)
ulp(y::T, r) where {T} = (r32 = T(r); isfinite(r32) && isfinite(y) ?
  Float64(abs(big(y) - r) / big(eps(r32))) : (isequal(y, r32) ? 0.0 : Inf))
ud(a::T, b::T) where {T} = isfinite(a) && isfinite(b) && signbit(a) == signbit(b) ?
  abs(Int(reinterpret(Signed, a)) - Int(reinterpret(Signed, b))) : (isequal(a, b) ? 0 : -1)
bits(x::Float64) = reinterpret(UInt64, x); bits(x::Float32) = reinterpret(UInt32, x)
const RES = Dict{Any,Any}(); const DIFS = Dict{Any,Any}()
using InteractiveUtils
function regs(f, T, W) # register classes in the native code of f(::Vec{W,T})
  s = sprint(code_native, f, (Vec{W,T},); context=:color => false)
  return join(["$r $(count(r, s))" for r in ("zmm", "ymm", "xmm")], " ")
end
function main()
  for (T, W) in ((Float64, 8), (Float32, 16))
    println("registers in r6 _sin(Vec{$W,$T}, Val(true)): ", Base.invokelatest(regs, vmfun(V, :sin, true), T, W))
  end
  for n in SEL, (T, W) in ((Float64, 8), (Float32, 16)), fm in FMS
    f = vmfun(V, n, fm)
    sets = T === Float64 ? [(s, c, g) for (s, c, g) in sets64(n)] : [("all 2^32", 2^32, nothing)]
    for (sname, cnt, gen) in sets
      k = (n, T, fm, sname); ref = REF === nothing ? nothing : REF[:h][k]
      t = @elapsed (h, dif, nd) = Base.invokelatest(runkey, f, n, T, Val(W), sname, cnt, gen, ref)
      RES[k] = h; DIFS[k] = dif
      @printf("KEY %-8s %-7s fm=%-5s %-40s chunks %6d differ %6d digest %016x (%.0f s)\n", n, T, fm,
              sname, length(h), nd, cks(reinterpret(Float64, h)), t)
      # lane by lane on the chunks the reference saved (its chunks that differed from ours then)
      REF === nothing && continue
      nl = 0; md = 0; es = -1.0; eo = -1.0; ex = Any[]; nn = 0; nnx = 0; exn = Any[]
      for (c, xs, yo) in REF[:dif][k]
        ys = Base.invokelatest(apply!, similar(xs), f, xs, Val(W))
        for i in eachindex(xs)
          bits(ys[i]) == bits(yo[i]) && continue
          if isnan(ys[i]) && isnan(yo[i]) # NaN on both sides, other sign or payload bits
            nn += 1; isnan(xs[i]) && (nnx += 1)
            length(exn) < 3 && push!(exn, (bits(xs[i]), bits(ys[i]), bits(yo[i]))); continue
          end
          nl += 1; md = max(md, ud(ys[i], yo[i])); r = refval(n, xs[i])
          es = max(es, ulp(ys[i], r)); eo = max(eo, ulp(yo[i], r)); length(ex) < 4 && push!(ex, (xs[i], ys[i], yo[i]))
        end
      end
      isempty(REF[:dif][k]) || @printf("LANES %-8s %-7s fm=%-5s %-40s in %d saved chunks: bitwise differing: NaN on both sides %d (x NaN in %d; e.g. bits (x, here, ref) %s), numeric %d, max dist %d, max ulp here %.4f ref %.4f e.g. (x, here, ref) %s\n",
                                       n, T, fm, sname, length(REF[:dif][k]), nn, nnx, string(exn), nl, md, es, eo, string(ex))
      flush(stdout)
    end
  end
  nctl = count(k -> k[3] && haskey(RES, (k[1], k[2], false, k[4])) && RES[k] != RES[(k[1], k[2], false, k[4])], keys(RES))
  println("control: keys where the FMA and no-FMA paths' checksums differ: ", nctl, " of ", count(k -> k[3], keys(RES)))
  println("chunks saved for the lane comparison: ", sum(length, values(DIFS)))
  serialize(OUT, Dict(:h => RES, :dif => DIFS))
  println("done")
end
main()
