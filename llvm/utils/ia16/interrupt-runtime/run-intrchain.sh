#!/bin/sh
set -eu
ulimit -c 0
cd "$(dirname "$0")"
B=${IA16_BIN:?set IA16_BIN to the assertions build bin directory}
mode=${1:-intrchain}
case "$mode" in intrchain|intrchain-control) def= ;; intrchain-local) def=-DPLAIN_LOCAL_POINTER ;; intrchain-opaque) def=-DOPAQUE_SS_POINTER ;; *) exit 2 ;; esac
nasm -f elf32 intrchain.asm -o intrchain-fixture.o
nasm -f bin boot.asm -o boot.bin
for opt in ${IA16_OPTS:-0 2}; do
 out="$mode-O$opt"
 mkdir -p "$out"
 if test "$mode" = intrchain-control; then
  nasm -f elf32 intrchain-control.asm -o "$out/runtime.o"
 else
 "$B/clang" -target ia16-none-elf -march=8086 -std=gnu23 -O"$opt" -ffreestanding -fno-stack-protector -Werror $def -c intrchain.c -o "$out/runtime.o" >"$out/compile.log" 2>&1 || { cat "$out/compile.log"; exit 1; }
 "$B/clang" -target ia16-none-elf -march=8086 -std=gnu23 -O"$opt" -ffreestanding -fno-stack-protector $def -S -emit-llvm intrchain.c -o "$out/runtime.ll"
 "$B/clang" -target ia16-none-elf -march=8086 -std=gnu23 -O"$opt" -ffreestanding -fno-stack-protector $def -S intrchain.c -o "$out/runtime.s"
 fi
 ld -m elf_i386 -T runtime.ld intrchain-fixture.o "$out/runtime.o" -o "$out/runtime.elf"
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
 echo "$out: qemu_exit=$result (33=pass; 69=C segments; 71=stack; 77=C FLAGS/locals; 79=output frame; 81=target inputs; 83=target FLAGS; 124=timeout)" | tee "$out/result.txt"
 test "$result" = 33
done
