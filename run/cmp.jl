# julia --project=<env> cmp.jl <before.jls> <after.jls>: per case isequal; for differences the
# largest relative difference (Float32 cases are expected to differ by rounding in rad cases)
using Serialization
a, b = deserialize(ARGS[1]), deserialize(ARGS[2])
ks = sort(collect(union(keys(a), keys(b))))
counts = Dict{String,Int}()
for k in ks
  x, y = get(a, k, "MISSING"), get(b, k, "MISSING")
  prec = occursin("Float32", k) ? "F32" : "F64"
  if isequal(x, y)
    st = x isa String ? "equal (both: $(x[1:min(end, 80)]))" : "equal"
  elseif x isa String || y isa String
    st = "status: before $(x isa String ? x[1:min(end, 80)] : "ok") | after $(y isa String ? y[1:min(end, 80)] : "ok")"
  else
    va, vb = x isa Tuple ? (Float64.(x[1]), Float64.(y[1])) : (reduce(vcat, x), reduce(vcat, y))
    d = maximum(abs.(va .- vb) ./ max.(abs.(va), 1e-300))
    # Also relative to the scale of each coordinate (column), which a value near 0 does not blow up
    sc = va isa Matrix ? maximum(j -> maximum(abs.(va[:, j] .- vb[:, j]))/max(maximum(abs, va[:, j]), 1e-300),
                                 1:size(va, 2)) : d
    nn = "NaN before/after $(count(isnan, va))/$(count(isnan, vb))"
    st = "DIFFERENT max rel diff $(round(d; sigdigits=3)) per column scale $(round(sc; sigdigits=3)) $nn" *
         (x isa Tuple && x[2] != y[2] ? " STATE DIFFERS (alive before/after $(count(==(0x01), x[2]))/$(count(==(0x01), y[2])))" : "")
  end
  c = prec * " " * first(split(st, ' '))
  counts[c] = get(counts, c, 0) + 1
  st == "equal" || println(rpad(k, 60), st)
end
println("SUMMARY ", sort(collect(counts)))
