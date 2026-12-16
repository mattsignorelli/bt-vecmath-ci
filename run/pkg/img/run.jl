# julia run.jl <out.jls> <reps.txt> <calib|time> [nsamp]: every KindProbe case x T x spin x N.
# calib: writes reps.txt (name, n_turns, reps: one sample ~25 ms; one turn per track! call, reps
# calls each from the initial particles: many turns of the cells lose most particles); time: nsamp
# samples
using KindProbe, BeamTracking, Serialization, Printf
const OUT, REPS, MODE = ARGS[1], ARGS[2], ARGS[3]
const NSAMP = length(ARGS) > 3 ? parse(Int, ARGS[4]) : 7
for m in (BeamTracking, Base.get_extension(BeamTracking, :BeamTrackingBeamlinesExt), KindProbe)
  println(m, " ", Base.pkgorigins[Base.PkgId(m)].cachepath)
end
println("BT ", pathof(BeamTracking), " threads ", Threads.nthreads(), " cpu ", Sys.CPU_NAME)
# (plat copy) the FMA decision in KindProbe's compiled code, and in code compiled now (JIT);
# KP_FILTER: only the cases whose name matches (the negative control runs a subset)
println("HASFMA image-code ", KindProbe.hasfma(), " jit ", (Core.Intrinsics.have_fma(Float64), Core.Intrinsics.have_fma(Float32)))
const KPF = Regex(get(ENV, "KP_FILTER", ""))
reps = Dict{String,Tuple{Int,Int}}()
MODE == "time" && for l in readlines(REPS)
  k, nt, r = split(l, '\t'); reps[k] = (parse(Int, nt), parse(Int, r))
end
res = Dict{String,Any}()
for c in filter(c -> occursin(KPF, c.name), KindProbe.ALL), T in (Float64, Float32), spin in (false, true), N in (1000, 17)
  name = "$(c.name) $T spin=$spin N=$N"
  r = try
    if MODE == "calib"
      ts, out = KindProbe.measure(c, T, spin, N, 1, 1, 3)
      ts, out = KindProbe.measure(c, T, spin, N, 1, max(1, ceil(Int, 0.025/minimum(ts))), 3)
      reps[name] = (1, min(10^6, max(1, ceil(Int, 0.025/minimum(ts)))))
    else
      ts, out = KindProbe.measure(c, T, spin, N, get(reps, name, (1, 1))..., NSAMP)
    end
    (minimum(ts), ts, out)
  catch e
    ("ERR", string(typeof(e)) * ": " * first(sprint(showerror, e), 300))
  end
  res[name] = r
  if r[1] == "ERR"
    @printf("%-50s ERR %s\n", name, r[2])
  else
    @printf("%-50s %11.4e s/call spread %.3f lost %d %s\n", name, r[1], maximum(r[2])/r[1] - 1,
            count(!=(0x1), r[3][3]), all(isfinite, r[3][1]) ? "" : "NONFINITE")
  end
  flush(stdout)
end
serialize(OUT, res)
MODE == "calib" && open(REPS, "w") do io
  for (k, (nt, r)) in sort(collect(reps)); println(io, k, '\t', nt, '\t', r); end
end
println("cases ", length(res), " errors ", count(r -> r[1] == "ERR", values(res)))
