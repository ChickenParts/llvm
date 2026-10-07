# NeXTSTEP original-source build expansion

## Remaining #82 acceptance work (2026-10-07)

Continue the established external CMake/Ninja overlays, original libc/runtime,
and pinned, output-only adaptations. Independent work covers standalone runtime
linkage, complete syscall assembly contracts, libc/gen linking, larger original
programs, and the original static-libc contract. Original archives and SDK inputs
remain read-only. Compilation, linking and disposable-guest execution are
separate acceptance gates.

The ROM C checkpoint now compiles all seven previously failing RELEASE040 C
objects. Pinned adapters preserve GNU cast-lvalue pointer increments, translate
inline assembler register/mask spelling, and stage the historical spl header with
16-bit status-register results and explicit memory/condition-code barriers.
The combined firmware suite passes 82 tests (387 assertions), including native copy/stride
behavior and actual M68040 status-register object/disassembly checks. The
original ROM libc assembly is integrated, retaining all 245 source instructions
and 11 global definitions. MemoryTest now assembles after the recent M68k MC
work. The four-unit pinned assembly adapter and Ninja staging are integrated. With
hardware FPU features enabled for assembly (C retains its soft-float ABI),
MemoryTest, POTUtils, fpu_utils and locore now assemble with the shared compiler
at 1d5e90a8ed2e. All 34 RELEASE040 source objects compile at O0 and O1. The
integrated integer, FADD/FSUB, OR, MOVES and bitfield batches pass all 437 M68k
MC, Mach-O MC and M68k CodeGen regression tests. No assembly substitutions
are used for these instruction forms.

The actual monitor now links with no undefined symbols at O0 and O1. The link
explicitly consumes the source-built original memcpy object and the compiler's
maintained compiler-rt archive. A pinned output-only adapter moves the five
original interrupt assembly blocks from unused static `intrSetUp` to file scope
and retains their original C callees. The MOVEM/JSR/MOVEM/RTE sequences are
preserved; no replacement handlers or original archive edits are used.
Independent integrated helper validation passes 85 tests with 448 assertions.

The monitor's raw Mach-O file is 166,440 bytes at O0 and 144,176 bytes at O1.
The corrected gate measures PROM-loadable segment allocation, including BSS;
known nonloaded LINKEDIT metadata is reported separately. It retains the
65,536-byte budget and the separate 128 KB physical PROM-image bound. O0
allocates 150,176 bytes; O1 allocates 128,688 bytes. Both remain too large.
The correction and synthetic package probe pass 91 helper tests with 476
assertions. No actual monitor package or ROM boot is accepted.
Native Ruby PROM packaging, S-record and CRC stages pass independent checks on
a synthetic cross-linked fixture. Monitor linking, packaging its actual image,
and boot/device execution remain required before #82 can close. Evidence:
nextstep-bringup/next82-rom-20261006 and next82-rom-package-20261006 under
/mnt/build/llvm.

Standalone boot and diagnostics preserve the historical build number 108 and
append the full maintained-overlay Git revision in generated version sources.
The original archives remain unchanged. A disposable guest at overlay revision
9a72cd6e5c2d loaded boot's version bytes exactly as linked; this accepts identity
and startup only. The ROM's first-stage TFTP load can jump after the loadable
segments arrive, before the file's final ACK, so it does not establish full-file
transfer acceptance.

The maintained firmware profile accepts O0 (default) and O1. Both compile every
recipe unit and link the standalone images. The O1 failure in
[#112](https://github.com/ChickenParts/llvm/issues/112) was an M68k compiler bug:
MOVEA.W sign-extended the unsigned structure offset 51674, corrupting the
Ethernet transmit-buffer pointer. Commit `9a56f351eb9d` restricts short address
immediates to signed 16-bit values. The shared compiler passes all 439 M68k and
Mach-O regression tests. A fresh normal-driver O1 boot reaches the unchanged
Mach2.2 mk108.28 kernel, device initialization, and `root on en0`. This accepts
kernel handoff, not full-file EOF transfer or userspace boot. Frozen evidence:
`guest-runs/next112-o1-fixed-20261007` under `/mnt/build/llvm/nextstep-bringup`.
The original failure capture remains in `guest-runs/next82-o1-handoff-20261007`.