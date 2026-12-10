# IA16 protected-mode round-trip regression

Run with a completed LLVM toolchain containing Clang, LLD, llvm-objcopy and
llvm-objdump, a bootable DOS floppy image whose shell executes `AUTOEXEC.BAT`,
Ninja, mtools and QEMU:

```sh
ruby llvm/utils/ia16/mode-switch-runtime/run.rb \
  /path/to/toolchain /path/to/freedos.img /path/to/fresh-output
```

The runner builds against this checkout's resource header with Ninja and
copies the supplied disk separately for each lane. It replaces
`AUTOEXEC.BAT` with a command to start the test COM file. It requires a fresh
output directory and records input hashes, lane status, QMP traffic and guest
debug output. Each owned QEMU guest runs with `-display none`, uses QMP stdio
to inject an NMI, and exits through ISA debug-exit. The runner waits without a
deadline and checks its visible process list for the guest disk; independently
verify the host-visible process list when running inside a process namespace.

The C23 COM program sets up 16-bit CODE16/DATA16 descriptors with the same
bases as its real-mode segments, installs a 16-bit NMI interrupt gate, and
keeps IF clear while it switches twice. In protected mode it unmasks NMI,
sets CF and DF, executes HLT, and waits for the QMP-injected NMI. The ordinary
`[[gnu::interrupt]]` handler has no data references, no calls and no
`ia16_loadds`; the runner checks its linked code for IRETW and stack-only
memory references. After IRETW the guest checks that CF, DF and IF match the
interrupted state, clears DF for ordinary C, restores the DOS mode and table
registers, and returns through DOS INT 21h function 30h.

O0, Oz and Oz with LTO must exit with status 1 after one NMI. The negative
lane still runs the same NMI path but deliberately changes the expected mode
switch count and must exit with status 9. NMI masking and QEMU injection are
test-machine policy, not a general preservation contract. This qualifies the
no-data/no-call handler shape on QEMU's 486 model; it does not establish
behavior on physical 386 hardware or in V86 mode.

Each lane also emits LLVM IR and requires the native mode-switch intrinsic
and no inline assembly anywhere in the translation unit.
