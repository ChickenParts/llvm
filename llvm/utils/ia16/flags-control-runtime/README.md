# IA16 FLAGS control-bit write check

This fixture checks that the raw FLAGS and EFLAGS write APIs can set DF, that
the written DF bit is observed, and that the test clears DF before generated C
continues. The 8086-targeted C probe writes DF and immediately follows it with
a volatile `pushfw; popw; cld` asm statement. The separate non-inlined
`target("arch=i386")` probe does the same through EFLAGS with a memory bridge
and `cld` in the same asm. The C source is compiled at O0, O2, and Oz, and the
runner retains assembly listings so the set-to-clear interval can be reviewed
for compiler-inserted calls or string operations.

Each probe also writes IF=1, captures the readback, and executes CLI inside the
capture asm before C continues. The floppy startup saves both PIC masks,
masks all PIC IRQs for the test, then restores the masks after C returns. NMI
is not masked and is outside this fixture's scope. The test never writes TF.
It records pre-write, observed, and restored control bits and checks the C
return FLAGS and stack/segment state in the assembly harness.

The 32-bit helper is called only after the existing 8086-safe reversible
386-flags preflight succeeds. On an earlier CPU, the fixture returns a
limited-result code after the baseline FLAGS checks without executing the
i386-target helper.

Build the O0/O2/Oz bootable floppies without starting an emulator:

```sh
ruby llvm/utils/ia16/flags-control-runtime/run.rb \
  /mnt/build/llvm/metachicken-llvm \
  /mnt/build/llvm/metachicken-llvm/lib/clang/24/include \
  /mnt/build/llvm/issue242-flags-control-runtime-20261024
```

Root-owned headless QEMU runs can use CPU profiles `486` and `pentium`,
`-display none -serial none -monitor none -no-reboot -boot a -nic none`, the
floppy as `-drive file=runtime.img,format=raw,if=floppy`, and
`-device isa-debug-exit,iobase=0xf4,iosize=0x04`. The guest reports its result
in AL; the expected process status for a full pass is 1. `receipt.json`
records image and input hashes, build optimization, and the no-emulator-run
status.

The O0, O2, and Oz images passed on both QEMU `486` and `pentium` profiles.
Each run exited with status 1 and no signal. The six receipts are under
`/mnt/build/llvm/issue242-flags-20261024/control-{486,pentium}-{O0,O2,Oz}/result.json`;
each records the image hash and full headless QEMU command. These runs qualify
the fixture on those profiles only.

| AL | Meaning |
|---:|---|
| `0x00` | 16-bit FLAGS and guarded 32-bit EFLAGS checks pass |
| `0x11` | 16-bit checks pass; 386 preflight did not pass, so EFLAGS was skipped |
| `0x20`–`0x23` | Baseline FLAGS entry, DF, IF, or restoration check failed |
| `0x25`–`0x27` | Harness stack, segment, or return-control check failed |
| `0x30`–`0x33` | EFLAGS entry, DF, IF, or restoration check failed |

This is a real-mode write-semantics test. It makes no claim about V86 safety,
restricted CPL3 privilege behavior, NMI behavior, or older CPU qualification
until a corresponding guest lane is run.
