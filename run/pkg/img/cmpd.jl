# julia cmpd.jl A.jls B.jls: KindProbe run.jl results, per case isequal of the tracked result
# (v, q, state; errors equal when both error); counts and the differing cases with max |dv|
using Serialization
A, B = deserialize(ARGS[1]), deserialize(ARGS[2])
iserr(x) = x[1] == "ERR"
ne = 0; nd = 0
for k in sort(collect(union(keys(A), keys(B))))
  global ne, nd
  (haskey(A, k) && haskey(B, k)) || (println("MISSING ", k); continue)
  a, b = A[k], B[k]
  if (iserr(a) && iserr(b)) || (!iserr(a) && !iserr(b) && isequal(a[3], b[3]))
    ne += 1
  else
    nd += 1
    dv = iserr(a) || iserr(b) ? "error on one side" :
         "max|dv| $(maximum(abs.(filter(isfinite, a[3][1] .- b[3][1])); init=0.0)), rows " *
         string(unique(first.(Tuple.(findall(.!isequal.(a[3][1], b[3][1]))))))[1:min(end, 80)]
    println("DIFF ", k, " ", dv)
  end
end
println("equal $ne, differing $nd: ", basename(ARGS[1]), " vs ", basename(ARGS[2]))
