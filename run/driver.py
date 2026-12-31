import subprocess, sys, time, os
sys.path.insert(0, "."); import test_threads
out = os.environ["RESULTS"]; v = "%d.%d" % sys.version_info[:2]
open("full.py", "w").write(test_threads.CODE)
C = {f"error {i}": (["exit2.py", "sci", "error", "now"], 60) for i in range(6)}; C["none"] = (["exit2.py", "sci", "none", "now"], 60)
C["full a"] = (["full.py"], 240); C["full b"] = (["full.py"], 240)
names = list(C)
for part in (names[:4], names[4:7], names[7:]):
    P = {}; t0 = time.time(); end = {}
    for n in part: P[n] = subprocess.Popen([sys.executable, "-u", *C[n][0]], stdout=open(f"{out}/py{v}_{n.replace(' ', '_')}.txt", "w"), stderr=subprocess.STDOUT)
    while len(end) < len(P) and time.time() - t0 < C[part[0]][1]:
        for n, p in P.items():
            if n not in end and p.poll() is not None: end[n] = time.time() - t0
        time.sleep(0.5)
    for n, p in P.items():
        print("RESULT Python", v, "%-8s" % n, "exit %s after %.0f s" % (p.returncode, end[n]) if n in end else "HANGS", open(f"{out}/py{v}_{n.replace(' ', '_')}.txt", errors="replace").read().strip().splitlines()[-1:], flush=True); p.kill()
