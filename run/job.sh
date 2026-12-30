#!/bin/bash
# Python threads that call Julia, with garbage collections in Julia (juliacall): without and with one call that marks the main thread as outside of Julia
PY0=$(command -v python3 || command -v python); $PY0 -m pip install -q --break-system-packages uv 2>&1 | tail -1; $PY0 -m uv venv -q --python 3.12 v312 && $PY0 -m uv pip install -q --python v312 pip juliacall; PY=$PWD/v312/bin/python; G=$(find . -name gc.py | head -1); echo "$PY $G"; $PY -m pip install -q juliacall 2>&1 | tail -1
$PY -c "import juliacall; print(juliacall.Main.VERSION)" 2>&1 | tail -1
for t in 1 4; do for s in 1 0; do echo "RESULT threads $t: $(PYTHON_JULIACALL_HANDLE_SIGNALS=yes PYTHON_JULIACALL_THREADS=$t timeout -k 5 150 $PY $G $s 2>&1 | tail -1) (exit ${PIPESTATUS[0]})"; done; done
