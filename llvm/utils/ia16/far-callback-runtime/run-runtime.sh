#!/bin/sh
set -eu

ulimit -c 0
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
cd "$ROOT"

BIN=${IA16_BIN:?set IA16_BIN to the compiler bin directory}
SRC=${IA16_SRC:-$(CDPATH= cd -- "$ROOT/../../../.." && pwd)}
RUNS=${IA16_RUNS:-$ROOT/runs}
QEMU=${QEMU_BIN:-qemu-system-i386}

if [ ! -x "$BIN/clang" ] || [ ! -x "$BIN/llvm-objcopy" ]; then
  echo "execution pending: set IA16_BIN to a built IA-16 compiler bin directory" >&2
  exit 77
fi
if [ ! -f "$SRC/clang/lib/Headers/ia16intrin.h" ]; then
  echo "missing IA16_SRC/clang/lib/Headers/ia16intrin.h: $SRC" >&2
  exit 2
fi

mkdir -p "$RUNS"
nasm -f bin boot.asm -o "$RUNS/boot.bin"
nasm -f elf32 runtime.asm -o "$RUNS/fixture.o"

run_one() {
  opt=$1
  name=$2
  extra=${3-}
  out="$RUNS/$name"
  mkdir -p "$out"

  # Use the source header explicitly so an in-progress parent checkout and its
  # compiler resource directory cannot silently disagree.
  # shellcheck disable=SC2086
  "$BIN/clang" -target ia16-none-elf -march=8086 -mmemory-model=small \
    -std=gnu23 -ffreestanding -fno-stack-protector -fno-asynchronous-unwind-tables \
    -Werror -I "$SRC/clang/lib/Headers" -O"$opt" $extra \
    -c callback.c -o "$out/callback.o" >"$out/compile.log" 2>&1
  "$BIN/clang" -target ia16-none-elf -march=8086 -mmemory-model=small \
    -std=gnu23 -ffreestanding -fno-stack-protector -fno-asynchronous-unwind-tables \
    -Werror -I "$SRC/clang/lib/Headers" -O"$opt" $extra \
    -S callback.c -o "$out/callback.s"

  ld -m elf_i386 -T runtime.ld "$RUNS/fixture.o" "$out/callback.o" \
    -o "$out/runtime.elf"
  "$BIN/llvm-objcopy" -O binary "$out/runtime.elf" "$out/runtime.bin"
  size=$(wc -c <"$out/runtime.bin")
  if [ "$size" -gt 8192 ]; then
    echo "$name: runtime is too large for the boot loader ($size bytes)" >&2
    exit 1
  fi
  python3 - "$RUNS/boot.bin" "$out/runtime.bin" "$out/runtime.img" <<'PY'
from pathlib import Path
import sys

boot, runtime, image = map(Path, sys.argv[1:])
data = boot.read_bytes() + runtime.read_bytes()
if len(data) > 1474560:
    raise SystemExit(f"runtime image is too large: {len(data)} bytes")
image.write_bytes(data.ljust(1474560, b"\0"))
PY

  set +e
  timeout 15 "$QEMU" -display none -monitor none -serial none -no-reboot \
    -boot a -nic none -device isa-debug-exit,iobase=0xf4,iosize=0x04 \
    -drive "file=$out/runtime.img,format=raw,if=floppy" \
    >"$out/qemu.log" 2>&1
  result=$?
  set -e
  echo "$name: qemu_exit=$result (33=pass; 67=register; 69=segment; 71=stack; 73=DF; 75=continuation; 77=data; 99=callback near-DS; 101=callback frame)" \
    | tee "$out/result.txt"
  if [ "$name" != negative ] && [ "$result" -ne 33 ]; then
    exit "$result"
  fi
  if [ "$name" = negative ] && [ "$result" -ne 67 ]; then
    echo "negative control did not trigger the register oracle" >&2
    exit 1
  fi
}

run_one 0 O0
run_one 2 O2
run_one z Oz
run_one 2 negative "-DNEGATIVE_CONTROL"
