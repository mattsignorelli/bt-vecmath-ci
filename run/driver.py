import subprocess, sys, time, os, glob
sys.path.insert(0, "."); import test_threads
out = os.environ["RESULTS"]; v = "%s %d.%d" % (sys.platform, *sys.version_info[:2])
D = "import faulthandler; faulthandler.dump_traceback_later(170, exit=False)\n"
open("full.py", "w").write(D + test_threads.CODE); open("reading.py", "w").write(D + test_threads.READING)
cdb = (glob.glob("C:/Program Files*/Windows Kits/10/Debuggers/x64/cdb.exe") + [None])[0]
R = {}; T0 = time.time(); r = 0
while time.time() - T0 < 900: # (rounds of 4, for 15 minutes)
    P = {}; t0 = time.time(); r += 1
    for i in range(4):
        w = "reading" if i == 3 else "full"
        P[w, i] = subprocess.Popen([sys.executable, "-u", w + ".py"], stdout=open(f"{out}/{w}_{r}_{i}.txt", "w"), stderr=subprocess.STDOUT)
    while time.time() - t0 < 200 and any(p.poll() is None for p in P.values()): time.sleep(0.5)
    for (w, i), p in P.items():
        f = f"{out}/{w}_{r}_{i}.txt"; ok = "ok" in open(f, errors="replace").read().split()
        s = ("done" if ok else "NOT DONE") + (", exit %s" % p.returncode if p.poll() is not None else ", HANGS")
        R.setdefault(w, []).append(s)
        if s != "done, exit 0":
            print("ROUND", r, w, s, flush=True)
            if p.poll() is None and cdb: subprocess.run([cdb, "-p", str(p.pid), "-c", "~*k 50; qd"], stdout=open(f[:-4] + "-stack.txt", "w"), stderr=subprocess.STDOUT, stdin=subprocess.DEVNULL, timeout=120)
            print(open(f, errors="replace").read()[-4000:], flush=True)
        p.kill()
for w, x in R.items(): print("RESULT", v, w, {k: x.count(k) for k in sorted(set(x))}, flush=True)
