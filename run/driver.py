import subprocess, sys, time, os
out = os.environ["RESULTS"]; limit = 300
cases = {"tunes": ["tunes"], "gc": ["gc"], "error": ["error"], "opt": ["opt"], "all": ["all"]}
P = {n: subprocess.Popen([sys.executable, "-u", "parts.py", *a], stdout=open(f"{out}/{n}.txt", "w"), stderr=subprocess.STDOUT) for n, a in cases.items()}
t0 = time.time(); end = {}
while time.time() - t0 < limit and len(end) < len(P):
    for n, p in P.items():
        if n not in end and p.poll() is not None: end[n] = time.time() - t0
    time.sleep(1)
for n, p in P.items():
    if n in end: print("RESULT", n, "exit", p.returncode, "after %.0f s" % end[n], flush=True); continue
    print("RESULT", n, "STILL RUNNING after", limit, "s", flush=True)
    for i in (1, 2):
        with open(f"{out}/{n}-stack{i}.txt", "w") as f:
            try: subprocess.run([sys.executable, "-m", "pyspy_run", str(p.pid)] if False else ["py-spy", "dump", "--native", "--pid", str(p.pid)], stdout=f, stderr=subprocess.STDOUT, timeout=90)
            except Exception as e: print("py-spy:", repr(e)[:200], flush=True)
        time.sleep(3)
    p.kill()
for n in cases: print("-----", n); print("".join(open(f"{out}/{n}.txt", errors="replace").readlines()[-12:]), flush=True)
