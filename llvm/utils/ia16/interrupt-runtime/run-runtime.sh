#!/bin/sh
set -eu
ulimit -c 0
cd "$(dirname "$0")"
B=${IA16_BIN:?set IA16_BIN to the assertions build bin directory}
mode=${1:-c}
case "$mode" in
 intrchain|intrchain-local|intrchain-opaque|intrchain-control) exec ./run-intrchain.sh "$mode" ;;
 c|control) nasm -f elf32 runtime.asm -o fixture.o ;;
 context|context-control) nasm -DCONTEXT_MODE -f elf32 runtime.asm -o fixture.o ;;
 *) echo 'usage: run-runtime.sh [c|control|context|context-control]' >&2; exit 2 ;;
esac
source=runtime.c
if test "$mode" = context; then source=context.c; fi
nasm -f bin boot.asm -o boot.bin
for opt in ${IA16_OPTS:-0 2}; do
 out="$mode-O$opt"
 mkdir -p "$out"
 if test "$mode" = c || test "$mode" = context; then
  "$B/clang" -target ia16-none-elf -march=8086 -std=gnu23 -O"$opt" -ffreestanding -fno-stack-protector -Werror -c "$source" -o "$out/runtime.o" >"$out/compile.log" 2>&1 || { cat "$out/compile.log"; exit 1; }
  "$B/clang" -target ia16-none-elf -march=8086 -std=gnu23 -O"$opt" -ffreestanding -fno-stack-protector -S "$source" -o "$out/runtime.s"
 else
  nasm -f elf32 "$mode.asm" -o "$out/runtime.o"
 fi
 ld -m elf_i386 -T runtime.ld fixture.o "$out/runtime.o" -o "$out/runtime.elf"
 "$B/llvm-objcopy" -O binary "$out/runtime.elf" "$out/runtime.bin"
 python3 - "$out" <<'PY'
from pathlib import Path
import sys
out = Path(sys.argv[1])
code = (out / 'runtime.bin').read_bytes()
assert len(code) <= 8192, len(code)
(out / 'runtime.img').write_bytes((Path('boot.bin').read_bytes() + code).ljust(1474560, b'\0'))
PY
 set +e
 timeout 15 qemu-system-i386 -display none -monitor none -serial none -no-reboot -boot a -nic none -device isa-debug-exit,iobase=0xf4,iosize=0x04 -drive file="$out/runtime.img",format=raw,if=floppy >"$out/qemu.log" 2>&1
 result=$?
 set -e
 echo "$out: qemu_exit=$result (33=pass; 41=boot; 65=C/frame/DF; 67=register; 69=segment; 71=stack; 73=FLAGS; 124=timeout)" | tee "$out/result.txt"
 test "$result" = 33
done
