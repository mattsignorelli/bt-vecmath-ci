# julia tkern.jl <case> <F64|F32> <N> <spin> <n_turns> <mode> [smf]: one cell of mcases.jl, as
# KindProbe's measure (reset!, track! of n_turns).
#   mode "time": compile, then 7 samples of 5 track! calls; prints the minimum and the spread.
#   mode "calib": prints NT, the n_turns of a track! of about 20 ms (from 10 turns, twice).
#   mode an integer R: compile, then R track! calls and nothing else (for instruction counts:
#   the difference of two processes with different R is the cost of the kernel calls). With ENV
#   PERF_CTL=<ctl fifo>:<ack fifo> (perf stat --delay=-1 --control fifo:...), the counters are
#   enabled only around these calls.
#   mode "cg<R>" (under valgrind --tool=callgrind --instr-atstart=no --collect-atstart=no): after
#   the compiling call, instrumentation and collection only around R track! calls (vg.c in ENV
#   LIBVG, function pointers resolved before), then a dump "kernel".
length(ARGS) > 6 && ARGS[7] == "smf" && @eval using SIMDMathFunctions
include(joinpath(@__DIR__, "mcases.jl"))
using Printf, Libdl
const HCF = get(Base.loaded_modules, Base.PkgId(Base.UUID("3e5b6fbb-0976-4d2c-9146-d79de83f2fb0"),
                                                "HostCPUFeatures"), nothing)
hcfinfo() = HCF === nothing ? "" : " HCF pvw64 $(HCF.pick_vector_width(Float64)) fma $(HCF.fma_fast())"
alive(b) = count(==(BeamTracking.STATE_ALIVE), b.coords.state)
println("INFO cpu_target ", unsafe_string(Base.JLOptions().cpu_target), " CPU_NAME ", Sys.CPU_NAME,
        " pkgimages ", Base.JLOptions().use_pkgimages, " julia ", VERSION,
        hcfinfo())
const NAME, T, N, SPIN, NT = ARGS[1], ARGS[2] == "F32" ? Float32 : Float64, parse(Int, ARGS[3]),
                             ARGS[4] == "true", parse(Int, ARGS[5])
b, ch, b0 = setup(NAME, T, SPIN, N)
Random.seed!(1); reset!(b, b0); track!(b, ch; n_turns=NT)
if ARGS[6] == "calib"
  t = minimum(@elapsed(begin reset!(b, b0); track!(b, ch; n_turns=10) end) for _ in 1:2)
  println("NT ", max(1, round(Int, 0.02/(t/10))))
elseif ARGS[6] == "time"
  ts = Float64[]
  for _ in 1:7
    Random.seed!(1); t = time_ns()
    for _ in 1:5; reset!(b, b0); track!(b, ch; n_turns=NT); end
    push!(ts, (time_ns() - t)/5e9)
  end
  @printf("TK %s %s N %d spin %s nt %d: min %.4e s  spread %.2f%%  smf %s alive %d\n", NAME, T, N,
          SPIN, NT, minimum(ts), 100*(sort(ts)[2]/minimum(ts) - 1),
          length(ARGS) > 6 && ARGS[7] == "smf", alive(b))
elseif startswith(ARGS[6], "cg")
  R = parse(Int, ARGS[6][3:end])
  h = Libdl.dlopen(ENV["LIBVG"])
  pon, poff, prun = Libdl.dlsym(h, :vg_on), Libdl.dlsym(h, :vg_off), Libdl.dlsym(h, :vg_running)
  vg = ccall(prun, Cint, ())
  a0 = Base.gc_bytes()
  ccall(pon, Cvoid, ())
  for _ in 1:R; reset!(b, b0); track!(b, ch; n_turns=NT); end
  ccall(poff, Cvoid, ())
  println("TK cg ", NAME, " ", T, " N ", N, " nt ", NT, " R ", R, " valgrind ", vg, " alloc ",
          Base.gc_bytes() - a0, " alive ", alive(b))
  # bitwise hash of the final coordinates (every element, -0 != +0), state and spin
  U = T === Float64 ? UInt64 : UInt32
  h = foldl((h, x) -> hash(reinterpret(U, x), h), b.coords.v; init=UInt(0))
  h = foldl((h, x) -> hash(x, h), b.coords.state; init=h)
  b.coords.q === nothing || (h = hash(b.coords.q, h))  # (no spin in these cells)
  println("HASH ", string(h, base=16))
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
  println("TK count ", NAME, " ", T, " R ", R, " alive ", alive(b))
end
