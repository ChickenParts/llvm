# IA16 protected-mode round-trip regression

Run with a completed LLVM toolchain containing Clang and LLD, a bootable
FreeDOS 1.4 floppy image, Ninja, mtools and QEMU:

```sh
ruby llvm/utils/ia16/mode-switch-runtime/run.rb \
  /path/to/toolchain /path/to/freedos.img /path/to/fresh-output
```

The runner builds against this checkout's resource header with Ninja and
copies the supplied disk separately for each run. It requires a fresh output
directory and records the input image hash before and after the run, the
header and probe hashes, guest PID, command and status. Each owned QEMU guest
runs with `-display none` and exits through ISA debug-exit. The runner waits
without a deadline and checks its visible process list for the guest disk;
independently verify the host-visible process list when running inside a
process namespace.

The C23 COM program sets up 16-bit descriptors with the same bases as its
real-mode segments, masks NMI on the disposable QEMU machine and keeps IF
clear while it switches twice. It checks the protected-mode continuation and
CR0.PE, restores and compares GDTR, IDTR, CS, DS, ES, SS, SP and IF, then uses
DOS INT 21h function 30h. O0 and Oz positive lanes must exit with status 1;
the negative lane changes the expected visit count and must exit with status
9. The NMI port handling is test-machine policy, not a general preservation
contract. The test uses a tiny-model COM program and QEMU's 486 CPU; it does
not establish behavior on physical 386 hardware or in V86 mode.

Each lane also emits LLVM IR and requires the native mode-switch intrinsic
and no inline assembly anywhere in the translation unit.
