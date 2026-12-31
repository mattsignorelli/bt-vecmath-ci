# case.py <error|daemon|daemon-error|full|pool> <0|1: with the workaround>
import sys, threading, time
if sys.argv[2] == "1": import wait_threads
import scibmad as sb
what = sys.argv[1]
def bad():
    try: sb.Quadrupole(Kx=1)
    except Exception: pass
if what == "full": exec(open("full.py").read(), {"__name__": "x"})
elif what == "error":
    T = [threading.Thread(target=bad) for _ in range(3)]; [t.start() for t in T]; [t.join() for t in T]
elif what == "pool":
    from concurrent.futures import ThreadPoolExecutor
    with ThreadPoolExecutor(4) as ex: list(ex.map(lambda i: bad(), range(40)))
else:
    bad()
    def loop():
        while True: (bad if what == "daemon-error" else lambda: sb.Quadrupole(L=1))()
    for _ in range(2): threading.Thread(target=loop, daemon=True).start()
    time.sleep(1)
print("END OF SCRIPT", flush=True)
