# julia asm.jl <outdir>: aarch64 instruction counts per category of main's methods
# (SIMDMathFunctions' methods of Base's functions, loaded) and of r6's _f(x, Val(true)) (what
# VecMath's Base methods run where the CPU has FMA), per function, Vec{8,Float64}, Vec{4,Float64},
# Vec{16,Float32}, Vec{8,Float32}; the assembly is saved. From round 5's perf/asm.jl (x86)
using SIMDMathFunctions, BeamTracking, SIMD, InteractiveUtils, Printf
const VM = BeamTracking.VecMath
const OUT = ARGS[1]; mkpath(OUT)
const FN = [:sin, :cos, :sincos, :asin, :acos, :atan, :exp, :sinh, :cosh, :tanh, :log]
# m: the mnemonic without an arrangement suffix (Apple syntax `fmla.2d`; GNU `fmla v0.2d, ...`)
function category(m)
  m in ("fmla", "fmls", "fmadd", "fmsub", "fnmadd", "fnmsub") && return "fma"
  m in ("fmul", "fmulx", "fnmul") && return "mul"
  m in ("fadd", "fsub", "faddp", "fabd") && return "add"
  m in ("fdiv", "fsqrt", "frecpe", "frecps", "frsqrte", "frsqrts") && return "div"
  startswith(m, "frint") && return "round"
  (startswith(m, "fcm") || m in ("fcmp", "fccmp", "cmeq", "cmge", "cmgt", "cmhi", "cmhs", "cmle",
                                 "cmlt", "cmtst")) && return "cmp"
  m in ("bsl", "bit", "bif", "fcsel", "csel") && return "blend"
  m in ("and", "ands", "orr", "eor", "bic", "orn", "mvn", "not") && return "logic"
  (startswith(m, "fcvt") || m in ("scvtf", "ucvtf", "sxtl", "uxtl", "xtn", "sshll", "ushll")) && return "cvt"
  m in ("add", "sub", "neg", "abs", "shl", "sshr", "ushr", "sshl", "ushl", "mul") && return "int"
  m in ("ldr", "ldp", "str", "stp", "ld1", "st1", "ldur", "stur", "ldnp", "stnp", "ldr", "ldrb") && return "mem"
  m in ("bl", "blr") && return "call"
  m in ("b", "br", "cbz", "cbnz", "tbz", "tbnz", "ret") && return "jump"
  return "other"
end
const CATS = ["fma", "mul", "add", "div", "round", "cmp", "blend", "logic", "cvt", "int", "mem",
              "call", "jump", "other"]
function counts(f, types, file)
  io = IOBuffer(); code_native(io, f, types; debuginfo=:none); s = String(take!(io))
  write(file, s)
  c = Dict(k => 0 for k in CATS); tot = 0
  for l in split(s, '\n')
    m = match(r"^\s+([a-z][a-z0-9]*)(\.[a-z0-9]+)?\s", l * " ")
    m === nothing && continue
    c[category(m.captures[1])] += 1; tot += 1
  end
  return c, tot
end
println("cpu ", Sys.CPU_NAME, " arch ", Sys.ARCH, " julia ", VERSION)
@printf("%-7s %-7s %-3s %-5s %s total\n", "f", "T", "W", "side", join(rpad.(CATS, 6)))
for (T, W) in ((Float64, 8), (Float64, 4), (Float32, 16), (Float32, 8)), n in FN
  fb = getfield(Base, n)
  println("which $n Vec{$W,$T}: ", which(fb, (Vec{W,T},)).module)
  for (side, f, types) in (("main", fb, (Vec{W,T},)),
                           ("r6", getfield(VM, Symbol(:_, n)), (Vec{W,T}, Val{true})))
    c, tot = counts(f, types, joinpath(OUT, "$n-$T-$W-$side.s"))
    @printf("%-7s %-7s %-3d %-5s %s %d\n", n, T, W, side, join(rpad.(string.(getindex.(Ref(c), CATS)), 6)), tot)
  end
end
