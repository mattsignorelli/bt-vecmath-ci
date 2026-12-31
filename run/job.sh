#!/bin/bash
# SciBmad PR 249 (public branch python-threads): the thread test many times
git clone -q https://github.com/bmad-sim/SciBmad sci; git -C sci checkout -q f5baadfe7a3981e88ae8fa4dac195f11a232dff8
export SCIBMAD_JULIA="$(julia -e 'print(joinpath(Sys.BINDIR, Base.julia_exename()))')"
for v in 3.13; do
  PY=$(ls -d /c/hostedtoolcache/windows/Python/$v.*/x64/python.exe /opt/hostedtoolcache/Python/$v.*/x64/bin/python 2>/dev/null | tail -1); [ -n "$PY" ] || { echo "no Python $v"; continue; }
  "$PY" --version; "$PY" -m pip install -q -e sci/python 2>&1 | grep -v notice
  export JV="$("$PY" -c 'from importlib.metadata import version; print(version("juliacall"))' | tr -d '\r')"; echo "juliacall $JV"
  if [ ! -d jlenv-$JV ]; then mkdir -p jlenv-$JV; printf '[SciBmad]\nprecompile_workload = false\n' > jlenv-$JV/LocalPreferences.toml
    julia --project=jlenv-$JV -e 'using Pkg; Pkg.add(url="https://github.com/mattsignorelli/DifferentiationInterface.jl", rev="458e3c9f771b6ae5f3e1463928c34665f93fa2a8", subdir="DifferentiationInterface"); Pkg.develop(path="sci/julia"); Pkg.add(name="PythonCall", version=ENV["JV"]); Pkg.precompile()' > $RESULTS/pkg-$JV.txt 2>&1 || tail -5 $RESULTS/pkg-$JV.txt; fi
  export SCIBMAD_PROJECT="$(julia -e 'print(abspath("jlenv-" * ENV["JV"]))')"
  (cd run; "$PY" driver.py)
done
