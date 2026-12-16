# julia --project=<env> runnew.jl <BeamTracking dir> <file under test/> [<testset name> ...]
# Runs the header of test/runtests.jl (usings, descriptors, helpers; no test files), the
# non-testset top-level code of the file (e.g. `using Random`), then each top-level @testset of
# the file (only the named ones, if names are given), each on its own so that one failing testset
# does not stop the others. Prints one RESULT line per testset; exit code 1 if any failed.
using Test
btdir, file = ARGS[1], ARGS[2]
names = ARGS[3:end]
testdir = joinpath(btdir, "test")
cd(testdir)
hdr = read(joinpath(testdir, "runtests.jl"), String)
hdr = replace(hdr, "foreach(include, TEST_FILES)" => "nothing")
include_string(Main, hdr, joinpath(testdir, "runtests.jl"))
src = read(joinpath(testdir, file), String)
ex = Meta.parseall(src; filename = joinpath(testdir, file))
istestset(x) = x isa Expr && x.head == :macrocall && x.args[1] == Symbol("@testset")
tsname(x) = something(findfirst(a -> a isa String, x.args) |> i -> isnothing(i) ? nothing : x.args[i], "?")
results = Tuple{String,String}[]
# include() in the file is relative to the file (Base.source_path reads :SOURCE_PATH)
task_local_storage(:SOURCE_PATH, joinpath(testdir, file)) do
for x in ex.args
  if istestset(x)
    nm = tsname(x)
    (isempty(names) || nm in names) || continue
    st = try
      Core.eval(Main, x)
      "PASS"
    catch err
      err isa Test.TestSetException ? "FAIL ($(err.fail) failed, $(err.error) errored)" :
                                      "ERROR " * sprint(showerror, err)[1:min(end, 300)]
    end
    push!(results, (nm, st))
  elseif !(x isa LineNumberNode)
    Core.eval(Main, x)
  end
end
end
for (nm, st) in results
  println("RESULT ", file, " | ", nm, " | ", st)
end
isempty(names) || all(n -> any(r -> r[1] == n, results), names) || println("RESULT missing testsets")
exit(all(r -> r[2] == "PASS", results) ? 0 : 1)
