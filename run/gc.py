# Julia called from several Python threads, with garbage collections: python gc.py <0|1>
import sys, threading, time, ctypes, platform
from juliacall import Main as jl
jl.seval("f(n) = sum(length(string(i)) for i in 1:n) + length([rand(100) for _ in 1:n])"); expected = int(jl.f(20000))
if sys.argv[1] == "1": ctypes.PYFUNCTYPE(ctypes.c_int8)(int(jl.seval("Int(cglobal(:jl_gc_safe_enter))")))()
wrong = []; done = []
def work():
    for _ in range(100):
        if int(jl.f(20000)) != expected: wrong.append(1)
    done.append(1)
T = [threading.Thread(target=work, daemon=True) for _ in range(4)]; [t.start() for t in T]
end = time.time() + 90
while len(done) < 4 and time.time() < end: time.sleep(0.2)
n = int(jl.seval("Base.gc_num().pause")) if len(done) == 4 else -1
print(platform.system(), platform.machine(), "Python", platform.python_version(), "safe", sys.argv[1], "finished" if len(done) == 4 else "HANGS", "wrong", len(wrong), "collections", n, flush=True)
import os; os._exit(0)
