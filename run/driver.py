import subprocess, sys, time, os, glob
sys.path.insert(0, "."); import test_threads
out = os.environ["RESULTS"]; open("full.py", "w").write(test_threads.CODE); win = sys.platform == "win32"
cdb = (glob.glob("C:/Program Files*/Windows Kits/10/Debuggers/x64/cdb.exe") + [None])[0]
R = {}; T0 = time.time(); r = 0
while time.time() - T0 < 1500: # (rounds of 4, for 25 minutes)
    P = {}; t0 = time.time(); r += 1
    for i in range(4):
        w = str(i % 2) if win else "0"
        P[w, r, i] = subprocess.Popen([sys.executable, "-u", "one.py", w], stdout=open(f"{out}/f{r}_{i}_{w}.txt", "w"), stderr=subprocess.STDOUT)
    while time.time() - t0 < 200 and any(p.poll() is None for p in P.values()): time.sleep(0.5)
    for (w, _, i), p in P.items():
        f = f"{out}/f{r}_{i}_{w}.txt"; ok = "ok" in open(f, errors="replace").read().split()
        s = ("done" if ok else "NOT DONE") + (", exit %s" % p.returncode if p.poll() is not None else ", HANGS")
        R.setdefault(w, []).append(s)
        if p.poll() is None or p.returncode != 0 or not ok:
            print("ROUND", r, "wrapper", w, s, flush=True)
            if p.poll() is None and cdb: subprocess.run([cdb, "-p", str(p.pid), "-c", "~*k 50; qd"], stdout=open(f[:-4] + "-stack.txt", "w"), stderr=subprocess.STDOUT, stdin=subprocess.DEVNULL, timeout=120)
            print(open(f, errors="replace").read()[-5000:], flush=True)
        p.kill()
for w, x in R.items(): print("RESULT", sys.platform, "wrapper", w, {k: x.count(k) for k in sorted(set(x))}, flush=True)
