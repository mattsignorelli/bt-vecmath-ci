# julia fun4.jl <outdir>: normalized native code of the Float64 functions that r6est changes, for
# Vec{4,Float64} (32 bytes: Estrin in r6est) and Vec{8,Float64} (64 bytes: Horner in both), inlined
# in a SIMD loop as fun22.jl; one line per function with its instruction count.
using BeamTracking, SIMD, InteractiveUtils
const OUT = ARGS[1]; mkpath(OUT)
function run!(o::Vector{T}, f::F, x::Vector{T}, ::Val{W}) where {T,F,W}
  lane = SIMD.VecRange{W}(0)
  @inbounds for i in 1:W:length(x)
    o[lane + i] = f(x[lane + i])
  end
  o
end
for W in (4, 8), f in (sin, cos, asin, acos, atan, sinh, cosh, tanh, sincos, exp, log)
  g = f === sincos ? (x -> ((s, c) = sincos(x); s + c)) : f
  io = IOBuffer()
  code_native(io, run!, (Vector{Float64}, typeof(g), Vector{Float64}, Val{W}); debuginfo=:none,
              syntax=:intel)
  ls = String[]
  for l in split(String(take!(io)), '\n')
    l = strip(replace(l, r"[#;].*$" => ""))
    (isempty(l) || startswith(l, ".") || endswith(l, ":")) && continue
    push!(ls, replace(l, r"0x[0-9a-f]+" => "ADDR", r"\b\d{7,}\b" => "N", r"_\d+" => "_N",
                      r"\.LBB\d+_\d+" => "LBB"))
  end
  write(joinpath(OUT, "$(nameof(f))-$W.s"), join(ls, '\n'))
  println("FUN4 $(rpad(nameof(f), 7)) W $W instr $(length(ls)) fma $(count(l -> occursin("fmadd", l), ls)) mul $(count(l -> occursin(r"^vmul", l), ls))")
end
