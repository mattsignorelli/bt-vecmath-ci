#!/bin/bash
# num-native on a host without AVX-512 (AVX2 + FMA natively: main's AVX2 path, the configuration
# of r6's header). ubuntu-latest CPUs vary: on an AVX-512 host the job stops at once (resubmit).
source run/audit/common.sh
grep -qw avx512f /proc/cpuinfo && { log "AVX512-HOST: skipped, resubmit"; exit 0; }
SKIP_D32=1 NUM_CPU= bash run/audit/num.sh
