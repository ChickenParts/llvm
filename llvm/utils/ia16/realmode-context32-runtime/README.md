# IA16 real-mode context32 runtime fixture

This C-only DOS COM guest exercises a real indirect `CALL FAR` into
`ia16_far_entry32`, then transfers the edited register image to a terminal
real-mode C continuation with `ia16_realmode_context_transfer32`. The guest
checks the incoming register seed, and host GDB checks every output GPR,
segment, CS:IP, SS:SP, and normalized low FLAGS before the landing function's
first instruction executes.

The terminal stack test uses an aligned 42-byte owned scratch area. Its real
mode SS is a paragraph alias of that area and SP is exactly 42, so the 42
writable bytes below SP map to scratch offsets 0 through 41 without wrapping.
The callback stack, terminal scratch, and later DOS recovery stack are separate
regions with guards. The landing C function moves to the recovery stack before
checking guards and returning to DOS through INT 21h/AH=4Ch.

Run with a Clang/LLD installation containing the matching IA16 intrinsic
header, a DOS boot floppy image, Ninja, mtools, GDB, and QEMU. Each output path
must be new:

```sh
ruby llvm/utils/ia16/realmode-context32-runtime/run.rb \
  --opt=O2 TOOLCHAIN DOS_IMAGE NEW_OUTPUT
ruby llvm/utils/ia16/realmode-context32-runtime/run.rb \
  --opt=O2 --negative=ebx TOOLCHAIN DOS_IMAGE NEW_NEGATIVE_OUTPUT
```

`--opt` also accepts `O0` and `Oz`. The debugger seeds distinct upper halves
for the seven GPRs and ESP at the foreign entry instruction; it leaves the
low words, segments, FLAGS, and far-return frame untouched. The negative mode
deliberately gives the oracle an incorrect EBX expectation, verifies that EBX
is the only rejected field, and lets the unmodified guest finish DOS recovery.
The runner records tool and source hashes, disassembly, debugger observations,
the copied disk image, QEMU command, and guest exit status in `receipt.json`.

The runner uses headless QEMU with `-display none`. This qualifies the C entry
and terminal transfer on the QEMU 486 profile; it does not claim physical
hardware or general DPMI host coverage.
