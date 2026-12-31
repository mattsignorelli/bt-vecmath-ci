# one.py <0|1: with the wrapper of wait_threads.py>: the code of test_threads.py, with the Python stacks of all threads if it hangs
import sys, faulthandler; faulthandler.dump_traceback_later(170, exit=False)
if sys.argv[1] == "1": import wait_threads
import scibmad as sb; print("loaded", flush=True)
exec(compile(open("full.py").read(), "full.py", "exec"), {"__name__": "x"})
