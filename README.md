# bt-vecmath-ci

Scratch CI runs for BeamTracking (vector math and other changes) on GitHub-hosted runners. Not a
package. Kept as a standing CI channel: old run branches are pruned, the repository is not deleted.

- `trees/bt-r6/`: BeamTracking (bmad-sim/BeamTracking.jl main 44385db) with the candidate
  `src/utils/vecmath.jl` (VecMath, md5 4a0baefe5142119a9afeb7e42976c933) replacing SIMDMathFunctions.
- `vecmath/`: variants of `vecmath.jl` (r5, r6, fmaonly, pc, pcnoinl, pcfma, noinl, leaf); make a tree
  with one swapped in: `bash ci/variant.sh vecmath/vecmath-pc.jl $RUNNER_TEMP/bt-pc`.
- `ci/mkenv.sh <env> <tree | main | BT sha> [--workload]`: env developing that BeamTracking, Beamlines
  (main e0c758c) and SciBmad (julia/, v0.9.3 fab8be7) from GitHub, test/benchmark deps, precompiled
  (SciBmad workload off by default). Main BeamTracking is cloned at 44385db, not stored here.
- `ci/cpuinfo.sh`: CPU model and avx512f/avx2/fma flags (run first in every job).
- `.github/workflows/run.yml`: a branch `run/<worker>-<n>` holding `run/job.sh` (+ files) and
  `run/matrix.json` (`{"runner": [...], "julia": [...], "timeout": 360}`) runs `run/job.sh` from the
  repository root on each runner x Julia version; everything the job writes to `$RESULTS` is
  uploaded as artifact `results-<runner>-julia-<version>` (also on failure). Depot cache per
  OS/arch/Julia version/branch; saved on the default branch, or with a file `run/save_cache`.
