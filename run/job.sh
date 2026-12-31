#!/bin/bash
# Which processes hang at their end after a Julia error (SciBmad PR 249, public branches)
set -e

PY=$(ls -d /c/hostedtoolcache/windows/Python/3.12.*/x64/python.exe /opt/hostedtoolcache/Python/3.12.*/x64/bin/python 2>/dev/null | tail -1); echo "$PY"; "$PY" --version
git clone -q https://github.com/bmad-sim/SciBmad sci_old; git -C sci_old checkout -q 44c337c66a8b729a589b2132d062bbed05b50abc
git clone -q https://github.com/bmad-sim/SciBmad sci; git -C sci checkout -q 999d80664dcfb85133bbc037b32f5576c8184271
"$PY" -m pip install -q -e sci/python
export PATH="$(dirname "$PY")/Scripts:$(dirname "$PY"):$PATH"
mkdir -p jlenv; printf '[SciBmad]\nprecompile_workload = false\n' > jlenv/LocalPreferences.toml
export JV="$("$PY" -c 'from importlib.metadata import version; print(version("juliacall"))' | tr -d '\r')"
julia --project=jlenv -e 'using Pkg; Pkg.add(url="https://github.com/mattsignorelli/DifferentiationInterface.jl", rev="458e3c9f771b6ae5f3e1463928c34665f93fa2a8", subdir="DifferentiationInterface")' > $RESULTS/pkg.txt 2>&1
julia --project=jlenv -e 'using Pkg; Pkg.develop(path="sci/julia"); Pkg.add(name="PythonCall", version=ENV["JV"]); Pkg.precompile()' >> $RESULTS/pkg.txt 2>&1
export SCIBMAD_JULIA="$(julia -e 'print(joinpath(Sys.BINDIR, Base.julia_exename()))')" SCIBMAD_PROJECT="$(julia -e 'print(abspath("jlenv"))')"
cd run; "$PY" driver.py
