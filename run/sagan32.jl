# Float32 accuracy of the SaganCavity energy kick (pre-existing; pz + (sqrt_rad - Pc)/P0c): pz after
# one pass in Float32 vs Float64 from the same (Float32) inputs, in units of eps(Float32)
using AtomicAndPhysicalConstants, BeamTracking, Beamlines, Random, Printf
e = Species("electron"); E0 = 1e9; N = 2000
cavity(dE; kw...) = Branch([Marker(E_ref = E0, species_ref = e), RFCavity(; dE_ref = dE, kw...)]).beamlines[2].line[1]
Random.seed!(7)
v32 = zeros(Float32, N, 6); v32[:, 5] .= 1f-3 .* randn(Float32, N); v32[:, 6] .= 1f-3 .* randn(Float32, N)
for (dE, V) in ((2e8, 2e8), (5e6, 5e6), (0.0, 1e6), (0.0, 0.0)), nc in (4, 0)
  ele = cavity(dE; L = 2.0, voltage = V, rf_frequency = 1e9, tracking_method = SaganCavity(n_cells = nc))
  out = map((Float64, Float32)) do T
    b = Bunch(T.(v32); species = e, p_over_q_ref = Beamlines.E_to_R(e, E0))
    track!(b, ele; notify = false); Float64.(b.coords.v[:, 6])
  end
  d = abs.(out[2] .- out[1]) ./ eps(Float32)
  @printf("Sagan dE=%.0e V=%.0e n_cells=%d: |pz32-pz64|/eps32 max %.2f rms %.2f\n", dE, V, nc,
          maximum(d), sqrt(sum(abs2, d)/N))
end
# Baseline: a drift of the same length
line = Beamline([Drift(L = 2.0)]; species_ref = e, E_ref = E0)
out = map((Float64, Float32)) do T
  b = Bunch(T.(v32); species = e, p_over_q_ref = line.p_over_q_ref); track!(b, line); Float64.(b.coords.v[:, 6])
end
@printf("Drift: |pz32-pz64|/eps32 max %.2e\n", maximum(abs.(out[2] .- out[1]))/eps(Float32))
