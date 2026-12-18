# first.jl <f64|f32|twiss|prep> <SciBmad julia dir>: first call in a fresh process
mode = ARGS[1]
t0 = time(); using SciBmad; tl = time() - t0
ring = include(joinpath(ARGS[2], "test/lattices/esr.jl"))
amp = (1e-3, 1e-4, 1e-3, 1e-4, 1e-3, 1e-4)
T = mode == "f32" ? Float32 : Float64
v0 = [T(amp[k]*sin(1.7i + 2.3k^2)) for i in 1:1000, k in 1:6]
function prep1()
  b = SciBmad.BeamTracking.Bunch(v=copy(v0))
  c = SciBmad.BTBL.prepare(b, ring; notify=false)
  SciBmad.BeamTracking.track!(b, c; n_turns=1)
end
f = mode == "twiss" ? () -> twiss(ring) : mode == "prep" ? prep1 :
    () -> track(ring; v0=v0, n_turns=1)
t = @elapsed f()
t2 = @elapsed f()
println("FIRST ", mode, " load ", round(tl, digits=2), " first ", round(t, digits=2), " second ",
        round(t2, digits=3))
