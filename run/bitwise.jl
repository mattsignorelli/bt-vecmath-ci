# julia --project=<env> bitwise.jl <BeamTracking dir> <out.jls>
# Tracks a fixed set of radiation cases (rad_damping and/or rad_fluctuations, seeded) through every
# tracking method that radiates, and serializes per case (v, state) or the error. Float64 must be
# bitwise equal before/after the fix; Float32 changes by rounding (reported by cmp.jl). Run with
# JULIA_NUM_THREADS=1 (the random streams then do not depend on the thread count).
using BeamTracking, Beamlines, GTPSA, Random, Serialization, StaticArrays
const BTBL = Base.get_extension(BeamTracking, :BeamTrackingBeamlinesExt)
btdir, out = ARGS
println("BT: ", pathof(BeamTracking))
res = Dict{String,Any}()
v0 = [1e-3 1e-4 -1e-3 2e-4 1e-3 1e-4; -2e-3 0 1e-3 -1e-4 0 -2e-4]
vN(T, n) = T.(reduce(vcat, (v0[mod1(k, 2):mod1(k, 2), :] .* (1 + k/n) for k in 1:n)))  # n particles
function trackcase(name, line, T; n = 2, seed = 1, prepared = false, species = line.species_ref)
  key = "$name $T n=$n" * (prepared ? " prepared" : "")
  try
    b = Bunch(vN(T, n); species, p_over_q_ref = line.p_over_q_ref)
    Random.seed!(seed)
    if prepared
      track!(b, BTBL.prepare(b, line; notify = false))
    else
      track!(b, line)
    end
    res[key] = (copy(b.coords.v), copy(b.coords.state))
  catch err
    res[key] = "ERROR " * sprint(showerror, err)[1:min(end, 200)]
  end
  println(key, ": ", res[key] isa String ? res[key] : "ok")
end
function dipole(x, y, s, t, p)
  g, Kn0 = p
  return (0.0, 0.0, 0.0, -Kn0*(x + g*x^2/2)),
         (0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, -Kn0*(1 + g*x), 0.0, 0.0, 0.0)
end
e = Species("electron")
hard = (fringe_in = HardEdge(cylindrical_dipole = false), fringe_out = HardEdge(cylindrical_dipole = false))
for (rd, rf) in ((true, false), (false, true), (true, true))
  tag = (rd ? "damp" : "") * (rf ? "fluct" : "")
  rad = (rad_damping = rd, rad_fluctuations = rf)
  eles = Any[]
  for order in (2, 4, 6, 8), ns in (1, 2)
    push!(eles, ("bendkick o$order ns$ns", SBend(; L = 2.0, g = 0.01, tracking_method = BendKick(order = order), n_steps = ns, rad...)))
  end
  push!(eles, ("bendkick Kn1 tilt", SBend(; L = 2.0, g = 0.01, Kn1 = 0.1, tilt_ref = 0.4, tracking_method = BendKick(), n_steps = 2, rad...)))
  push!(eles, ("bendkick straight Kn0 Ks0", LatElement(; L = 1.0, Kn0 = 0.02, Ks0 = -0.01, tracking_method = BendKick(), n_steps = 2, rad...)))
  push!(eles, ("exact bend", LatElement(; L = 1.5, g_ref = 0.03, tracking_method = Exact(), rad..., hard...)))
  push!(eles, ("exact elsep", LatElement(; L = 2.0, En0 = 1e7, tracking_method = Exact(), n_steps = 2, rad..., hard...)))
  push!(eles, ("implicit dipole", LatElement(; L = 2.0, g_ref = 0.01, four_potential = dipole, four_potential_params = (0.01, 0.01), four_potential_normalized = true, tracking_method = Implicit(order = 2), n_steps = 2, rad..., hard...)))
  push!(eles, ("driftkick sext", Sextupole(; L = 0.8, Kn2 = 1.3, tracking_method = DriftKick(order = 4), n_steps = 2, rad...)))
  push!(eles, ("matrixkick quad", Quadrupole(; L = 2.0, Kn1 = 0.1, Ks1 = 0.02, tracking_method = MatrixKick(order = 4), n_steps = 2, rad...)))
  push!(eles, ("solenoidkick", Solenoid(; L = 1.5, Ksol = 0.3, Kn1 = 0.05, tracking_method = SolenoidKick(order = 4), n_steps = 2, rad...)))
  push!(eles, ("rfcavity driftkick", RFCavity(; L = 2.0, voltage = 1e6, rf_frequency = 5e8, Kn1 = 0.01, tracking_method = DriftKick(), n_steps = 2, rad...)))
  push!(eles, ("sagan mult", RFCavity(; L = 2.0, voltage = 1e6, rf_frequency = 1e9, Kn0 = 0.015, Kn1L = 0.001, tracking_method = SaganCavity(n_cells = 3), dE_ref = 0.0, rad...)))
  push!(eles, ("sagan sol", RFCavity(; L = 2.0, voltage = 1e6, rf_frequency = 1e9, Ksol = 0.01, Kn1L = 0.001, tracking_method = SaganCavity(n_cells = 3, L_active = 1.0), dE_ref = 0.0, rad...)))
  for (name, ele) in eles, E in (1e9, 18e9)
    # SaganCavity needs the reference before the cavity: the Beamline of the cavity in a Branch
    line = startswith(name, "sagan") ?
      Branch([Marker(E_ref = E, species_ref = e), deepcopy(ele)]).beamlines[2] :
      Beamline([ele]; species_ref = e, E_ref = E)
    for T in (Float64, Float32), n in (2, 17)
      trackcase("$tag $name E$E", line, T; n)
    end
    E == 18e9 && trackcase("$tag $name E$E", line, Float64; n = 17, prepared = true)
  end
  # Other species: positrons and protons (damping and fluctuations use mass and charge)
  for (spname, E) in (("positron", 18e9), ("proton", 1e12))
    line = Beamline([SBend(; L = 2.0, g = 0.01, tracking_method = BendKick(), n_steps = 2, rad...)]; species_ref = Species(spname), E_ref = E)
    for T in (Float64, Float32)
      trackcase("$tag bend $spname E$E", line, T; n = 17)
    end
  end
end
# TPS with damping (the Float64 branch, also for TPS)
for tm in (BendKick(), Exact())
  key = "TPS damp $(typeof(tm))"
  try
    line = Beamline([SBend(L = 2.0, g = 0.01, tracking_method = tm, rad_damping = true)]; species_ref = e, E_ref = 18e9)
    b = Bunch(vars(Descriptor(6, 2)); species = e, p_over_q_ref = line.p_over_q_ref)
    track!(b, line)
    res[key] = [[t[i] for i in 0:GTPSA.numcoefs(t)-1] for t in b.coords.v]
  catch err
    res[key] = "ERROR " * sprint(showerror, err)[1:min(end, 200)]
  end
  println(key, ": ", res[key] isa String ? res[key] : "ok")
end
# ESR, two turns, every element radiating (damping, then damping and fluctuations)
include(joinpath(btdir, "test", "lattices", "esr.jl"))
for (rd, rf) in ((true, false), (true, true))
  foreach(ele -> (ele.rad_damping = rd; ele.rad_fluctuations = rf), ring.line)
  # amp = 1 loses both particles within 2 turns (also in Float64 on main); amp = 0.01 keeps them
  for T in (Float64, Float32), amp in (1, 0.01)
    key = "ESR rad_damping=$rd rad_fluctuations=$rf amp=$amp $T"
    try
      b = Bunch(T.(amp*v0); species = ring.species_ref, p_over_q_ref = ring.p_over_q_ref)
      Random.seed!(5)
      track!(b, ring); track!(b, ring)
      res[key] = (copy(b.coords.v), copy(b.coords.state))
    catch err
      res[key] = "ERROR " * sprint(showerror, err)[1:min(end, 200)]
    end
    println(key, ": ", res[key] isa String ? res[key] : "ok")
  end
end
serialize(out, res)
println("cases: ", length(res))
