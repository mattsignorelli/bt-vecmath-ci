#!/bin/bash
HERE=$(cd "$(dirname "$0")" && pwd)
julia "$HERE/esrstate.jl" "$HERE/bw-main1.jls" "$HERE/bw-fix.jls" 2>&1 | tee "$RESULTS/esrstate.txt"
