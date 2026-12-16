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

# name => (line, amplitudes)
const CASES = Pair{String,Any}[
  "drift"              => (bl([D(1.0)]), amp0),
  "fodo weak MK"       => (bl(fodo()), amp0),
  "quad MK strong"     => (bl(sfodo()), amp0),
  "quad MK skew"       => (bl(sfodo(tilt1=0.3)), amp0),
  "quad DK"            => (bl(fodo(tracking_method=DriftKick())), amp0),
  "sext DK"            => (bl([Sextupole(L=0.3, Kn2=5.0), D(0.5)]), amp0),
  "sext MK"            => (bl([Sextupole(L=0.3, Kn2=5.0, tracking_method=MatrixKick()), D(0.5)]), amp0),
  "oct DK"             => (bl([Octupole(L=0.3, Kn3=50.0), D(0.5)]), amp0),
  "oct MK"             => (bl([Octupole(L=0.3, Kn3=50.0, tracking_method=MatrixKick()), D(0.5)]), amp0),
  "multi tilt DK"      => (bl([Multipole(L=0.5, Kn2=2.0, tilt2=0.2, Kn3=20.0, tilt3=0.1), D(0.5)]), amp0),
  "multi tilt MK"      => (bl([Multipole(L=0.5, Kn1=0.3, tilt1=0.1, Kn2=2.0, tilt2=0.2,
                                         tracking_method=MatrixKick()), D(0.5)]), amp0),
  "bend weak BK"       => (bl([SBend(L=5.0, g=0.003), D(1.0)]), amp0),
  "bend BK nofringe"   => (bl([sb(; NE...), D(0.5)]), ampB),
  "bend BK he cylF"    => (bl([sb(e1=0.1, e2=0.1), D(0.5)]), ampB),
  "bend BK he cylT"    => (bl([sb(e1=0.1, e2=0.1, fringe_in=HardEdge(cylindrical_dipole=true),
                                  fringe_out=HardEdge(cylindrical_dipole=true)), D(0.5)]), ampB),
  "bend Exact nofr"    => (bl([sb(; tracking_method=Exact(), NE...), D(0.5)]), ampB),
  "bend Exact he"      => (bl([sb(e1=0.1, e2=0.1, tracking_method=Exact()), D(0.5)]), ampB),
  "bend combined BK"   => (bl([sb(e1=0.1, e2=0.1, Kn1=0.05, Kn2=0.5), D(0.5)]), ampB),
  "bend rad_damping"   => (bl([sb(e1=0.1, e2=0.1, rad_damping=true), D(0.5)]), ampB),
  "fodo rad_damping"   => (bl(fodo(rad_damping=true)), amp0),
  "solenoid SK"        => (bl([Solenoid(L=1.0, Ksol=0.5), D(1.0)]), amp0),
  "solenoid Exact"     => (bl([Solenoid(L=1.0, Ksol=0.5, tracking_method=Exact()), D(1.0)]), amp0),
  "rfcavity SK"        => (bl([RFCavity(L=1.0, voltage=5e6, rf_frequency=5e8; RF...), D(1.0)]), amp7),
  "rfcavity DK"        => (bl([RFCavity(L=1.0, voltage=5e6, rf_frequency=5e8,
                                        tracking_method=DriftKick(); RF...), D(1.0)]), amp7),
  "crab SK"            => (bl([CrabCavity(L=1.0, voltage=1e6, rf_frequency=3.94e8), D(1.0)]), amp7),
  "sagan"              => (bl([RFCavity(L=2.0, voltage=5e6, rf_frequency=1e9, dE_ref=0.0,
                                        tracking_method=SaganCavity(n_cells=3); RF...), D(1.0)]), amp7),
  "elsep strong 10MeV" => (bl([LatElement(L=1.0, En0=2.5e6, tracking_method=Exact()),
                               LatElement(L=2.0, En0=-2.5e6, tracking_method=Exact()),
                               LatElement(L=1.0, En0=2.5e6, tracking_method=Exact())]; E=10e6), amp0),
  "elsep weak"         => (bl([LatElement(L=1.0, En0=1e6, tracking_method=Exact()), D(1.0),
                               LatElement(L=1.0, En0=-1e6, tracking_method=Exact()), D(1.0)]), amp0),
  "align quad"         => (bl(fodo(x_offset=1e-4, y_offset=-1e-4, x_rot=1e-4, y_rot=2e-4,
                                   tilt=0.01)), amp0),
  "align bend"         => (bl([sb(e1=0.1, e2=0.1, x_offset=1e-4, x_rot=1e-4, y_rot=2e-4, tilt=0.01),
                               D(0.5)]), ampB),
  "patch"              => (bl([Patch(dx=1e-4, dy=-1e-4, dx_rot=1e-4, dy_rot=2e-4, dz_rot=1e-3),
                               D(0.5)]), amp0),
  "rk4 field"          => (bl(ifodo((:em_field, rkquad, :em_field_params),
                                    (; tracking_method=RK4(), n_steps=4, em_field_normalized=true))), amp0),
  "implicit potential" => (bl(ifodo((:four_potential, iquad, :four_potential_params),
                                    (; tracking_method=Implicit(), n_steps=4,
                                     four_potential_normalized=true))), amp0),
  "time sin cos exp"   => (bl([Quadrupole(L=0.5, Kn1=0.5*(1 + 0.01*sin(1e9*Time()))), D(1.0),
                               Quadrupole(L=0.5, Kn1=-0.5*(1 + 0.01*cos(1e9*Time()))), D(1.0),
                               Kicker(L=0.0, Kn0L=1e-6*exp(-1e3*Time()), Ks0L=1e-6*sin(6e8*Time()))]),
                           amp0),
]
