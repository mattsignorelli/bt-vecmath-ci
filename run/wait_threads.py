# The workaround as a script: before Julia's exit hook, wait for the threads that called Julia, are done in Python, but not yet ended in Windows
import atexit, ctypes, threading
import scibmad as sb
sb.Drift(L=1) # (loads Julia, so that its exit hook is registered first and runs last)
_k = ctypes.WinDLL("kernel32"); _k.OpenThread.restype = ctypes.c_void_p
_k.WaitForSingleObject.argtypes = [ctypes.c_void_p, ctypes.c_uint32]; _k.CloseHandle.argtypes = [ctypes.c_void_p]
_threads = []
class _Seen(threading.local): # (__init__ runs once in each thread)
    def __init__(self):
        for x in [x for x in _threads if _k.WaitForSingleObject(x[1], 0) == 0]: _threads.remove(x); _k.CloseHandle(x[1])
        _threads.append((threading.current_thread(), _k.OpenThread(0x00100000, False, threading.get_native_id())))
        self.seen = True
_seen = _Seen(); G = sb._core.G; within = type(G).__getattr__
_lock = sb._core._IN_JULIA
class L: # (every call of Julia passes the lock)
    def __enter__(self): _seen.seen; return _lock.__enter__()
    def __exit__(self, *a): return _lock.__exit__(*a)
sb._core._IN_JULIA = L()
@atexit.register
def _wait():
    for t, h in _threads:
        if not t.is_alive(): _k.WaitForSingleObject(h, 10000)
    print("waited for", len(_threads), "threads", flush=True)
