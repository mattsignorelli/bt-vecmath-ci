# julia sites.jl <out.jls> [regex] [part k/n]: targeted cases for the vector-math call sites of
# BeamTracking (the inventory ids in the comments), serialized as Dict(case => (v, q, state)).
# Every case: N in (13, 16, 17, 1003) (Float64: 8+4+1, 8+8, 8+8+1, 125*8+3 lanes; Float32: 8+5,
# 16, 16+1, 62*16+8+3), Float64 and Float32, spin off/on, prepared and plain track!. Particles:
# every 5th 5x larger, so every vector (full and half width) mixes small and large lanes
using BeamTracking, Beamlines, GTPSA, Serialization, Random, Printf
const OUT = ARGS[1]
const FILT = length(ARGS) > 1 ? Regex(ARGS[2]) : r""
const PART = length(ARGS) > 2 ? parse.(Int, split(ARGS[3], "/")) : [1, 1]
const BTBL = Base.get_extension(BeamTracking, :BeamTrackingBeamlinesExt)
const res = Dict{String,Any}()
println("BeamTracking ", pathof(BeamTracking), " threads ", Threads.nthreads())

function case(f, name)
  isdefined(Main, :HK_CASE) && (Main.HK_CASE[] = first(split(name, " | ")))
  t = @elapsed r = try
    f()
  catch e
    ("ERR", first(sprint(showerror, e), 300))
  end
  res[name] = r
  @printf("%-80s %7.2f s %s\n", name, t, r isa Tuple && r[1] == "ERR" ? replace(strip(r[2]), r"\s+" => " ") : "")
  flush(stdout)
end

fac(i, far) = (i % 5 == 0 ? 5 : 1)*(far ? (i % 7 == 0 ? 30 : 1)*(i % 11 == 0 ? 40 : 1)*
                                         (i == 1001 ? 1000 : 1) : 1)
v0f(T, N, amp; far=false) =
  [T(amp[k]*sin(i*(1.3 + 0.37k*sqrt(2)) + 2.3k^2)*fac(i, far)) for i in 1:N, k in 1:6]

function trk(line, T, N, spin, mode; amp, seed=1, t_ref=0.0, far=false, pq=line.p_over_q_ref)
  b = Bunch(; v=v0f(T, N, amp; far), species=line.species_ref, p_over_q_ref=pq, spin, t_ref)
  Random.seed!(seed)
  if mode === :prepared
    chains = BTBL.prepare(b, line; notify=false)
    track!(b, chains)
  else
    track!(b, line)
  end
  q = b.coords.q
  return (copy(b.coords.v), q === nothing ? nothing : copy(q), copy(b.coords.state))
end

const e, p = Species("electron"), Species("proton")
const AT = PhaseRef.AboveTransition
HE = (; fringe_in=HardEdge(), fringe_out=HardEdge())
RAD = (; rad_damping=true, rad_fluctuations=true)
# amplitudes (x, px, y, py, z, pz)
a1 = (1e-2, 2e-2, 1e-2, 2e-2, 1e-2, 1e-3)   # px/pt: small lanes 0.02 (series), large 0.1
a2 = (1e-3, 1e-4, 1e-3, 1e-4, 1e-3, 1e-4)
a3 = (2e-2, 2e-3, 2e-2, 2e-3, 1e-2, 1e-3)   # large x, y (multipole spin kicks)
aT = (1e-3, 1e-4, 1e-3, 1e-4, 1e-2, 1e-4)   # z: t ~ 3e-11 s (x5: 1.7e-10)
aI = (1e-4, 1e-5, 1e-5, 1e-6, 1e-3, 1e-4)
function dipole_pot(x, y, s, t, p) # uniform By = p[1] (normalized): As = -p[1]*x
  return (0.0, 0.0, 0.0, -p[1]*x), (0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0,
                                     -p[1], 0.0, 0.0, 0.0)
end
function sol_pot(x, y, s, t, p)
  K = p[1]
  return (0.0, -K*y/2, K*x/2, 0.0), (0.0, 0.0, 0.0, 0.0, 0.0, -K/2, 0.0, 0.0, K/2, 0.0, 0.0, 0.0,
                                     0.0, 0.0, 0.0, 0.0)
end

# (name, elements, species, E_ref, amplitudes, options)
C = Any[]
add(name, els, sp=e, E=18e9, amp=a1; kw...) = push!(C, (name, els, sp, E, amp, (; kw...)))
# bend_kick.jl:151,155,198,235 (asin, sincos, atan2, sin), :265,:269 spin, :45,70 (multipoles)
add("bend BK g0.5", () -> [SBend(; L=1.0, g=0.5, Kn0=0.5, tracking_method=BendKick())])
add("bend Ex g0.5", () -> [SBend(; L=1.0, g=0.5, Kn0=0.5, tracking_method=Exact())])
add("bend Ex g0.5 Kn0 0.6", () -> [SBend(; L=1.0, g=0.5, Kn0=0.6, tracking_method=Exact())])
add("bend BK g0.5 proton", () -> [SBend(; L=1.0, g=0.5, Kn0=0.5, tracking_method=BendKick())],
    p, 275e9)
# :202 one_sincu(thetap/2) with |thetap/2| >= 2; :220 sincos(d/4), |d/4| >= 0.1
add("bend Ex g4.5", () -> [SBend(; L=1.0, g=4.5, tracking_method=Exact())], e, 18e9, a2)
add("bend BK g4.5", () -> [SBend(; L=1.0, g=4.5, tracking_method=BendKick())], e, 18e9, a2)
add("bend Ex g4.5 Kn0 0", () -> [SBend(; L=1.0, g=4.5, Kn0=0.0, tracking_method=Exact())], e, 18e9, a2)
add("bend Ex g3 Kn0 -1", () -> [SBend(; L=1.0, g=3.0, Kn0=-1.0, tracking_method=Exact())], e, 18e9, a2)
add("dip Ex Kn0 0.8", () -> [LatElement(; L=1.0, Kn0=0.8, tracking_method=Exact())])
add("dip Ex Ks0 0.8", () -> [LatElement(; L=1.0, Ks0=0.8, tracking_method=Exact())])
add("dip BK Kn0 0.8", () -> [LatElement(; L=1.0, Kn0=0.8, tracking_method=BendKick())])
add("dip BK Ks0 0.8 Kn0 0.3", () -> [LatElement(; L=1.0, Kn0=0.3, Ks0=0.8, tracking_method=BendKick())])
add("bend BK mult", () -> [SBend(; L=1.0, g=0.1, Kn1=5.0, Kn2=50.0, tracking_method=BendKick(),
                                 n_steps=2)], e, 18e9, a3)
add("bend Ex mult", () -> [SBend(; L=1.0, g=0.1, Kn1=5.0, Kn2=50.0, tracking_method=Exact(),
                                 n_steps=2)], e, 18e9, a3)
# :89-99 exact_bend_constants on Vecs (batched g, L; Time() g_ref)
add("bend BK batch g", () -> [SBend(; L=1.0, g=BatchParam([0.05, 0.3, 0.6]), tracking_method=BendKick())])
add("bend Ex batch g", () -> [SBend(; L=1.0, g=BatchParam([0.05, 0.3, 0.6]), tracking_method=Exact())])
add("bend BK batch L", () -> [SBend(; L=BatchParam([0.5, 1.0, 2.0]), g=0.3, tracking_method=BendKick())])
add("bend BK time g_ref", () -> [SBend(; L=1.0, g_ref=0.3*(1 + 1e8*Time()), Kn0=0.3,
                                       tracking_method=BendKick())], e, 18e9, aT)
add("bend Ex time g_ref", () -> [SBend(; L=1.0, g_ref=0.3*(1 + 1e8*Time()), Kn0=0.3,
                                       tracking_method=Exact())], e, 18e9, aT)
# rfcavity_kick.jl:126,158,201
add("rf DK", () -> [RFCavity(; L=1.0, voltage=5e7, rf_frequency=5.9e8, zero_phase=AT,
                             tracking_method=DriftKick(), n_steps=2)], e, 18e9, a3)
add("rf DK 5GV", () -> [RFCavity(; L=1.0, voltage=5e9, rf_frequency=5.9e8, zero_phase=AT,
                                 tracking_method=DriftKick(), n_steps=2)], e, 18e9, a3)
add("rf DK mult", () -> [RFCavity(; L=1.0, voltage=5e7, rf_frequency=5.9e8, zero_phase=AT, Kn2=50.0,
                                  tracking_method=DriftKick(), n_steps=2)], e, 18e9, a3)
add("rf SK Ksol", () -> [RFCavity(; L=1.0, voltage=5e7, rf_frequency=5.9e8, zero_phase=AT, Ksol=3.0,
                                  tracking_method=SolenoidKick(), n_steps=2)], e, 18e9, a3)
add("crab SK", () -> [CrabCavity(; L=1.0, voltage=5e7, rf_frequency=5.9e8,
                                 tracking_method=SolenoidKick())], e, 18e9, a3)
# solenoid_kick.jl:75,77,110,114,34,48
add("sol SK", () -> [Solenoid(; L=1.0, Ksol=3.0, tracking_method=SolenoidKick())], e, 18e9, a3)
add("sol Ex", () -> [Solenoid(; L=1.0, Ksol=3.0, tracking_method=Exact())], e, 18e9, a3)
add("sol SK 0.15", () -> [Solenoid(; L=1.0, Ksol=0.15, tracking_method=SolenoidKick())], e, 18e9, a3)
add("sol SK mult", () -> [Solenoid(; L=1.0, Ksol=3.0, Kn1=5.0, Kn2=50.0,
                                   tracking_method=SolenoidKick())], e, 18e9, a3)
add("sol Ex mult", () -> [Solenoid(; L=1.0, Ksol=3.0, Kn1=5.0, Kn2=50.0, tracking_method=Exact())],
    e, 18e9, a3)
add("mult SK no sol", () -> [Quadrupole(; L=1.0, Kn1=5.0, Kn2=50.0, tracking_method=SolenoidKick())],
    e, 18e9, a3)
# quadrupole_kick.jl:100,132,206,389,35,66
add("quad MK", () -> [Quadrupole(; L=1.0, Kn1=6.0, tracking_method=MatrixKick())], e, 18e9, a3)
add("quad MK neg", () -> [Quadrupole(; L=1.0, Kn1=-6.0, tracking_method=MatrixKick())], e, 18e9, a3)
add("quad MK skew", () -> [Quadrupole(; L=1.0, Kn1=6.0, Ks1=3.0, tracking_method=MatrixKick())],
    e, 18e9, a3)
add("quad MK tilt", () -> [Quadrupole(; L=1.0, Kn1=6.0, tilt=0.3, tracking_method=MatrixKick())],
    e, 18e9, a3)
add("quad MK mult", () -> [Quadrupole(; L=1.0, Kn1=6.0, Kn2=50.0, tracking_method=MatrixKick())],
    e, 18e9, a3)
add("quad MK skew mult", () -> [Quadrupole(; L=1.0, Kn1=6.0, Ks1=3.0, Kn2=50.0,
                                           tracking_method=MatrixKick())], e, 18e9, a3)
add("quad MK 20 n1", () -> [Quadrupole(; L=1.0, Kn1=20.0, tracking_method=MatrixKick(), n_steps=1)],
    e, 18e9, a3)
add("quad MK skew 20 n1", () -> [Quadrupole(; L=1.0, Kn1=20.0, Ks1=10.0, tracking_method=MatrixKick(),
                                            n_steps=1)], e, 18e9, a3)
add("quad MK 200 n1", () -> [Quadrupole(; L=1.0, Kn1=200.0, tracking_method=MatrixKick(), n_steps=1)],
    e, 18e9, a2)
add("quad MK skew 200 n1", () -> [Quadrupole(; L=1.0, Kn1=200.0, Ks1=100.0, tracking_method=MatrixKick(),
                                             n_steps=1)], e, 18e9, a2)
# fringe.jl:444,468,472,530,263,351-359
add("fringe bend BK", () -> [SBend(; L=1.0, g=0.2, e1=0.1, e2=0.15, tracking_method=BendKick(), HE...)],
    e, 18e9, a3)
add("fringe bend Ex", () -> [SBend(; L=1.0, g=0.2, e1=0.1, e2=0.15, tracking_method=Exact(), HE...)],
    e, 18e9, a3)
add("fringe bend BK proton", () -> [SBend(; L=1.0, g=0.2, Kn1=1.0, e1=0.1, e2=0.15,
                                          tracking_method=BendKick(), HE...)], p, 275e9, a3)
add("fringe bend batch e1", () -> [SBend(; L=1.0, g=0.2, e1=BatchParam([0.0, 0.1, 0.3]), e2=0.15,
                                         tracking_method=BendKick(), HE...)], e, 18e9, a3)
add("fringe quad DK", () -> [Quadrupole(; L=1.0, Kn1=6.0, tracking_method=DriftKick(), HE...)],
    e, 18e9, a3)
add("fringe quad DK proton", () -> [Quadrupole(; L=1.0, Kn1=6.0, Kn2=50.0, tracking_method=DriftKick(),
                                               HE...)], p, 275e9, a3)
add("fringe elsep Ex", () -> [LatElement(; En0=-2e6, L=1.0, tracking_method=Exact(), HE...)],
    e, 1e7, a2)
# elsep.jl:43,62,101,102,109
add("elsep Ex 2e5", () -> [LatElement(; En0=-2e5, L=1.0, tracking_method=Exact(), fringe_at=Fringe.NoEnd)],
    e, 1e7, a2)
add("elsep Ex 2e6", () -> [LatElement(; En0=-2e6, L=1.0, tracking_method=Exact(), fringe_at=Fringe.NoEnd)],
    e, 1e7, a2)
add("elsep Ex 2e7", () -> [LatElement(; En0=-2e7, L=1.0, tracking_method=Exact(), fringe_at=Fringe.NoEnd)],
    e, 1e7, a2)
add("elsep Ex Es0 2e6", () -> [LatElement(; Es0=2e6, L=1.0, tracking_method=Exact(),
                                          fringe_at=Fringe.NoEnd)], e, 1e7, a2)
# elsep.jl:109, fringe.jl:351-359: spin rotations >= 2 rad (protons, p0c = 1 GeV, kE*L/ps ~ 2)
add("elsep Ex proton 2e9", () -> [LatElement(; En0=-2e9, L=1.0, tracking_method=Exact(),
                                             fringe_at=Fringe.NoEnd)], p, 1.3711e9, a2)
add("fringe elsep Ex proton 2e9", () -> [LatElement(; En0=-2e9, L=1.0, tracking_method=Exact(), HE...)],
    p, 1.3711e9, a2)
# (fringe.jl:351-359: the edge rotation is ~ (a + ...)*px*kE*x: extreme kE, x and px)
add("fringe elsep Ex proton 2e10", () -> [LatElement(; En0=-2e10, L=1.0, tracking_method=Exact(), HE...)],
    p, 1.3711e9, (0.1, 0.1, 0.1, 0.1, 1e-3, 1e-3))
# radiation.jl:223 per tracking method
add("rad BK bend", () -> [SBend(; L=2.0, g=0.01, tracking_method=BendKick(), n_steps=2, RAD...)],
    e, 18e9, aT; seed=7)
add("rad DK quad", () -> [Quadrupole(; L=0.5, Kn1=0.3, tracking_method=DriftKick(), RAD...)],
    e, 18e9, aT; seed=7)
add("rad SK sol", () -> [Solenoid(; L=1.0, Ksol=0.5, Kn1=0.3, tracking_method=SolenoidKick(), RAD...)],
    e, 18e9, aT; seed=7)
add("rad MK quad", () -> [Quadrupole(; L=0.5, Kn1=0.3, tracking_method=MatrixKick(), RAD...)],
    e, 18e9, aT; seed=7)
add("rad Ex bend", () -> [SBend(; L=2.0, g=0.01, tracking_method=Exact(), RAD...)], e, 18e9, aT; seed=7)
add("rad Ex sol", () -> [Solenoid(; L=1.0, Ksol=0.5, tracking_method=Exact(), RAD...)],
    e, 18e9, aT; seed=7)
add("rad Ex dip", () -> [LatElement(; L=1.0, Kn0=0.01, tracking_method=Exact(), RAD...)],
    e, 18e9, aT; seed=7)
add("rad Ex elsep", () -> [LatElement(; En0=-2e6, L=1.0, tracking_method=Exact(),
                                      fringe_at=Fringe.NoEnd, RAD...)], e, 1e7, a2; seed=7)
add("rad Implicit dipole", () -> [LatElement(; L=2.0, g_ref=0.01, four_potential=dipole_pot,
                                             four_potential_params=(0.01,),
                                             four_potential_normalized=true,
                                             tracking_method=Implicit(order=6), RAD...)],
    e, 18e9, aT; seed=7)
add("implicit sol", () -> [Solenoid(; four_potential=sol_pot, four_potential_params=(3.0,),
                                    four_potential_normalized=true, L=1.0,
                                    tracking_method=Implicit(), n_steps=4)], e, 18e9, a3)
# ibs_kick.jl:73 (far particles: exp of very negative arguments; Ns with 2003, 3001)
add("ibs gauss", () -> [Drift(; L=2.0, tracking_method=DriftKick(), ibs_model=IBSModel.Gaussian)],
    e, 18e9, aI; far=true, seed=3, Ns=(13, 16, 17, 1003, 2003, 3001))
add("ibs damp", () -> [Drift(; L=2.0, tracking_method=DriftKick(), ibs_model=IBSModel.GaussianDampingOnly)],
    e, 100e6, aI; far=true, seed=3, Ns=(13, 16, 17, 1003, 2003, 3001))
add("ibs gauss bend", () -> [SBend(; L=2.0, g=0.01, ibs_model=IBSModel.Gaussian)],
    e, 18e9, aI; far=true, seed=3)
# sagan_cavity.jl:217,282,226,244,299,313,330,336
E0 = 1e10
# (SaganCavity reads dE_ref of the Beamline: in a Branch after a Marker with E_ref, as BT's tests,
# dE_ref != 0 so that the cavity is a Beamline of its own; the Bunch at the entrance reference)
sg(cav, sp=e, E=E0) = () -> Branch([Marker(E_ref=E, species_ref=sp), cav()]).beamlines[2]
pqe, pqp = Beamlines.E_to_R(e, E0), Beamlines.E_to_R(p, 1.3711e9)
add("sagan thick", sg(() -> RFCavity(; L=2.0, voltage=0.2*E0, rf_frequency=1e9, dE_ref=0.1*E0,
                                     tracking_method=SaganCavity(n_cells=3, L_active=1.0), Ksol=0.01,
                                     Kn1L=0.001, zero_phase=AT)), e, E0, a3; pq=pqe)
add("sagan thick tw Ks0", sg(() -> RFCavity(; L=2.0, voltage=0.2*E0, rf_frequency=1e9, dE_ref=0.1*E0,
                                            Ks0=0.001, tracking_method=SaganCavity(n_cells=3),
                                            traveling_wave=true, zero_phase=AT)), e, E0, a3; pq=pqe)
add("sagan thick mult", sg(() -> RFCavity(; L=2.0, voltage=0.2*E0, rf_frequency=1e9, dE_ref=0.01*E0,
                                          tracking_method=SaganCavity(n_cells=3, L_active=1.0),
                                          Kn2L=50.0, zero_phase=AT)), e, E0, a3; pq=pqe)
add("sagan zeroL", sg(() -> RFCavity(; L=0.0, voltage=0.2*E0, rf_frequency=1e9, dE_ref=0.1*E0,
                                     Ksol=0.01, tracking_method=SaganCavity(n_cells=2),
                                     traveling_wave=false, phi0=0.1)), e, E0, a3; pq=pqe)
add("sagan zeroL active", sg(() -> RFCavity(; L=0.0, voltage=0.2*E0, rf_frequency=1e9, dE_ref=0.1*E0,
                                            tracking_method=SaganCavity(n_cells=4, L_active=0.0),
                                            zero_phase=PhaseRef.BelowTransition)), e, E0, a3; pq=pqe)
add("sagan rad mult", sg(() -> RFCavity(; L=2.0, voltage=0.2*E0, rf_frequency=1e9, dE_ref=0.01*E0,
                                        tracking_method=SaganCavity(n_cells=3, L_active=1.0),
                                        Kn1L=0.1, RAD..., zero_phase=AT)), e, E0, a3; pq=pqe, seed=7)
add("sagan thick proton", sg(() -> RFCavity(; L=2.0, voltage=1e9, rf_frequency=1e9, dE_ref=1e7,
                                            tracking_method=SaganCavity(n_cells=3, L_active=1.0),
                                            Ksol=0.5, Kn1L=1.0, zero_phase=AT), p, 1.3711e9),
    p, 1.3711e9, a3; pq=pqp)
# spin.jl thin (Exact L=0), DriftKick multipoles (kernel_utils.jl)
add("thin Ex", () -> [LatElement(; L=0.0, Kn2L=50.0, Kn1L=5.0, tracking_method=Exact())], e, 18e9, a3)
add("sext DK", () -> [Sextupole(; L=0.5, Kn2=100.0, tracking_method=DriftKick())], e, 18e9, a3)
# alignment.jl:12,17; coord_transforms.jl:76-79 (batched, Time())
add("align batch quad", () -> [Quadrupole(; L=1.0, Kn1=1.0, x_offset=1e-3, x_rot=BatchParam([0.01, 0.3]),
                                          tilt=BatchParam([0.1, 0.6]), tracking_method=DriftKick())])
add("align time quad", () -> [Quadrupole(; L=1.0, Kn1=1.0, tilt=0.3 + 1e9*Time(),
                                         y_rot=0.01*(1 + 1e9*Time()))], e, 18e9, aT)
add("align batch bend", () -> [SBend(; L=1.0, g=BatchParam([0.2, 0.5]), x_offset=1e-3, tilt=0.1,
                                     tracking_method=BendKick())])
add("align time bend", () -> [SBend(; L=1.0, g_ref=0.3*(1 + 1e8*Time()), Kn0=0.3, x_rot=0.01,
                                    tracking_method=BendKick())], e, 18e9, aT)
add("align tdp bend", () -> [SBend(; L=1.0, g=0.3, x_rot=0.01*(1 + 1e9*Time()), tilt=0.2,
                                   tracking_method=BendKick())], e, 18e9, aT)
# ext Time() sites: multipole tilt, RF phi0, face angle, skew dipole, straight dipole, elsep,
# patch, tilt_ref
add("time tilt1 quad", () -> [Quadrupole(; L=1.0, Kn1=1.0, tilt1=0.3 + 1e9*Time())], e, 18e9, aT)
add("time rf phi0", () -> [RFCavity(; L=1.0, voltage=5e7, rf_frequency=5.9e8, zero_phase=AT,
                                    phi0=0.1 + 1e9*Time(), tracking_method=DriftKick())], e, 18e9, aT)
add("time fringe e1", () -> [SBend(; L=1.0, g=0.2, e1=0.1 + 1e9*Time(), e2=0.1, HE...)], e, 18e9, aT)
add("time skew dip BK", () -> [LatElement(; L=1.0, Kn0=0.3, Ks0=0.3 + 1e9*Time(),
                                          tracking_method=BendKick())], e, 18e9, aT)
add("time dip Ex", () -> [LatElement(; L=1.0, Kn0=0.3 + 1e9*Time(), tracking_method=Exact())],
    e, 18e9, aT)
add("time elsep Ex", () -> [LatElement(; En0=-2e6*(1 + 1e9*Time()), L=1.0, tracking_method=Exact(),
                                       fringe_at=Fringe.NoEnd)], e, 1e7, aT)
add("time patch", () -> [Patch(dx=1e-3, dx_rot=0.01*(1 + 1e9*Time()))], e, 18e9, aT)
add("time tilt_ref", () -> [SBend(; L=1.0, g=0.2, tilt_ref=0.1 + 1e9*Time())], e, 18e9, aT)
# time.jl:51-61 every function of a TimeDependentParam (Kicker Kn0L = 1e-5*f(c + 1e9*Time()))
tk(x) = [Kicker(L=0.0, Kn0L=1e-5*x)]
for (f, c) in ((sqrt, 0.5), (exp, 0.5), (log, 0.5), (sin, 0.5), (cos, 0.5), (tan, 0.5), (cot, 0.5),
               (sinh, 0.5), (cosh, 0.5), (tanh, 0.5), (coth, 0.5), (asin, 0.5), (acos, 0.5),
               (atan, 0.5), (acot, 0.5), (asinh, 0.5), (acosh, 1.5), (atanh, 0.5), (acoth, 1.5),
               (sinc, 0.5), (csc, 0.5), (csch, 0.5), (acsc, 1.5), (acsch, 0.5), (sec, 0.5),
               (sech, 0.5), (asec, 1.5), (asech, 0.5), (log10, 0.5), (exp, -720.0),
               (exp, -800.0), (exp, 650.0), (sinh, 700.0), (cosh, -700.0),
               (GTPSA.sincu, 0.5), (GTPSA.sinhc, 0.5), (GTPSA.sinhcu, 0.5), (GTPSA.asinc, 0.5),
               (GTPSA.asincu, 0.5), (GTPSA.asinhc, 0.5), (GTPSA.asinhcu, 0.5), (GTPSA.erf, 0.5),
               (GTPSA.erfc, 0.5), (GTPSA.erfcx, 0.5), (GTPSA.erfi, 0.5), (GTPSA.wf, 0.5),
               (GTPSA.unit, 0.5), (GTPSA.rect, 0.5))
  add("tdp $f($c)", () -> tk(f(c + 1e9*Time())), e, 18e9, aT)
end
add("tdp pow", () -> tk((0.5 + 1e9*Time())^1.3), e, 18e9, aT)
add("tdp pow2", () -> tk(1.3^(0.5 + 1e9*Time())), e, 18e9, aT)
add("tdp powtt", () -> tk((0.5 + 1e9*Time())^(0.5 + 1e9*Time())), e, 18e9, aT)
add("tdp literal pow", () -> tk((0.5 + 1e9*Time())^3), e, 18e9, aT)
add("tdp atan2", () -> tk(BeamTracking.atan2(0.5 + 1e9*Time(), -0.7 + 1e9*Time())), e, 18e9, aT)
# trig beyond the limits (absolute time t_ref = 1e-9): Float32 |x| > 2^15, Float64 |x| > 2^32
add("tdp sin big", () -> tk(sin(1e15*Time()) + cos(1e15*Time())), e, 18e9, aT; t_ref=1e-9)
add("tdp sin huge", () -> tk(sin(1e19*Time()) + cos(1e19*Time())), e, 18e9, aT; t_ref=1e-9)

const NS0 = (13, 16, 17, 1003)
k = 0
for (name, els, sp, E, amp, o) in C
  global k += 1
  (occursin(FILT, name) && mod(k - 1, PART[2]) == PART[1] - 1) || continue
  line = try
    l = els()
    l isa Beamline ? l : Beamline(l; species_ref=sp, E_ref=E)
  catch err
    res["$name | build"] = ("ERR", first(sprint(showerror, err), 300))
    println("BUILD ERROR $name: ", res["$name | build"][2])
    continue
  end
  for N in get(o, :Ns, NS0), T in (Float64, Float32), spin in (false, true),
      mode in (:prepared, :plain)
    case(() -> trk(line, T, N, spin, mode; amp, seed=get(o, :seed, 1), t_ref=get(o, :t_ref, 0.0),
                   far=get(o, :far, false), pq=haskey(o, :pq) ? o.pq : line.p_over_q_ref),
         "$name | N=$N $T spin=$spin $mode")
  end
end
serialize(OUT, res)
println("cases ", length(res), " errors ", count(r -> r isa Tuple && r[1] == "ERR", values(res)))
