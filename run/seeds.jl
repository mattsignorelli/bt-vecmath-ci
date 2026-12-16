# julia --project=<env> seeds.jl: the variance tests of the radiation fixes over many seeds (bias
# of the fixed-seed tests), the test seeds themselves, Dual coordinates and Pb82+ damping
using AtomicAndPhysicalConstants, BeamTracking, Beamlines, Random, Printf, ForwardDiff
using BeamTracking: STATE_ALIVE
println("BT: ", pathof(BeamTracking))
e = Species("electron"); mc2 = massof(e)
C_q = 55/(24*sqrt(3))*R_ELECTRON*H_BAR*C_LIGHT/mc2
svar(x) = (m = sum(x)/length(x); sum(abs2, x .- m)/(length(x) - 1))
N = 40_000; P(E) = sqrt(E^2 - mc2^2)
function bend(T, E, seed)
  line = Beamline([SBend(L = 2.0, g = 0.01, tracking_method = BendKick(), n_steps = 2,
                         rad_fluctuations = true)]; species_ref = e, E_ref = E)
  b = Bunch(zeros(T, N, 6); species = e, p_over_q_ref = line.p_over_q_ref)
  Random.seed!(seed); track!(b, line)
  all(==(STATE_ALIVE), b.coords.state) || return NaN
  svar(Float64.(b.coords.v[:, 6]))/(C_q*(E/mc2)^5*0.01^3*2.0)
end
E0 = 1e9; Bn0 = 0.05; L = 2.0
cavity(dE; kw...) = Branch([Marker(E_ref = E0, species_ref = e),
                            RFCavity(; dE_ref = dE, kw...)]).beamlines[2].line[1]
function sagan(T, dE, tm, seed)
  ele = cavity(dE; L = L, voltage = max(dE, 1.0), rf_frequency = 1e9, Bn0 = Bn0,
               rad_fluctuations = true, tracking_method = tm)
  b = Bunch(zeros(T, N, 6); species = e, p_over_q_ref = Beamlines.E_to_R(e, ele.E_ref - ele.dE_ref))
  Random.seed!(seed); track!(b, ele; notify = false)
  all(==(STATE_ALIVE), b.coords.state) || return NaN
  ex = sum(k -> (E = E0 + dE*(k - 1/2)/4;
                 C_q*(E/mc2)^5*(C_LIGHT*Bn0/P(E))^3*L/4*(P(E)/P(E0 + dE))^2), 1:4)
  svar(Float64.(b.coords.v[:, 6]))/ex
end
cases = [("bend F64 1GeV", s -> bend(Float64, 1e9, s), 3), ("bend F32 1GeV", s -> bend(Float32, 1e9, s), 3),
         ("bend F32 18GeV", s -> bend(Float32, 18e9, s), 3),
         ("sagan F64 4c", s -> sagan(Float64, 0.0, SaganCavity(n_cells = 4), s), 2),
         ("sagan F32 4c", s -> sagan(Float32, 0.0, SaganCavity(n_cells = 4), s), 2),
         ("sagan F64 nc0", s -> sagan(Float64, 0.0, SaganCavity(n_cells = 0), s), 2),
         ("sagan F64 acc", s -> sagan(Float64, 2e8, SaganCavity(n_cells = 4), s), 2)]
S = 101:140
sd1 = sqrt(2/(N - 1))
for (name, f, tseed) in cases
  t = f(tseed)
  r = [f(s) for s in S]
  m = sum(r)/length(r); sd = sqrt(svar(r))
  @printf("%-16s test seed %d: %.5f (%+.2f sd) | %d seeds: mean %.5f, z %+.2f, sd %.5f (expect %.5f), max|dev|/sd %.2f\n",
          name, tseed, t, (t - 1)/sd1, length(S), m, (m - 1)/(sd1/sqrt(length(S))), sd, sd1,
          maximum(abs.(r .- 1))/sd1)
end
# Dual coordinates with the fluctuations on: none applied (as TPS), equal to fluctuations off
try
  v0 = [1e-3 1e-4 -1e-3 2e-4 1e-3 1e-4; -2e-3 0 1e-3 -1e-4 0 -2e-4]
  out = map((true, false)) do fl
    ele = cavity(0.0; L = L, voltage = 1e6, rf_frequency = 1e9, Bn0 = Bn0, Kn1 = 0.01,
                 rad_fluctuations = fl, rad_damping = true, tracking_method = SaganCavity(n_cells = 4))
    vd = [ForwardDiff.Dual{Nothing}(v0[i,j], ntuple(k -> Float64(k == j), 6)) for i in 1:2, j in 1:6]
    b = Bunch(vd; species = e, p_over_q_ref = Beamlines.E_to_R(e, E0))
    Random.seed!(1); track!(b, ele; notify = false); copy(b.coords.v)
  end
  println("Dual Sagan fluct on == off: ", isequal(out[1], out[2]), "  finite: ", all(x -> isfinite(ForwardDiff.value(x)), out[1]))
catch err
  println("Dual Sagan: ERROR ", sprint(showerror, err)[1:min(end, 300)])
end
# Pb82+ damping in a bend, Float32 vs Float64 (main: mc2^4 = Inf in Float32, K = 0)
for nm in ("#208Pb+82", "Pb208+82", "208Pb+82")
  sp = try Species(nm) catch; continue end
  for E in (1e13, 5e14)
    pz = map((Float64, Float32)) do T
      line = Beamline([SBend(L = 2.0, g = 0.01, tracking_method = BendKick(), rad_damping = true)];
                      species_ref = sp, E_ref = E)
      b = Bunch(zeros(T, 1, 6); species = sp, p_over_q_ref = line.p_over_q_ref)
      track!(b, line); Float64(b.coords.v[1, 6])
    end
    larmor = -2/3*R_PROTON*massof(Species("proton"))/massof(sp)*chargeof(sp)^2*(E/massof(sp))^3*0.01^2*2.0
    @printf("%s E=%.0e: F64 %.6e, F32 %.6e, F32/F64-1 %.2e, F64/Larmor-1 %.2e\n", nm, E, pz[1], pz[2],
            pz[2]/pz[1] - 1, pz[1]/larmor - 1)
  end
  break
end
# Same seed, Float64 vs Float32: are the normal draws the same (randn(Float32) = Float32(randn()))?
function pzs(T, f)
  b = f(T); Float64.(b.coords.v[:, 6])
end
bendb(T) = (line = Beamline([SBend(L = 2.0, g = 0.01, tracking_method = BendKick(), n_steps = 2,
                rad_fluctuations = true)]; species_ref = e, E_ref = 1e9);
            b = Bunch(zeros(T, N, 6); species = e, p_over_q_ref = line.p_over_q_ref);
            Random.seed!(3); track!(b, line); b)
sagb(T) = (ele = cavity(0.0; L = L, voltage = 1.0, rf_frequency = 1e9, Bn0 = Bn0, rad_fluctuations = true,
                        tracking_method = SaganCavity(n_cells = 4));
           b = Bunch(zeros(T, N, 6); species = e, p_over_q_ref = Beamlines.E_to_R(e, E0));
           Random.seed!(2); track!(b, ele; notify = false); b)
for (nm, f) in (("bend 1GeV seed 3", bendb), ("sagan 4c seed 2", sagb))
  a, c = pzs(Float64, f), pzs(Float32, f)
  ma, mc = sum(a)/N, sum(c)/N
  cor = sum((a .- ma) .* (c .- mc))/sqrt(sum(abs2, a .- ma)*sum(abs2, c .- mc))
  rel = abs.(c .- a) ./ sqrt(svar(a))
  @printf("%s F32 vs F64: cor %.6f, median|dpz|/sd %.2e, max %.2e, var ratio F32/F64 %.6f, mean pz %.3e %.3e\n",
          nm, cor, sort(rel)[N ÷ 2], maximum(rel), svar(c)/svar(a), ma, mc)
  for k in (1, 2, 3, N)
    @printf("  particle %d: F64 % .6e F32 % .6e\n", k, a[k], c[k])
  end
end
