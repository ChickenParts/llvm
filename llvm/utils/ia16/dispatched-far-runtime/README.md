# IA16 dispatched far-call runtime test

This C-only DOS fixture checks genuine indirect far calls. It verifies the
register outputs, caller FLAGS and slot guards, four active calls, and CF set
on the rejected fifth call. The wide profile adds distinct foreign SS, DS,
ES, FS and GS, full GPR sentinels, word output with the high half preserved,
full-width output, and incoming DF set. Both profiles call at IF=0 and IF=1.

Create a `build.ninja` in a separate output directory. Assign `sdk` to the
absolute LLVM toolchain directory and `source` to the absolute directory
containing these sources. Include this directory's `build.ninja`. Run Ninja
from the output directory.

Put a single COM file on a disposable bootable DOS floppy as `ABI.COM` and
run it from `AUTOEXEC.BAT`. Boot the legacy profile on an 8086 or a 286. Boot
the wide profile only on a 386 or newer. Capture `LLVM404_RESULT=A` at debug
port E9h, or a zero result with the 86Box unit tester. With QEMU
`isa-debug-exit` on F4h, guest result zero yields QEMU exit status 1.
Disassemble the linked ELF with `llvm-objdump -d --mattr=+16bit-mode` and
verify `EB 03 90 90 90` at `dispatch`.

Use both the ordinary and LTO binaries. The provider C source is the same
for both CPU profiles. The build sets the capability byte to match the
emulator selected for the run. The test leaves the machine halted after
reporting its result, so stop a guest without a debug-exit device after
collecting the result.
