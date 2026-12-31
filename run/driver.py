import subprocess, sys, time, os, glob
out = os.environ["RESULTS"]; limit = 150; R = os.environ["CI_ROOT"]
env = dict(os.environ)
C = {}
for r in "abc":
    for a in ("jc error now", "jc error sleep5", "jc error join", "jc inner now", "jc none now", "jc error+good now", "jc error+sleep now", "sci error now", "sci error sleep5", "sci error join"): C[a + " " + r] = (a.split(), env)
limit = 60
cdb = (glob.glob("C:/Program Files*/Windows Kits/10/Debuggers/x64/cdb.exe") + [None])[0]; print("cdb:", cdb)
names = list(C); 
for i in range(0, len(names), 5): # five at a time
    P = {}; end = {}; t0 = time.time()
    for n in names[i:i+5]: P[n] = subprocess.Popen([sys.executable, "-u", "exit2.py", *C[n][0]], env=C[n][1], stdout=open(f"{out}/{n.replace(' ', '_')}.txt", "w"), stderr=subprocess.STDOUT)
    while time.time() - t0 < limit and len(end) < len(P):
        for n, p in P.items():
            if n not in end and p.poll() is not None: end[n] = time.time() - t0
        time.sleep(0.5)
    for n, p in P.items():
        last = open(f"{out}/{n.replace(' ', '_')}.txt", errors="replace").read().strip().splitlines()[-4:]
        print("RESULT %-22s" % n, "exit %s after %.0f s" % (p.returncode, end[n]) if n in end else "HANGS", last, flush=True)
        if n in end: continue
        if cdb and n.endswith('a'):
            with open(f"{out}/{n.replace(' ', '_')}-stack.txt", "w") as f:
                try: subprocess.run([cdb, "-p", str(p.pid), "-y", "srv*C:/sym*https://msdl.microsoft.com/download/symbols", "-c", "~*k 40; !locks; qd"], stdout=f, stderr=subprocess.STDOUT, stdin=subprocess.DEVNULL, timeout=150)
                except Exception as e: print("cdb:", repr(e)[:150])
        p.kill()
