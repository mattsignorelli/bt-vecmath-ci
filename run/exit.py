# exit.py <jc|sci> <main|thread|threads> <safe 0|1>: a Julia error (or none: "no...") and then the end of the process
import sys, threading, time, ctypes, os
lib, where, safe = sys.argv[1:4]; t0 = time.time()
def say(*a): print("%6.1f" % (time.time() - t0), *a, flush=True)
if lib == "jc":
    from juliacall import Main as jl
    if safe == "1": ctypes.PYFUNCTYPE(ctypes.c_int8)(int(jl.seval("Int(cglobal(:jl_gc_safe_enter))")))()
    bad = lambda: jl.seval('error("x")'); good = lambda: jl.seval("sum(rand(1000))")
else:
    import scibmad as sb
    bad = lambda: sb.Quadrupole(Kx=1); good = lambda: sb.Quadrupole(L=1)
    say(sb.__file__, "has the lock:", hasattr(sb._core, "_IN_JULIA"))
def f():
    if where.startswith("no"): good(); return
    try: bad(); say("NO ERROR")
    except Exception as e: say("caught", type(e).__name__)
good()
if where.endswith("main"): f()
else:
    T = [threading.Thread(target=f) for _ in range(4 if where.endswith("threads") else 1)]; [t.start() for t in T]; [t.join() for t in T]
import atexit; atexit.register(lambda: say("atexit begins")) # (before that of juliacall)
say("END OF SCRIPT")
