# julia -t 1 esr.jl <label> <out.jls>: ESR (the tree's test/lattices/esr.jl) 10 turns, prepared
# track! (BTBL.prepare outside the timed region), 1000 particles Float64 and Float32; minimum of
# repeated samples (>= 5, >= 4 s), with allocated bytes and GC time of every sample; final
# coordinates serialized. From recipes/perf/esr.jl (BeamTracking only, no SciBmad)
using BeamTracking, Beamlines, SIMD, Serialization, Printf
const BTBL = Base.get_extension(BeamTracking, :BeamTrackingBeamlinesExt)
label, out = ARGS
println(label, ": BeamTracking ", pathof(BeamTracking), ", VecMath ", isdefined(BeamTracking, :VecMath),
        ", SIMDMathFunctions loaded ", any(m -> nameof(m) === :SIMDMathFunctions, values(Base.loaded_modules)),
        ", sin(Vec{8,Float64}) from ", which(sin, (Vec{8,Float64},)).module, ", cpu ", Sys.CPU_NAME,
        ", threads ", Threads.nthreads())
const ESRING = include(joinpath(pkgdir(BeamTracking), "test", "lattices", "esr.jl"))
const amp = (1e-3, 1e-4, 1e-3, 1e-4, 1e-3, 1e-4)
v0(T, N) = [T(amp[k] * sin(1.7i + 2.3k^2)) for i in 1:N, k in 1:6]
res = Dict{String,Any}(); tim = Dict{String,Any}()
for T in (Float64, Float32)
  c = "prep $T"
  samples = NTuple{3,Float64}[]; fin = nothing
  sample() = begin
    b = Bunch(; v=v0(T, 1000), species=ESRING.species_ref, p_over_q_ref=ESRING.p_over_q_ref)
    ch = BTBL.prepare(b, ESRING; notify=false)
    st = @timed track!(b, ch; n_turns=10)
    (b, (st.time, Float64(st.bytes), st.gctime))
  end
  t1 = @elapsed sample()
  t0 = time()
  while length(samples) < 5 || time() - t0 < 4.0
    b, s = sample(); push!(samples, s); fin = b
  end
  ts = first.(samples)
  tim[c] = samples; res[c] = (copy(fin.coords.v), copy(fin.coords.state))
  @printf("ESR %s %-12s min %.5f s median %.5f max %.5f (%d samples, first call %.1f s) bytes max %d gc max %.4f s lost %d\n",
          label, c, minimum(ts), sort(ts)[(end + 1) ÷ 2], maximum(ts), length(ts), t1,
          maximum(s[2] for s in samples), maximum(s[3] for s in samples),
          count(!=(0x1), fin.coords.state))
  flush(stdout)
end
serialize(out, (; res, tim))
