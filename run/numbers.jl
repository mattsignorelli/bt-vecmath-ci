# julia --project=<env> numbers.jl: the numbers behind the new tests (ratios to the expectations,
# in units of the statistical sd sqrt(2/N)), plus Float32 electrons at 100 TeV (MINOR 4)
using BeamTracking, Beamlines, AtomicAndPhysicalConstants, Random, Printf
using BeamTracking: STATE_ALIVE, C_LIGHT
println("BT: ", pathof(BeamTracking))
e = Species("electron"); mc2 = massof(e)
C_q = 55/(24*sqrt(3))*R_ELECTRON*H_BAR*C_LIGHT/mc2
sample_var(x) = (m = sum(x)/length(x); sum(abs2, x .- m)/(length(x) - 1))
N = 40_000; sd = sqrt(2/N); Bn0 = 0.05; L = 2.0; E0 = 1e9
P(E) = sqrt(E^2 - mc2^2)
rep(name, var, ex) = @printf("%-55s var %.6e exp %.6e ratio %.5f (%+.2f sd)\n", name, var, ex,
                             var/ex, (var/ex - 1)/sd)
cases = ((0.0, Float64, SaganCavity(n_cells = 4), e, false),
         (0.0, Float32, SaganCavity(n_cells = 4), e, false),
         (0.0, Float64, SaganCavity(n_cells = 4), e, true),
         (0.0, Float64, SaganCavity(n_cells = 4), Species("positron"), false),
         (0.0, Float64, SaganCavity(n_cells = 0), e, false),
         (0.0, Float64, SaganCavity(n_cells = 4, L_active = 0.0), e, false),
         (2e8, Float64, SaganCavity(n_cells = 4), e, false))
for (V, T, tm, sp, spin) in cases  # V: dE_ref (voltage max(V, 1))
  name = "Sagan V=$V $T $tm $(sp.name) spin=$spin"
  try
    kw = (L = L, voltage = max(V, 1.0), rf_frequency = 1e9, Bn0 = Bn0, rad_fluctuations = true,
          tracking_method = tm)
    sgn = sp == e ? 1 : -1
    q = spin ? repeat(T[1 0 0 0], N) : nothing
    if V == 0
      line = Beamline([RFCavity(; kw...)]; species_ref = e, E_ref = E0)
      b = Bunch(zeros(T, N, 6), q; species = sp, p_over_q_ref = sgn*line.p_over_q_ref)
      Random.seed!(2); track!(b, line)
    else
      br = Branch([Marker(E_ref = E0, species_ref = e), Drift(L = 1.0),
                   RFCavity(; dE_ref = V, kw...), Drift(L = 1.0)])
      b = Bunch(zeros(T, N, 6), q; species = sp, p_over_q_ref = br.beamlines[1].p_over_q_ref)
      track!(b, br.beamlines[1]; notify = false)
      Random.seed!(2); track!(b, br.beamlines[2].line[1]; notify = false)
    end
    ex = sum(k -> (E = E0 + V*(k - 1/2)/4;
                   C_q*(E/mc2)^5*(C_LIGHT*Bn0/P(E))^3*L/4*(P(E)/P(E0 + V))^2), 1:4)
    var = sample_var(Float64.(b.coords.v[:, 6]))
    rep(name, var, ex)
    println("  alive ", count(==(STATE_ALIVE), b.coords.state), "/", N, " mean pz ",
            sum(Float64.(b.coords.v[:, 6]))/N, " max|px| ", maximum(abs.(b.coords.v[:, 2])))
    spin && println("  max |norm(q)-1| ", maximum(abs.(sum(abs2, b.coords.q; dims = 2) .- 1)))
    if V != 0
      old = sum(k -> (E = E0 + V*(k - 1/2)/1000; C_q*(E/mc2)^5*(C_LIGHT*Bn0/P(E))^3*L/1000), 1:1000)
      @printf("  old expectation (no rescaling, 1000 points): ratio %.5f\n", var/old)
    end
  catch err
    println(name, ": ERROR ", sprint(showerror, err)[1:min(end, 300)])
  end
end
function bend(sp, E, T, g, Ln, n; damp = false, fluct = false, seed = 3)
  line = Beamline([SBend(L = Ln, g = g, tracking_method = BendKick(), n_steps = 2,
                         rad_damping = damp, rad_fluctuations = fluct)]; species_ref = sp, E_ref = E)
  b = Bunch(zeros(T, n, 6); species = sp, p_over_q_ref = line.p_over_q_ref)
  Random.seed!(seed); track!(b, line)
  return b
end
for (E, g, Ln) in ((1e9, 0.01, 2.0), (18e9, 0.01, 2.0), (1e14, 1e-11, 1.0), (5e14, 1e-12, 1.0))
  ex = C_q*(E/mc2)^5*g^3*Ln
  for T in (Float64, Float32)
    try
      b = bend(e, E, T, g, Ln, N; fluct = true)
      v6 = Float64.(b.coords.v[:, 6])
      rep("bend e- E=$E g=$g $T", sample_var(v6), ex)
      println("  alive ", count(==(STATE_ALIVE), b.coords.state), " finite ", all(isfinite, v6))
    catch err
      println("bend e- E=$E $T: ERROR ", sprint(showerror, err)[1:min(end, 300)])
    end
  end
end
p = Species("proton")
for E in (1e12, 7.5e12)
  pz = [Float64(bend(p, E, T, 0.01, 2.0, 1; damp = true).coords.v[1, 6]) for T in (Float64, Float32)]
  lar = -2/3*R_PROTON*(E/massof(p))^3*0.01^2*2.0
  @printf("proton damping E=%.2e: F64/Larmor-1 %.3e  F32/F64-1 %.3e\n", E, pz[1]/lar - 1,
          pz[2]/pz[1] - 1)
end
