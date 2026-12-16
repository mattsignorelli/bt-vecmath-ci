# Single elements (one pass per track!; kinds and options not in kscases.jl, the kindspeed
# worker's cells, copied unchanged), with the kernel paths of the vector
# math inventory each reaches (comments: kernel file and line of r5). E in eV, amp per coordinate.
# (branch: the elements' Beamline in a Branch after a Marker with the reference, as SaganCavity
# needs for dE_ref)
mk(name, elements; species="electron", E=10e9, amp=ntuple(_ -> 1e-3, 6), t_ref=0.0,
   branch=false) =
  (; name, line=() -> branch ?
     Branch([Marker(E_ref=E, species_ref=Species(species)); elements()]).beamlines[2] :
     Beamline(elements(); species_ref=Species(species), E_ref=E), amp, t_ref, multi=false)
const ampI = (1e-4, 1e-5, 1e-5, 1e-6, 1e-3, 1e-4)
const ampT = (1e-3, 1e-4, 1e-3, 1e-4, 1e-2, 1e-4)
const CASES = [
  # exact bend, small angle (series paths), bend_kick.jl:151-235, 265-269
  mk("bend_exact_small", () -> [SBend(L=2.0, g=0.01, tracking_method=Exact())]),
  # exact bend, angle 0.2 (sincos/sin functions; asin/atan2 series for these particles)
  mk("bend_exact_large", () -> [SBend(L=2.0, g=0.1, tracking_method=Exact())]),
  # exact bend with |px/pt| >= 0.05 lanes: asin(Vec), atan2 function
  mk("bend_exact_bigpx", () -> [SBend(L=2.0, g=0.1, tracking_method=Exact())];
    amp=(1e-3, 2e-2, 1e-3, 1e-3, 1e-3, 1e-3)),
  # BendKick with multipoles: bkb_multipole!, rotate_spin! (bend_kick.jl:45,70)
  mk("bend_bendkick_mult", () -> [SBend(L=2.0, g=0.1, Kn1=0.05, Kn2=0.5,
                                       tracking_method=BendKick())]),
  # face angles, HardEdge fringe: exact_wedge! atan, polar_Y!, edge_spin! (fringe.jl:263-530)
  mk("bend_faces", () -> [SBend(L=2.0, g=0.05, e1=0.03, e2=0.02, fringe_in=HardEdge(),
                               fringe_out=HardEdge(), tracking_method=Exact())]),
  # straight dipole, Exact (exact_bend!, exact_bl.jl:121)
  mk("dipole_straight", () -> [LatElement(L=1.0, Kn0=0.01, tracking_method=Exact(),
                                         fringe_at=Fringe.NoEnd)]),
  # straight skew dipole, BendKick (bendkick_bl.jl:61)
  mk("dipole_skew_bk", () -> [LatElement(L=1.0, Kn0=0.01, Ks0=0.005, tracking_method=BendKick(),
                                        fringe_at=Fringe.NoEnd)]),
  # SolenoidKick with a quadrupole: sks_multipole! (solenoid_kick.jl:34,48)
  mk("sol_kick_mult", () -> [Solenoid(L=1.0, Ksol=0.5, Kn1=0.1, tracking_method=SolenoidKick())]),
  # MatrixKick upright quadrupole, series (arg 0.5) and functions (arg 5) (quadrupole_kick.jl:100)
  mk("quad_mk", () -> [Quadrupole(L=1.0, Kn1=0.5, tracking_method=MatrixKick())]),
  mk("quad_mk_strong", () -> [Quadrupole(L=1.0, Kn1=5.0, tracking_method=MatrixKick())]),
  # MatrixKick skew, series (q 0.29) and functions (q 101) (quadrupole_kick.jl:132,206)
  mk("quad_mk_skew", () -> [Quadrupole(L=1.0, Kn1=0.5, Ks1=0.2, tracking_method=MatrixKick())]),
  # MatrixKick with a sextupole: mkm_quadrupole! rotate_spin! (quadrupole_kick.jl:35,66)
  mk("quad_mk_mult", () -> [Quadrupole(L=1.0, Kn1=0.5, Kn2=1.0, tracking_method=MatrixKick())]),
  # thin multipole, Exact L=0 (thin.jl)
  mk("thin_mult", () -> [LatElement(L=0.0, Kn1L=1.0, tilt1=pi, Kn5L=100.0,
                                   tracking_method=Exact())]),
  # RF cavity DriftKick and SolenoidKick: cavity_kick! sincos, spin (rfcavity_kick.jl:126-201)
  mk("rf_sk_sol", () -> [RFCavity(L=0.5, Ksol=0.3, voltage=1e6, rf_frequency=5e8,
                                 zero_phase=PhaseRef.AboveTransition,
                                 tracking_method=SolenoidKick(order=4))]),
  # SaganCavity thick (kick cos, fringe sincos) and zero length (sagan_cavity.jl:217-313)
  mk("sagan_thick", () -> [RFCavity(L=2.0, voltage=2e7, rf_frequency=1e9,
                                   zero_phase=PhaseRef.AboveTransition, dE_ref=0.0,
                                   tracking_method=SaganCavity(n_cells=2))]; branch=true),
  mk("sagan_zeroL", () -> [RFCavity(L=0.0, voltage=2e7, rf_frequency=1e9,
                                   zero_phase=PhaseRef.AboveTransition, dE_ref=0.0,
                                   tracking_method=SaganCavity(n_cells=4, L_active=0.0))];
    branch=true),
  # electrostatic separator Exact: sinh, log1p/atan with spin (elsep.jl); HardEdge electric_edge!
  mk("elsep", () -> [LatElement(En0=-1e6, L=1.0, tracking_method=Exact(),
                               fringe_at=Fringe.NoEnd)]),
  mk("elsep_edge", () -> [LatElement(En0=-1e6, L=1.0, tracking_method=Exact(),
                                    fringe_in=HardEdge(), fringe_out=HardEdge())]),
  # stochastic radiation: sincos + randn (radiation.jl:223)
  mk("rad_bend_bk", () -> [SBend(g=0.01, L=2.0, tracking_method=BendKick(order=4), n_steps=2,
                                rad_damping=true, rad_fluctuations=true)]; E=18e9, amp=ampT),
  mk("rad_quad_dk", () -> [Quadrupole(L=0.5, Kn1=0.3, tracking_method=DriftKick(),
                                     rad_damping=true, rad_fluctuations=true)]; E=18e9, amp=ampT),
  # IBS: exp of arguments <= 0 (ibs_kick.jl:73)
  mk("ibs_gauss", () -> [Drift(L=2.0, tracking_method=DriftKick(), ibs_model=IBSModel.Gaussian)];
    E=18e9, amp=ampI),
  mk("ibs_damp", () -> [Drift(L=2.0, tracking_method=DriftKick(),
                             ibs_model=IBSModel.GaussianDampingOnly)]; E=100e6, amp=ampI),
  # Time(): kickers (sin, exp of Vec), a time dependent tilt, a time dependent g_ref (time.jl)
  mk("time_kick", () -> [HKicker(L=0.1, Kn0L=1e-4*sin(6e8*Time())),
                        Kicker(L=0.0, Kn0L=1e-4*exp(-1e8*Time()), Ks0L=1e-4*sin(2*Time())),
                        Quadrupole(L=0.5, Kn1=0.3, tilt=0.1*cos(1e8*Time()))];
    amp=ampT, t_ref=1e-9),
  mk("time_gref", () -> [SBend(L=1.0, g_ref=0.05*(1 + Time()), Kn0=0.051,
                              tracking_method=BendKick())]; amp=ampT, t_ref=1e-9),
  # BatchParam bend: Vec bend constants (bend_kick.jl:89-99)
  mk("batch_bend", () -> [SBend(L=1.0, g=BatchParam([0.01, 0.02, 0.015, 0.012]),
                               tracking_method=Exact())]),
]
