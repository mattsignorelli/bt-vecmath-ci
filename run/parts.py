# parts.py <part>: the parts of SciBmad's python/tests/test_threads.py, one per process
import sys, threading, time
import scibmad as sb
part = sys.argv[1]; t0 = time.time()
def say(*a): print("%6.1f" % (time.time() - t0), *a, flush=True)
qf = sb.Quadrupole(Kn1=0.36, L=0.5); qd = sb.Quadrupole(Kn1=-0.35, L=0.5); d = sb.Drift(L=1.0)
bl = sb.Beamline([qf, d, qd, d], species_ref=sb.Species("electron"), E_ref=5e9)
def q1(k):
    with sb.withvalues(qf, Kn1=k): return float(sb.twiss(bl, rf_on=False).q1)
ks = [0.33 + 0.002*i for i in range(10)]; serial = [q1(k) for k in ks]; say("serial tunes done")
results = {}
def work(j):
    out = []
    for i in range(5):
        if part in ("gc", "all"): sb.julia.seval("GC.gc(false)")
        out.append([q1(k) for k in ks])
        if part in ("error", "all"):
            try: sb.twiss(bl, cols=["nonsense"])
            except Exception: pass
        say("thread", j, "round", i)
    results[j] = out
def run(f, args):
    T = [threading.Thread(target=f, args=(a,)) for a in args]; [t.start() for t in T]; [t.join() for t in T]
if part != "opt":
    run(work, range(4)); say("tunes in threads", results == {j: [serial]*5 for j in range(4)})
if part in ("opt", "all"):
    tw = sb.lz_twiss(bl, rf_on=False); goal = q1(0.37); results.clear()
    def optimize(k):
        with sb.withvalues(qf, Kn1=k):
            r = sb.optimize(vary=[sb.Knob(qf, "Kn1")], targets=[tw.q1 == goal], set_knobs=False)
        results[k] = abs(float(r.x[0]) - 0.37) < 1e-9; say("optimized from", k)
    if len(sys.argv) > 2: optimize(0.35)
    run(optimize, (0.34, 0.36, 0.38)); say("optimize in threads", len(results) >= 3 and all(results.values()))
print("FINISHED", flush=True)
