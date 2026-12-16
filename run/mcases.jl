# The cells of the native losses (cov/review.md BLOCKING 2), as the KindProbe image (fill1) and
# kindspeed built them: helper definitions copied verbatim from KindProbe/src/kscases.jl (1-37),
# sagan_zeroL from KindProbe/src/cases.jl. Particles and setup as KindProbe.jl (v0, setup, reset!).
using BeamTracking, Beamlines, Random
const BTBL = Base.get_extension(BeamTracking, :BeamTrackingBeamlinesExt)
# Benchmark cases: one per element kind x tracking method x option that reaches (or, for the
# controls, does not reach) vector math. Each case is one cell, tracked for n_turns (one prepared
# track! call). Electrons at 10 GeV (a*gamma = 22.7) unless noted
const e = Species("electron")
const E0 = 10e9
bl(eles; E=E0) = Beamline(eles; species_ref=e, E_ref=E)
D(L) = Drift(L=L)
const NE = (; fringe_at=Fringe.NoEnd)
# Weak FODO (series paths only): f = 4 m, cell 3 m
fodo(; kw...) = [Quadrupole(L=0.5, Kn1=0.5; kw...), D(1.0), Quadrupole(L=0.5, Kn1=-0.5; kw...), D(1.0)]
# Strong MatrixKick quadrupoles: k1 L^2 = 14.5 >= 4 (not the series), the only stable band of
# this cell (cos(phi) cosh(phi) in [-1, 1]); tilt1 makes them skew (ks1 != 0, q = 210 >= 16)
sfodo(; kw...) = [Quadrupole(L=1.0, Kn1=14.5; kw...), D(0.5), Quadrupole(L=1.0, Kn1=-14.5; kw...), D(0.5)]
# Strong bends: step angle g L = 0.2 >= 0.1 (sincos, sin), spin angle a gamma theta = 4.5 >= 2
# (expq's functions); px up to 0.05 (asin)
sb(; kw...) = SBend(L=0.5, g=0.4; kw...)
# Implicit: A_s ~ -K/2 (x^2 - y^2) from cos(k x) and cosh(k y) (sin, cos, sinh, cosh every step)
function iquad(x, y, s, t, p)
  K, k = p
  z = zero(x)
  As = -K/k^2*((1 - cos(k*x)) - (cosh(k*y) - 1))
  return (z, z, z, As), (z, z, z, z, z, z, z, z, z, z, z, z,
                         -K/k*sin(k*x), K/k*sinh(k*y), z, z)
end
# RK4: normalized B of the same quadrupole-like field (sin, sinh every stage)
function rkquad(x, y, s, t, p)
  K, k = p
  z = zero(x)
  return (z, z, z, K/k*sinh(k*y), K/k*sin(k*x), z)
end
ifld(f, K) = NamedTuple{(f[1], f[3])}((f[2], (K, 30.0)))
ifodo(f, kw) = [LatElement(; L=0.5, kw..., ifld(f, 0.5)...), D(1.0),
                LatElement(; L=0.5, kw..., ifld(f, -0.5)...), D(1.0)]
const RF = (; zero_phase=PhaseRef.AboveTransition)
const amp0 = (1e-3, 1e-4, 1e-3, 1e-4, 1e-3, 1e-4)  # realistic (every 5th particle 5x)
const ampB = (1e-3, 1e-2, 1e-5, 1e-6, 1e-3, 1e-4)  # large px for asin (up to 0.05)
const amp7 = (1e-3, 1e-4, 1e-3, 1e-4, 1e-3, 1e-3)
const MCASES = Dict{String,Any}(
  "sagan_zeroL"        => (() -> Branch([Marker(E_ref=10e9, species_ref=Species("electron")),
                                         RFCavity(L=0.0, voltage=2e7, rf_frequency=1e9,
                                                  zero_phase=PhaseRef.AboveTransition, dE_ref=0.0,
                                                  tracking_method=SaganCavity(n_cells=4, L_active=0.0))]).beamlines[2],
                           ntuple(_ -> 1e-3, 6)),
  "drift"              => (() -> bl([D(1.0)]), amp0),
  "quad MK strong"     => (() -> bl(sfodo()), amp0),
  "bend BK he cylF"    => (() -> bl([sb(e1=0.1, e2=0.1), D(0.5)]), ampB),
  "bend Exact he"      => (() -> bl([sb(e1=0.1, e2=0.1, tracking_method=Exact()), D(0.5)]), ampB),
  "implicit potential" => (() -> bl(ifodo((:four_potential, iquad, :four_potential_params),
                                    (; tracking_method=Implicit(), n_steps=4,
                                     four_potential_normalized=true))), amp0),
  "time sin cos exp"   => (() -> bl([Quadrupole(L=0.5, Kn1=0.5*(1 + 0.01*sin(1e9*Time()))), D(1.0),
                               Quadrupole(L=0.5, Kn1=-0.5*(1 + 0.01*cos(1e9*Time()))), D(1.0),
                               Kicker(L=0.0, Kn0L=1e-6*exp(-1e3*Time()), Ks0L=1e-6*sin(6e8*Time()))]),
                           amp0),
)
v0(T, N, amp) = [T(amp[k]*sin(i*(1.3 + 0.37k*sqrt(2)) + 2.3k^2)*(i % 5 == 0 ? 5 : 1))
                 for i in 1:N, k in 1:6]
function setup(name, T, spin, N)
  mk, amp = MCASES[name]
  line = mk()
  b = Bunch(; v=v0(T, N, amp), species=line.species_ref, p_over_q_ref=line.p_over_q_ref, spin)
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
