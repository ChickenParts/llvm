#!/bin/sh
# Capture contract for asm-observations/*.wdis.txt.
# Usage (host with Watcom root reachable):
#   sh capture.sh watcall-scalar-args.c watcall-scalar
# Produces asm-observations/<name>.wdis.txt with tool identity, command,
# source hash, wdis output, and a notes stub. Fails loudly if tools missing.
set -eu
src="${1:?usage: capture.sh <source.c> <basename>}"
base="${2:?usage: capture.sh <source.c> <basename>}"
out="asm-observations/${base}.wdis.txt"
: "${WATCOM:?WATCOM must point at the Watcom root}"
export INCLUDE="${INCLUDE:-$WATCOM/h}"
export PATH="$WATCOM/binl64:$PATH"
mkdir -p asm-observations
{
  echo "source: $src"
  echo "source-sha256: $(sha256sum "$src" | cut -d' ' -f1)"
  echo "wcc-sha256: $(sha256sum "$(command -v wcc)" | cut -d' ' -f1)"
  echo "wdis-sha256: $(sha256sum "$(command -v wdis)" | cut -d' ' -f1)"
  echo "--- wcc -v ---"
  wcc -v 2>&1 | head -n 20
  echo "--- compile ---"
  echo "wcc -q -0 -ms -s -od -fo=${base}.obj $src"
  wcc -q -0 -ms -s -od -fo="${base}.obj" "$src"
  echo "--- wdis -? ---"
  wdis -? 2>&1 | head -n 5
  echo "--- wdis -s ${base}.obj ---"
  wdis -s "${base}.obj"
  echo "--- notes (fill in register/stack per function) ---"
  echo "function:"
  echo "  entry-registers:"
  echo "  stack-layout:"
  echo "  return-registers:"
  echo "  cleanup (caller/callee):"
} > "$out"
echo "wrote $out"
