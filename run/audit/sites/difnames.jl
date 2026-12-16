# julia difnames.jl <main prefix> <r6 prefix> <nparts>: element names (sites.jl's case prefix before
# " | ") of the cases where main and r6 differ, not counting cases that error on both sides; prints
# one regex matching exactly those names (PCRE \Q..\E), or "NONE"
using Serialization
ld(p, n) = merge((deserialize("$p-$k.jls") for k in 1:n)...)
M, R = ld(ARGS[1], parse(Int, ARGS[3])), ld(ARGS[2], parse(Int, ARGS[3]))
iserr(x) = x isa Tuple && length(x) == 2 && x[1] == "ERR"
ks = [k for k in union(keys(M), keys(R)) if !(haskey(M, k) && haskey(R, k) &&
      ((iserr(M[k]) && iserr(R[k])) || isequal(M[k], R[k])))]
names = sort(unique(first.(split.(ks, " | "))))
println(stderr, length(ks), " differing cases in ", length(names), " elements: ", join(names, "; "))
print(isempty(names) ? "NONE" : join(["^\\Q" * n * "\\E\$" for n in names], "|"))
