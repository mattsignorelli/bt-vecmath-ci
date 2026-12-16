# Runs the body of SciBmad's @compile_workload block inside the module
using SciBmad
src = read(joinpath(pkgdir(SciBmad), "src", "SciBmad.jl"), String)
function findwl(ex)
  ex isa Expr || return nothing
  ex.head == :macrocall && ex.args[1] == Symbol("@compile_workload") && return ex.args[end]
  for a in ex.args; r = findwl(a); r === nothing || return r; end
  nothing
end
body = findwl(Meta.parseall(src))
println("workload statements: ", count(a -> !(a isa LineNumberNode), body.args))
t = @elapsed Core.eval(SciBmad, body)
println("WORKLOAD OK in $t s")
