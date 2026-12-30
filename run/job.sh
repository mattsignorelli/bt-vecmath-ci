#!/bin/bash
# As job.sh with Python 3.12 (uv)
G=$PWD/$(find . -name gc.py | head -1); curl -Ls https://astral.sh/uv/install.sh | env UV_INSTALL_DIR=$PWD/uvbin sh >/dev/null 2>&1; export PATH=$PWD/uvbin:$PATH; uv --version
uv venv --python 3.12 $PWD/v312 2>&1 | tail -1; VIRTUAL_ENV=$PWD/v312 uv pip install juliacall 2>&1 | tail -2; PY=$PWD/v312/bin/python
$PY -c "import juliacall; print(juliacall.Main.VERSION)" 2>&1 | tail -1
for t in 1 4; do for s in 1; do echo "RESULT threads $t: $(PYTHON_JULIACALL_HANDLE_SIGNALS=yes PYTHON_JULIACALL_THREADS=$t timeout -k 5 150 $PY $G $s 2>&1 | tail -1)"; done; done
