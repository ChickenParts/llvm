# IA16 dispatched far-call runtime test

This C-only DOS fixture checks genuine indirect far calls. It verifies the
register outputs, caller FLAGS and slot guards, four active calls, and CF set
on the rejected fifth call. The default five-argument entry checks the
original overflow behavior: AX and BX are preserved. The
`legacy-overflow-O2.com`, `wide-overflow-O2.com`,
`legacy-overflow-LTO.com`, and `wide-overflow-LTO.com` targets use the
optional sixth byte and verify AX=0, BL=0x80, preserved upper EAX/EBX bits
and the other state, and CF set.

Each profile also installs a real-mode IRQ0 handler, unmasks IRQ0 inside the
outer entry's explicit STI window, and waits for the hardware timer. The IRQ
handler verifies that it interrupted an active outer slot with IF set in the
hardware frame and IF clear live, calls the same entry at depth 2, checks its
stack guard and that depth returns to 1, masks IRQ0 before sending EOI, then
returns. The outer handler checks its guard, snapshot, active depth and
caller-visible FLAGS after the interrupt. The wide profile additionally uses
four separate guarded stacks for recursive full-register far calls and checks
the overflow result including high halves. The dispatch entry still begins
with the Win95-required `EB 03 90 90 90` bytes.

The wide profile adds distinct foreign SS, DS, ES, FS and GS, full GPR
sentinels, word output with the high half preserved, full-width output, and
incoming DF set. Both profiles call at IF=0 and IF=1.

For the recursive full-width check, each nesting level uses a separate static
foreign stack. The supplied SP is 128 bytes above a low guard, leaving 82
bytes beyond the helper's 46-byte bootstrap/snapshot area. A high guard and a
second lower guard detect writes in the wrong direction or beyond the reserved
entry area; no target stack aliases the caller's executable stack or C record.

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

To run one output from a private build directory, pass its directory, target
name, disposable boot floppy, and toolchain directory to `run-qemu.rb`. It
copies the floppy, installs the COM and an AUTOEXEC.BAT, verifies the entry
prefix, boots headless QEMU, and records a receipt beside the private image:

```sh
ruby run-qemu.rb /mnt/build/llvm/issue421-overflow-guest wide-overflow-O2 \
  /mnt/build/llvm/issue404/shared-rollout/legacy-LTO/guest.img \
  /mnt/build/llvm/ia16-himem-qualification
```

The same fixture can be run on strict Bochs i386 by supplying the existing
headless configuration as a template:

```sh
ruby run-bochs.rb /mnt/build/llvm/issue421-overflow-guest wide-overflow-LTO \
  /mnt/build/llvm/issue404/shared-rollout/legacy-LTO/guest.img \
  /mnt/build/llvm/ia16-himem-qualification \
  /mnt/build/llvm/issue404/bochs-wide-LTO/bochsrc
```
