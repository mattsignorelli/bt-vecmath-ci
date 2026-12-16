# julia tk.jl <cell> <F64|F32> <N> <spin> <n_turns> <mode>: one cell of cells.jl (ENV TK_CELLS:
# another cell file that includes it), set up as KindProbe (reset!, prepared track! of n_turns).
# r6/mech/job3/tkern3.jl without the SIMDMathFunctions and callgrind modes; "time" with @belapsed.
#   "time": compile (one track!), then @belapsed samples=7 evals=1 of one track! (reset! as setup)
#   "calib": prints NT, the n_turns of a track! of about 20 ms (from 10 turns, twice)
#   "alive": the compiling track!, then 2 n_turns more; prints the particles alive after n_turns
#   and after 3 n_turns
#   an integer R: compile, then R track! calls and nothing else. With ENV PERF_CTL=<ctl fifo>:<ack
#   fifo> (perf stat --delay=-1 --control fifo:...) the counters run only around these calls;
#   without it, the difference of two processes with different R is the cost of the calls.
const NAME = ARGS[1]
NAME == "esr" && @eval using SciBmad   # before the cell's include of esr.jl (world age)
include(get(ENV, "TK_CELLS", joinpath(@__DIR__, "cells.jl")))
using Printf, BenchmarkTools
alive(b) = count(==(BeamTracking.STATE_ALIVE), b.coords.state)
println("INFO cpu_target ", unsafe_string(Base.JLOptions().cpu_target), " CPU_NAME ", Sys.CPU_NAME,
        " julia ", VERSION, " threads ", Threads.nthreads(), " BT ", pathof(BeamTracking),
        " VecMath ", isdefined(BeamTracking, :VecMath))
const T, N, SPIN, NT = ARGS[2] == "F32" ? Float32 : Float64, parse(Int, ARGS[3]), ARGS[4] == "true",
                       parse(Int, ARGS[5])
b, ch, b0 = setup(NAME, T, SPIN, N)
Random.seed!(1); reset!(b, b0); track!(b, ch; n_turns=NT)
if ARGS[6] == "calib"
  t = minimum(@elapsed(begin reset!(b, b0); track!(b, ch; n_turns=10) end) for _ in 1:2)
  println("NT ", max(1, round(Int, 0.02/(t/10))))
elseif ARGS[6] == "alive"
  a1 = alive(b); track!(b, ch; n_turns=2NT)
  @printf("ALIVE %s %s N %d spin %s nt %d: alive %d of %d, after 3 nt %d\n", NAME, T, N, SPIN, NT,
          a1, N, alive(b))
elseif ARGS[6] == "time"
  Random.seed!(1)
  t = @belapsed track!($b, $ch; n_turns=$NT) setup=(reset!($b, $b0)) samples=7 evals=1 seconds=1e4
  @printf("TK %s %s N %d spin %s nt %d: min %.4e s  alive %d\n", NAME, T, N, SPIN, NT, t, alive(b))
else
  R = parse(Int, ARGS[6])
  ctl = get(ENV, "PERF_CTL", "")
  if !isempty(ctl)
    cf, af = split(ctl, ":")
    c, a = open(cf, "w"), open(af, "r")
    perfcmd(s) = (write(c, s, "\n"); flush(c); readline(a))
  end
  isempty(ctl) || perfcmd("enable")
  for _ in 1:R; reset!(b, b0); track!(b, ch; n_turns=NT); end
  isempty(ctl) || perfcmd("disable")
  println("TK count ", NAME, " ", T, " N ", N, " nt ", NT, " R ", R, " alive ", alive(b))
end
