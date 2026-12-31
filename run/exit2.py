# exit2.py <jc|sci> <error|inner|none|error+good|error+sleep> <now|sleep5|join>: one worker thread, then the end of the process
import sys, threading, time, ctypes, atexit
lib, what, how = sys.argv[1:4]; t0 = time.time()
def say(*a): print("%6.2f" % (time.time() - t0), *a, flush=True)
if lib == "jc":
    from juliacall import Main as jl
    bad = lambda: jl.seval('error("x")'); good = lambda: jl.seval("sum(rand(1000))")
    inner = lambda: jl.seval('try; error("x"); catch e; sprint(showerror, e, catch_backtrace()); 1; end')
else:
    import scibmad as sb
    bad = lambda: sb.Quadrupole(Kx=1); good = lambda: sb.Quadrupole(L=1)
k = ctypes.windll.kernel32; k.OpenThread.restype = ctypes.c_void_p; k.WaitForSingleObject.argtypes = [ctypes.c_void_p, ctypes.c_uint32]
H = []
def f():
    H.append(k.OpenThread(0x00100000, False, threading.get_native_id())) # SYNCHRONIZE
    if what == "none": good()
    elif what == "inner": inner()
    else:
        try: bad(); say("NO ERROR")
        except Exception as e: say("caught", type(e).__name__)
        if what == "error+good": good()
        if what == "error+sleep": time.sleep(1)
def alive(ms=0): return k.WaitForSingleObject(H[0], ms) == 0x102 # WAIT_TIMEOUT
good(); T = threading.Thread(target=f); T.start(); T.join()
say("after join(): Windows thread alive:", alive())
if how == "sleep5": time.sleep(5); say("5 s later: alive:", alive())
if how == "join": a = alive(20000); say("after waiting for the Windows thread: alive:", a)
atexit.register(lambda: say("atexit begins, alive:", alive()))
say("END OF SCRIPT")
