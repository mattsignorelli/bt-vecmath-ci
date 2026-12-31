import subprocess, sys, time, os
sys.path.insert(0, "."); import test_threads
out = os.environ["RESULTS"]; v = "%d.%d" % sys.version_info[:2]; open("full.py", "w").write(test_threads.CODE)
n = 6 if v == "3.12" else 3
J = [(c, w, i) for w in "01" for c in ("error", "pool", "daemon", "daemon-error") for i in range(n)] + [("full", "1", i) for i in range(4)]
R = {}
def batch(js, limit):
    P = {}; t0 = time.time()
    for c, w, i in js: P[c, w, i] = subprocess.Popen([sys.executable, "-u", "case.py", c, w], stdout=open(f"{out}/py{v}_{c}_{w}_{i}.txt", "w"), stderr=subprocess.STDOUT)
    while time.time() - t0 < limit and any(p.poll() is None for p in P.values()): time.sleep(0.5)
    for (c, w, i), p in P.items():
        t = open(f"{out}/py{v}_{c}_{w}_{i}.txt", errors="replace").read()
        r = "HANGS" if p.poll() is None else "exit %s" % p.returncode
        R.setdefault((c, w), []).append(r + ("" if "END OF SCRIPT" in t else " (NOT FINISHED)")); p.kill()
short = [j for j in J if j[0] != "full"]
for i in range(0, len(short), 6): batch(short[i:i+6], 45)
batch([j for j in J if j[0] == "full"], 260)
for (c, w), r in R.items(): print("RESULT Python", v, "%-13s" % c, "with workaround" if w == "1" else "without        ", {x: r.count(x) for x in sorted(set(r))}, flush=True)
