#!/bin/bash
# Prints the runner's OS, CPU model, core count and the flags avx512f / avx2 / fma.
echo "runner: ${RUNNER_LABEL:-?}  os: $(uname -sm)"
if [ -r /proc/cpuinfo ] && grep -q '^flags' /proc/cpuinfo; then   # Linux x86, Windows (Git Bash)
  echo "model: $(grep -m1 'model name' /proc/cpuinfo | cut -d: -f2- | sed 's/^ //')"
  echo "cores: $(grep -c ^processor /proc/cpuinfo)"
  fl=" $(grep -m1 '^flags' /proc/cpuinfo | cut -d: -f2-) "
elif [ -r /proc/cpuinfo ]; then                                     # Linux aarch64
  m=$(lscpu 2>/dev/null | grep -m1 'Model name' | cut -d: -f2- | sed 's/^ *//')
  echo "model: $m (implementer $(grep -m1 'CPU implementer' /proc/cpuinfo | cut -d: -f2), part $(grep -m1 'CPU part' /proc/cpuinfo | cut -d: -f2))"
  echo "cores: $(nproc)"
  fl=" $(grep -m1 '^Features' /proc/cpuinfo | cut -d: -f2-) "
else                                                                # macOS
  echo "model: $(sysctl -n machdep.cpu.brand_string)"
  echo "cores: $(sysctl -n hw.ncpu)"
  fl=" $(sysctl -n machdep.cpu.features machdep.cpu.leaf7_features 2>/dev/null | tr 'A-Z\n.' 'a-z  ') "
  [ "$(uname -m)" = arm64 ] && fl="$fl fma asimd "                  # Apple silicon: FMA always
fi
for f in avx512f avx2 fma asimd sve; do
  case "$fl" in *" $f "*|*" ${f}1.2 "*) echo "$f: yes";; *) echo "$f: no";; esac
done
