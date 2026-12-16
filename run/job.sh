set -eo pipefail
bash ci/mkenv.sh $RUNNER_TEMP/envR trees/bt-r6
julia --project=$RUNNER_TEMP/envR -e 'using BeamTracking, SIMD; println("VecMath: ", isdefined(BeamTracking, :VecMath)); println("have_fma F64: ", Core.Intrinsics.have_fma(Float64)); println(sin(Vec{8,Float64}(ntuple(i->0.1i, 8)))); println(sin(Vec{16,Float32}(ntuple(i->0.1f0i, 16)))); println(Sys.CPU_NAME)' | tee $RESULTS/proof-r6.txt
bash ci/mkenv.sh $RUNNER_TEMP/envM main
julia --project=$RUNNER_TEMP/envM -e 'using BeamTracking; println("SMF loaded: ", any(m -> nameof(m) == :SIMDMathFunctions, values(Base.loaded_modules))); println("VecMath: ", isdefined(BeamTracking, :VecMath))' | tee $RESULTS/proof-main.txt
