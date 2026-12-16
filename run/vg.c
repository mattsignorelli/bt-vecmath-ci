/* Callgrind client requests for tkern.jl's mode cg<R> (gcc -O1 -shared -fPIC) */
#include <valgrind/callgrind.h>
int vg_running(void) { return RUNNING_ON_VALGRIND; }
void vg_on(void) { CALLGRIND_START_INSTRUMENTATION; CALLGRIND_ZERO_STATS; CALLGRIND_TOGGLE_COLLECT; }
void vg_off(void) { CALLGRIND_TOGGLE_COLLECT; CALLGRIND_DUMP_STATS_AT("kernel"); CALLGRIND_STOP_INSTRUMENTATION; }
