#!/bin/bash
# Run an IA-16 test binary under QEMU and check for expected serial output.
# Usage: ./run-qemu-test.sh <disk-image> <expected-string> [timeout-secs]
set -euo pipefail

IMAGE="$1"
EXPECTED="$2"
TIMEOUT="${3:-10}"
SERIAL_LOG=$(mktemp)
QEMU_PID=""

cleanup() {
    [ -n "$QEMU_PID" ] && kill "$QEMU_PID" 2>/dev/null || true
    rm -f "$SERIAL_LOG"
}
trap cleanup EXIT

qemu-system-i386 \
    -drive "file=$IMAGE,format=raw,if=floppy" \
    -serial "file:$SERIAL_LOG" \
    -display none \
    -no-reboot \
    &
QEMU_PID=$!

for i in $(seq 1 $((TIMEOUT * 10))); do
    if grep -q "$EXPECTED" "$SERIAL_LOG" 2>/dev/null; then
        echo "PASS: found '$EXPECTED' in serial output"
        exit 0
    fi
    sleep 0.1
done

echo "FAIL: did not find '$EXPECTED' in serial output after ${TIMEOUT}s"
echo "Serial log:"
cat "$SERIAL_LOG"
exit 1
