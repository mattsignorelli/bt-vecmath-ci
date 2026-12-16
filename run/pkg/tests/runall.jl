# julia --project=<env> runall.jl <BeamTracking dir>: its test/runtests.jl, every test file in its
# own @testset inside one outer verbose @testset "all" (one summary row per file, totals in the
# "all" row; an error in one file does not stop the others)
using Test
const BTT = joinpath(ARGS[1], "test")
cd(BTT)
src = read("runtests.jl", String)
const OLD = "foreach(include, TEST_FILES)"
occursin(OLD, src) || error("runtests.jl has no `$OLD`")
src = replace(src, OLD => "@testset verbose = true \"all\" begin for f in TEST_FILES; " *
                          "@testset \"\$f\" begin include(joinpath($(repr(BTT)), f)) end; end end")
include_string(Main, src, joinpath(BTT, "runtests.jl"))
