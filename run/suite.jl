# julia suite.jl <label> [seconds per benchmark, default 20] [key regex]: SciBmad's benchmark SUITE
# (julia/benchmark/benchmarks.jl of the SciBmad in the environment: fab8be7) in steady state, for
# allocating code: per benchmark one compiling call, ~2 s of calls (heap to steady state), then
# BenchmarkTools samples back to back (evals=1, no gc() before the trial, collections included in
# the times) for the given seconds. Prints min, median, mean, the GC share of the sampled time,
# the collections (pauses, full sweeps) and their time from Base.gc_num, allocations per call.
using SciBmad, BenchmarkTools, Printf, Statistics
const label = ARGS[1]
const SEC = length(ARGS) > 1 ? parse(Float64, ARGS[2]) : 20.0
const RX = Regex(length(ARGS) > 2 ? ARGS[3] : "")
const BT = SciBmad.BeamTracking
println("INFO ", label, " CPU_NAME ", Sys.CPU_NAME, " julia ", VERSION, " threads ",
        Threads.nthreads(), " BT ", pathof(BT), " VecMath ", isdefined(BT, :VecMath))
include(joinpath(dirname(pathof(SciBmad)), "..", "benchmark", "benchmarks.jl"))
for g in sort(collect(keys(SUITE))), k in sort(collect(keys(SUITE[g])))
  occursin(RX, "$g/$k") || continue
  b = SUITE[g][k]
  t1 = @elapsed run(b; samples=1, evals=1, gctrial=false)
  run(b; seconds=2.0, samples=10^6, evals=1, gctrial=false)
  g0 = Base.gc_num(); w0 = time_ns()
  tr = run(b; seconds=SEC, samples=10^6, evals=1, gctrial=false)
  wall = (time_ns() - w0)/1e9; d = Base.GC_Diff(Base.gc_num(), g0)
  @printf("SUITE %s %-34s n %5d  min %.4e  med %.4e  mean %.4e s  gc %.1f%%  pauses %d full %d %s",
          label, "$g/$k", length(tr.times), minimum(tr.times)/1e9, median(tr.times)/1e9,
          mean(tr.times)/1e9, 100*sum(tr.gctimes)/sum(tr.times), d.pause, d.full_sweep, "")
  @printf(" gc_time %.3f s  wall %.1f s  allocs %d  mem %d  first %.1f s\n",
          d.total_time/1e9, wall, tr.allocs, tr.memory, t1)
  flush(stdout)
end
