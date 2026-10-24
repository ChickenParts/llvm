# Protected CPL3 FLAGS restriction check

This fixture boots a 386-or-later protected-mode harness and enters a 16-bit
CPL3 code segment with IOPL=0, IF=0, and VM=0. The ring-3 C probe is compiled
for 8086, checks its privilege and segment state, toggles CF through the
16-bit FLAGS API, then attempts to change IF and IOPL and verifies they remain
clear. It calls a separate non-inlined `arch=i386` function which performs the
same checks through the 32-bit EFLAGS API and verifies VM remains clear. A
DPL3 `int 0x80` returns the probe status through QEMU's `isa-debug-exit`
device; unexpected exceptions use a separate failure code.

The fixture intentionally does not execute `POPF` in V86 mode. This test has
already established protected CPL3, where the control-bit restrictions are
defined and the operation is legal. The test says nothing about whether a
caller can safely probe flags in V86 mode or about CPU availability policy.

Build without launching a guest:

```sh
ruby run.rb /path/to/toolchain /path/to/output \
  --header-root /path/to/clang/lib/Headers
```

The runner creates O0, O2, and Oz Ninja builds, bootable floppy images, linked
ELFs, and assembly listings. It does not run QEMU. For each image, root-owned
validation can use a headless 486-or-later machine with
`-display none -serial none -monitor none -no-reboot -boot a -nic none`, the
floppy as `-drive file=runtime.img,format=raw,if=floppy`, and
`-device isa-debug-exit,iobase=0xf4,iosize=0x04`. A successful probe writes
AL=0 and therefore exits QEMU with status 1. The harness reports its machine
exit status separately from the expected AL value in `results.json`.

Failure returns from the baseline checks are 1–7; failures from the i386
helper are reported as 30–35. An unexpected protected-mode exception writes
AL=0x7f. The guest process code for each value follows
`isa-debug-exit`'s `(AL << 1) | 1` convention.

This is a protected-mode CPL3 acceptance fixture, not an 8086/286/386 runtime
lane. Its bootstrap uses CR0 and a 32-bit TSS, so it requires at least a 386.

## Execution evidence

Root ran these images headlessly under QEMU's `486` and `pentium` CPU profiles.
All six runs returned the expected process status 1 for guest AL=0, with no
signal. The machine-readable receipts, exact QEMU arguments, and guest logs
are under `/mnt/build/llvm/issue242-flags-20261024/cpl3-{486,pentium}-{O0,O2,Oz}-r2/`.
The images used were the O0/O2/Oz builds under
`/mnt/build/llvm/issue242-flags-restricted-runtime-20261024/build/`; their
SHA256 values are recorded in that directory's `results.json` and each run's
`result.json`.

This evidence covers emulated protected CPL3 on those two CPU profiles. It
does not qualify physical processors, 8086/286 execution, V86 behavior, or a
general-purpose privilege-detection policy.
