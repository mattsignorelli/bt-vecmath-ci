# julia cmp.jl A.jls B.jls: per case isequal; for differing cases the number of differing
# leaves (particles: rows of v and q, state), max relative difference, max ulps
using Serialization, Printf
length(ARGS) > 3 && @eval using BeamTracking, Beamlines, SciBmad, GTPSA # types in the results
A, Bd = deserialize(ARGS[1]), deserialize(ARGS[2])
# leaves: path => value (numbers), arrays of floats kept whole
leaves!(d, p, x::AbstractArray{<:AbstractFloat}) = (d[p] = x)
leaves!(d, p, x::Union{Number,AbstractString,Symbol,Nothing,Missing}) = (d[p] = x)
leaves!(d, p, x::Union{AbstractArray,Tuple,NamedTuple}) =
  foreach(i -> leaves!(d, "$p[$i]", x[i]), eachindex(x))
leaves!(d, p, x::AbstractDict) = foreach(k -> leaves!(d, "$p.$k", x[k]), sort(collect(keys(x))))
leaves!(d, p, x) = (d[p] = x)
ulps(a::T, b::T) where {T<:AbstractFloat} =
  (isfinite(a) && isfinite(b)) ? Float64(abs(Int128(reinterpret(Signed, a)) - Int128(reinterpret(Signed, b))))*
  (signbit(a) == signbit(b)) + (signbit(a) != signbit(b))*Inf : NaN
rel(a, b) = a == b ? 0.0 : abs(Float64(a) - Float64(b))/max(abs(Float64(a)), abs(Float64(b)))
rng(ix) = isempty(ix) ? "-" : join([length(r) == 1 ? "$(first(r))" : "$(first(r))-$(last(r))"
  for r in begin
    rs = UnitRange{Int}[]; for i in ix
      (!isempty(rs) && last(rs[end]) == i - 1) ? (rs[end] = first(rs[end]):i) : push!(rs, i:i) end; rs
  end], ",")
neq = 0; nd = 0
# (a third argument: only the cases of A)
for k in sort(collect(length(ARGS) > 2 ? keys(A) : union(keys(A), keys(Bd))))
  global neq, nd
  haskey(A, k) && haskey(Bd, k) || (println("MISSING  ", k); continue)
  a, b = A[k], Bd[k]
  if isequal(a, b); neq += 1; continue; end
  nd += 1
  la, lb = Dict{String,Any}(), Dict{String,Any}()
  leaves!(la, "", a); leaves!(lb, "", b)
  if keys(la) != keys(lb)
    println("DIFF  ", k, "  structure differs: ", length(la), " vs ", length(lb), " leaves ",
            first(repr(a), 200), " | ", first(repr(b), 200)); continue
  end
  nleaf = 0; nel = 0; mr = 0.0; mu = 0.0; rows = Set{Int}(); other = String[]; per = String[]
  for p in sort(collect(keys(la)))
    x, y = la[p], lb[p]
    isequal(x, y) && continue
    nleaf += 1
    if x isa Union{AbstractFloat,AbstractArray{<:AbstractFloat}} && size(x) == size(y)
      xv, yv = x isa AbstractArray ? (x, y) : ([x], [y])
      dd = findall(.!isequal.(xv, yv))
      push!(per, @sprintf("%s: %d, max rel %.3g", p, length(dd), maximum(rel.(xv[dd], yv[dd]))))
    end
    if x isa AbstractArray{<:AbstractFloat} && y isa AbstractArray && size(x) == size(y)
      for I in CartesianIndices(x)
        isequal(x[I], y[I]) && continue
        nel += 1; mr = max(mr, rel(x[I], y[I])); mu = max(mu, ulps(x[I], y[I]))
        ndims(x) == 2 && push!(rows, I[1])
      end
    elseif x isa AbstractFloat && y isa AbstractFloat
      nel += 1; mr = max(mr, rel(x, y)); mu = max(mu, ulps(x, y))
    else
      push!(other, "$p: $(first(repr(x), 80)) vs $(first(repr(y), 80))")
    end
  end
  @printf("DIFF  %s\n      leaves %d, elements %d, max rel %.3g, max ulps %.3g, rows %s\n", k,
          nleaf, nel, mr, mu, rng(sort(collect(rows))))
  isempty(other) || println("      non-float: ", join(other[1:min(end, 5)], "; "))
  println("      per leaf: ", join(per[1:min(end, 8)], "; "))
end
println("equal $neq, differing $nd, total $(length(union(keys(A), keys(Bd))))")
