# Distribution-image probe of the vector math per kernel path: the kindspeed worker's cells
# (kscases.jl, unchanged copy) and single elements (cases.jl), Float64/Float32, spin on/off,
# prepared track!. The workload runs `measure` for every case and variant, so with the image in
# use the timed kernels are its code.
module KindProbe
using BeamTracking, Beamlines, Random, PrecompileTools
const BTBL = Base.get_extension(BeamTracking, :BeamTrackingBeamlinesExt)

# kscases.jl builds its Beamlines in `const CASES = [...]`: here a function building them per call
# (no Beamline is stored in the image)
module KS
  using BeamTracking, Beamlines
  include(ex -> Meta.isexpr(ex, :const) && Meta.isexpr(ex.args[1], :(=)) &&
                ex.args[1].args[1] === :CASES ? :(ks_cases() = $(ex.args[1].args[2])) : ex,
          joinpath(@__DIR__, "kscases.jl"))
end
include("cases.jl")
# all cases: name, line() (a new Beamline), amp, t_ref, multi (a kindspeed cell)
const ALL = vcat([(; name="ks:" * first(p), line=() -> last(KS.ks_cases()[i])[1],
                   amp=last(p)[2], t_ref=0.0, multi=true) for (i, p) in enumerate(KS.ks_cases())],
                 CASES)

# Deterministic particles, independent of N; every 5th 5x larger
v0(T, N, amp) = [T(amp[k]*sin(i*(1.3 + 0.37k*sqrt(2)) + 2.3k^2)*(i % 5 == 0 ? 5 : 1))
                 for i in 1:N, k in 1:6]

function setup(c, T, spin, N)
  line = c.line()
  b = Bunch(; v=v0(T, N, c.amp), species=line.species_ref, p_over_q_ref=line.p_over_q_ref, spin,
            t_ref=c.t_ref)
  chains = BTBL.prepare(b, line; notify=false)
  b0 = (copy(b.coords.v), b.coords.q === nothing ? nothing : copy(b.coords.q),
        copy(b.coords.state), b.p_over_q_ref, b.t_ref)
  return b, chains, b0
end

function reset!(b, b0)
  copyto!(b.coords.v, b0[1])
  b0[2] === nothing || copyto!(b.coords.q, b0[2])
  copyto!(b.coords.state, b0[3])
  b.p_over_q_ref = b0[4]; b.t_ref = b0[5]; b.s = zero(b.s); b.step = 0
  return b
end

# The result of one track! of n_turns (seeded), then nsamp samples of reps x (reset, track! of
# n_turns); returns (time per track! call of each sample in s, result)
function measure(c, T, spin, N, n_turns, reps, nsamp)
  b, chains, b0 = setup(c, T, spin, N)
  Random.seed!(1); reset!(b, b0); track!(b, chains; n_turns)
  q = b.coords.q
  res = (copy(b.coords.v), q === nothing ? nothing : copy(q), copy(b.coords.state))
  ts = Float64[]
  for _ in 1:nsamp
    Random.seed!(1)
    t = time_ns()
    for _ in 1:reps
      reset!(b, b0); track!(b, chains; n_turns)
    end
    push!(ts, (time_ns() - t)/1e9/reps)
  end
  return ts, res
end

# (plat copy) the FMA decision of VecMath as compiled in this package's code (the image's code
# when the image is used: a constant per CPU clone)
hasfma() = isdefined(BeamTracking, :VecMath) ? (BeamTracking.VecMath._has_fma(Float64), BeamTracking.VecMath._has_fma(Float32)) : (:main, :main)
@compile_workload begin
  hasfma()
  for c in filter(c -> occursin(Regex(get(ENV, "KP_FILTER", "")), c.name), ALL), T in (Float64, Float32), spin in (false, true)
    try
      measure(c, T, spin, 17, 1, 1, 1)
    catch
    end
  end
end
end
