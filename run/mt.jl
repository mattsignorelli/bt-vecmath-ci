# julia -t 8 mt.jl <label> <out.jls> [N] [esr turns] [bend turns]: multithreaded prepared track!
# (chunked, use_cpu_multithreading=true) of ESR and of the cell "bend Exact he e05" (cells.jl),
# N particles (default 4003: a remainder for every lane width) Float64 and Float32, n_chunks 1
# (serial), 4, 8; prepare excluded from the time; min of >= 7 samples and >= 2 s; final
# coordinates serialized, and per case whether the chunked results equal the serial ones bitwise.
# cov/fill2/mt.jl with the cells of r7.
using SciBmad, Serialization, Printf
include(joinpath(@__DIR__, "cells.jl"))
const BT = SciBmad.BeamTracking
label, out = ARGS[1:2]
const NP = length(ARGS) > 2 ? parse(Int, ARGS[3]) : 4003
const NTE = length(ARGS) > 3 ? parse(Int, ARGS[4]) : 2
const NTB = length(ARGS) > 4 ? parse(Int, ARGS[5]) : 223
println("INFO ", label, " CPU_NAME ", Sys.CPU_NAME, " julia ", VERSION, " threads ",
        Threads.nthreads(), " BT ", pathof(BT), " VecMath ", isdefined(BT, :VecMath))
res = Dict{String,Any}(); tim = Dict{String,Float64}()
for cn in ("esr", "bend Exact he e05"), T in (Float64, Float32), nch in (1, 4, 8)
  mk, a = MCASES[cn]; line = mk(); nt = cn == "esr" ? NTE : NTB
  go() = begin
    b = Bunch(; v=v0(T, NP, a), species=line.species_ref, p_over_q_ref=line.p_over_q_ref)
    ch = BTBL.prepare(b, line; notify=false)
    t = @elapsed BT.track!(b, ch; n_turns=nt, n_chunks=nch, use_cpu_multithreading=true)
    t, b
  end
  t1 = @elapsed go()
  ts = Float64[]; t0 = time(); local b
  while length(ts) < 7 || (time() - t0 < 2.0 && length(ts) < 100)
    t, b = go(); push!(ts, t)
  end
  k = "$cn $T n_chunks=$nch"
  res[k] = (copy(b.coords.v), copy(b.coords.state)); tim[k] = minimum(ts)
  same = nch == 1 ? "-" : string(isequal(res[k], res["$cn $T n_chunks=1"]))
  @printf("MT %s %-38s nt %d min %.6f s (%3d samples, first %.2f s) alive %d/%d same_as_serial %s\n",
          label, k, nt, minimum(ts), length(ts), t1, count(==(BT.STATE_ALIVE), b.coords.state), NP,
          same)
  flush(stdout)
end
serialize(out, (; res, tim))
