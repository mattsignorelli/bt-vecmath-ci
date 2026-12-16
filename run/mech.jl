# julia mech.jl <outdir> <case> <F64|F32> <N> <spin> [smf]: deterministic code shape of one cell
# (mcases.jl). One prepared track! compiles the kernels; then every compiled unit reachable from
# the new specializations of BeamTracking's functions (and of the extension's) by :invoke edges
# of the optimized typed IR: typed statements, :invoke callees, statements with have_fma (both
# FMA branches still in the IR), and its native code (code_native, Intel syntax): instructions,
# calls and their targets, zmm/ymm/xmm instructions, FMAs, stack stores/loads (spills),
# divisions, branches. The normalized native code of each unit goes to <outdir>/asm/ for diffs
# between variants. smf: load SIMDMathFunctions first (its Vec methods take precedence over
# VecMath's: main's vector math in the same tree).
const OUT, NAME, TS, N, SPIN = ARGS[1], ARGS[2], ARGS[3], parse(Int, ARGS[4]), ARGS[5] == "true"
length(ARGS) > 5 && ARGS[6] == "smf" && @eval using SIMDMathFunctions
using InteractiveUtils, Printf
include(joinpath(@__DIR__, "mcases.jl"))
const HCF = get(Base.loaded_modules, Base.PkgId(Base.UUID("3e5b6fbb-0976-4d2c-9146-d79de83f2fb0"),
                                                "HostCPUFeatures"), nothing)
hcfinfo() = HCF === nothing ? "" : " HCF pvw64 $(HCF.pick_vector_width(Float64)) fma $(HCF.fma_fast())"
const T = TS == "F32" ? Float32 : Float64
mkpath(joinpath(OUT, "asm"))
const MODS = filter(!isnothing, [BeamTracking, BTBL,
                                 isdefined(BeamTracking, :VecMath) ? BeamTracking.VecMath : nothing])
funs() = [getfield(m, n) for m in MODS for n in names(m; all=true)
          if isdefined(m, n) && getfield(m, n) isa Function]
mis(f) = Set(mi for m in methods(f) for mi in Base.specializations(m) if mi isa Core.MethodInstance)
allmis() = union(Set{Core.MethodInstance}(), (mis(f) for f in funs())...)
before = allmis()
b, ch, b0 = setup(NAME, T, SPIN, N)
reset!(b, b0); track!(b, ch; n_turns=1)
# the kernel side: specializations on particle coordinates, kernel chains or SIMD vectors
# roots: the compiled kernels (__generic_kernel_noramp!/_ramp!, the per-particle-group body that
# launch! calls) and launch! itself; followed into the kernel side only (not Beamlines)
roots = filter(mi -> mi.def isa Method && occursin(r"generic_kernel|launch!", string(mi.def.name)) &&
                     occursin(r"Coords|KernelChain|Vec\{", string(mi.specTypes)),
               setdiff(allmis(), before))
const FOLLOW = (:BeamTracking, :VecMath, :BeamTrackingBeamlinesExt, :SIMD,
                :SIMDMathFunctions, :SLEEFPirates, :VectorizationBase)
follow(mi) = nameof(mi.def.module) in FOLLOW || occursin("Vec{", string(mi.specTypes))

function minst(a)
  mi = a isa Core.MethodInstance ? a : (a isa Core.CodeInstance ? a.def : nothing)
  return mi isa Core.MethodInstance && mi.def isa Method ? mi : nothing
end
function typed(mi)
  try
    return Base.code_typed_by_type(mi.specTypes; optimize=true)[1][1].code
  catch
    return nothing
  end
end
# native code of a MethodInstance whose function is a singleton (else nothing)
function native(mi)
  st = mi.specTypes
  (st isa DataType && Base.issingletontype(st.parameters[1])) || return nothing
  io = IOBuffer()
  try
    code_native(io, st.parameters[1].instance, Tuple{st.parameters[2:end]...};
                debuginfo=:none, syntax=:intel)
  catch
    return nothing
  end
  ls = String[]
  for l in split(String(take!(io)), '\n')
    l = strip(replace(l, r"[#;].*$" => ""))
    (isempty(l) || startswith(l, ".") || endswith(l, ":")) && continue
    push!(ls, replace(l, r"0x[0-9a-f]+" => "ADDR", r"_\d+" => "_N", r"\.LBB\d+_\d+" => "LBB"))
  end
  return ls
end
stk(l) = occursin(r"ptr \[r[sb]p", l)
isstore(l) = stk(l) && occursin(r"^\S+\s+\w+ ptr \[r[sb]p", l)
vecreg(l) = occursin(r"\b[xyz]mm\d", l)
function mix(ls)
  c(p) = count(l -> occursin(p, l), ls)
  (; n=length(ls), calls=c(r"^call"), zmm=c(r"\bzmm\d"), ymm=c(r"\bymm\d"), xmm=c(r"\bxmm\d"),
   fma=c(r"^vf(n)?m(add|sub)"), div=c(r"^v?div"), sqrt=c(r"^v?sqrt"), br=c(r"^j"),
   st=count(isstore, ls), ld=count(l -> stk(l) && !isstore(l) && !startswith(l, "lea"), ls),
   vst=count(l -> isstore(l) && vecreg(l), ls),
   vld=count(l -> stk(l) && !isstore(l) && vecreg(l), ls))
end
# labels and type hashes without gensym numbers (#launch!#415 in one tree is #launch!#417 in another)
label(mi) = replace(string(mi.def.name), r"#\d+" => "#")
nrm(t) = replace(string(t), r"#\d+" => "#")
seen = Set{Core.MethodInstance}(); queue = collect(roots); units = []
while !isempty(queue)
  mi = popfirst!(queue); mi in seen && continue; push!(seen, mi)
  code = typed(mi); code === nothing && continue
  inv = [minst(x.args[1]) for x in code if Meta.isexpr(x, :invoke)]
  inv = filter(!isnothing, inv)
  append!(queue, filter(follow, inv))
  push!(units, (mi, code, inv))
end
println("MECH case $NAME $T N $N spin $SPIN smf $(length(ARGS) > 5 && ARGS[6] == "smf") VecMath ",
        isdefined(BeamTracking, :VecMath), " julia $VERSION cpu $(Sys.CPU_NAME) target ",
        unsafe_string(Base.JLOptions().cpu_target), hcfinfo(), " units $(length(units))")
tot = zeros(Int, 3)
for (mi, code, inv) in sort(units; by=u -> (label(u[1]), nrm(u[1].specTypes)))
  nf = count(x -> occursin("have_fma", string(x)), code)
  ls = native(mi)
  h = string(hash(nrm(mi.specTypes)) % UInt32; base=16, pad=8)
  if ls === nothing
    @printf("UNIT %-34s %s typed %6d invokes %3d have_fma %3d | native -\n", label(mi), h,
            length(code), length(inv), nf)
    continue
  end
  m = mix(ls)
  write(joinpath(OUT, "asm", "$(label(mi))-$h.s"), join(ls, '\n'))
  tot .+= (m.n, m.vst, m.vld)
  @printf("UNIT %-34s %s typed %6d invokes %3d have_fma %3d | native %6d call %3d zmm %5d ymm %5d xmm %5d fma %4d div %3d sqrt %3d br %4d st %4d ld %4d vst %4d vld %4d | %s\n",
          label(mi), h, length(code), length(inv), nf, m.n, m.calls, m.zmm, m.ymm, m.xmm,
          m.fma, m.div, m.sqrt, m.br, m.st, m.ld, m.vst, m.vld,
          join(sort(unique(label.(inv))), ","))
  for c in sort(unique(filter(l -> startswith(l, "call"), ls))); println("  CALL ", c); end
end
println("TOTAL native $(tot[1]) vec stack stores $(tot[2]) vec stack loads $(tot[3])")
