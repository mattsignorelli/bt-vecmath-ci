# julia cmp-mt.jl <a.jls> <b.jls>: per case of mt.jl, whether the final coordinates and states of
# two runs are bitwise equal, else the number of differing entries and the largest difference
using Serialization, Printf
a, b = deserialize(ARGS[1]).res, deserialize(ARGS[2]).res
for k in sort(collect(keys(a)))
  (va, sa), (vb, sb) = a[k], b[k]
  isequal((va, sa), (vb, sb)) && (println("CMP $k SAME"); continue)
  d = abs.(Float64.(va) .- Float64.(vb)); m = .!isequal.(va, vb)
  @printf("CMP %s DIFF %d of %d entries, max |diff| %.3e, states differ %d\n", k, count(m),
          length(va), maximum(filter(isfinite, d); init=0.0), count(sa .!= sb))
end
