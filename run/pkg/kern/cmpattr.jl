# julia cmpattr.jl <main prefix> <r5 prefix> <nparts> <attr tag>: for the cases of the attr runs:
# hook-main == main and hook-branch == r5 (isequal; errors compared as both-error), and for every
# case where main != r5, the functions f whose r5 result alone (mix:f) changes main's result, and
# whether that single swap gives r5's result
using Serialization
ld(p, n) = merge((deserialize("$p-$k.jls") for k in 1:n)...)
M, R = ld(ARGS[1], parse(Int, ARGS[3])), ld(ARGS[2], parse(Int, ARGS[3]))
tag = ARGS[4]
fs = filter(f -> startswith(f, "attr-$tag-") && endswith(f, ".jls"), readdir("res"))
A = Dict(replace(f, "attr-$tag-" => "", ".jls" => "") => deserialize(joinpath("res", f)) for f in fs)
iserr(x) = x isa Tuple && length(x) == 2 && x[1] == "ERR"
eq(a, b) = (iserr(a) && iserr(b)) || isequal(a, b)
hm, hb = A["main"], A["branch"]
mixes = sort([k for k in keys(A) if startswith(k, "mix-")])
nm = count(k -> eq(hm[k], M[k]), keys(hm)); nb = count(k -> eq(hb[k], R[k]), keys(hb))
println("attr cases ", length(hm), ": hook-main == main ", nm, ", hook-branch == r5 ", nb)
for k in keys(hm)
  eq(hm[k], M[k]) || println("  hook-main != main: ", k)
  eq(hb[k], R[k]) || println("  hook-branch != r5: ", k)
end
nerr = count(k -> iserr(M[k]) && iserr(R[k]), keys(hm))
println("cases erroring on both main and r5: ", nerr, "; erroring on one side only: ",
        count(k -> iserr(M[k]) != iserr(R[k]), keys(hm)))
for k in sort(collect(keys(hm)))
  eq(M[k], R[k]) && continue
  ch = [m[5:end] for m in mixes if !eq(A[m][k], M[k])]
  ex = [m[5:end] for m in mixes if eq(A[m][k], R[k])]
  println("DIFF ", k, " | changed by r5's: ", join(ch, ","), " | alone gives r5: ",
          isempty(ex) ? "-" : join(ex, ","))
end
