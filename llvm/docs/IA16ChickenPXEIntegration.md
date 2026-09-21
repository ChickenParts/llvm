# ChickenPXE LLVM reconciliation, 2026-09-08

The ChickenPXE baseline `65318a9ef5e8284e7d0db83ea35b85d84d63ec7d` is an
ancestor of canonical ChickenDOS baseline `0e0fa86a2ee5`; there is no missing
implementation from that shared baseline.

The original audited ChickenPXE HEAD was
`af639c54422278d824f046d96d1df0300ae04c08`, with three modified backend files
and two untracked regression tests. During the audit an external session
committed that work as `7b4211ca7d7625e470d5063131dd1915312f8800` (epilogues)
and `51996ddd50b0b6155f345447a0c57d2ddebdc538` (loads/constants/returns).
The combined tracked source diff from af639c to 51996ddd is byte-for-byte
identical to the archived original dirty patch. Both test files also match
the original untracked archive byte-for-byte.

Original patch archive:
`/mnt/build/chickenpxe-llvm-reconciliation-20260908/llvm-pxe/working.patch`

SHA256: `6d00a12985fe6718d5ced4b53ec14d3ac77d3b714e9033cd77275ca1896374ed`

## Integration decisions

- Keep canonical memory-intrinsic lowering: its f2e86b860bc2 early returns
  for 16-bit memset/memcpy are semantically identical to af639c. Retain the
  PXE 216-byte regression as `ia16/mem-intrinsics-no-rep32.ll`.
- Keep canonical constant selection and RET16/RETI16/LRET16/LRETI16 variable
  operands, already covered by f2e86b860bc2 and bdf9a0fff5f5 respectively.
- Import BP-relative fixed-frame restoration from 7b4211ca7d76. The generic
  epilogue adjustment preserves live flags with LEA but SP cannot be a base
  in an 8086 memory operand. LEA from BP preserves flags and places SP below
  the saved registers, which are then popped normally.
- Import the three bool/any-extension load pattern groups from 51996ddd50b0:
  zextloadi16i1, extloadi16i1, and extloadi16i8. Generic patterns selected a
  32-bit MOVZX even for an 8086 result. Use MOVZX16rm8 for 386+ and the
  existing byte-load/zero-high-byte pseudo for pre-386 CPUs.
- Preserve canonical in-progress cleanup-pop widths, port-I/O allocation,
  and far extending-load corrections. They affect separate code blocks.

## Validation

Before integration, `small-constants-bool.ll` failed because boolean emitted
`movzbl (%bx), %eax`; `epilogue-flags.ll` object emission rejected an SP-based
16-bit address (and reported a 386-only instruction). The original PXE tests
are retained alongside the canonical far-load regression.

Post-integration verification:

- `ninja -C /mnt/build/chickendos-toolchain/build-assert clang llc lld -j2`
  completed successfully with assertions enabled.
- Eight lit tests passed: the three retained PXE tests, far-ext-load,
  ia16-minsize-memory, port-io-registers, far-data-stack-arguments, and
  calling-conventions.
- All three retained PXE tests also emitted ELF and OMF objects with
  `-verify-machineinstrs` on 8086 and i386 (12 checks).
- The GNU C23 far-load sentinel fixture passed QEMU with exit status 33.
  It tests positive/negative byte/word extension, an actual 32-bit load,
  nonzero neighboring bytes, and the original `2201:0016` packed-entry case.
  The harness emits existing packed-member/linker warnings; execution passed.

The imported epilogue FileCheck initially required a nonzero displacement;
canonical register allocation legitimately emits `leaw (%bp), %sp`. Its
expectation now allows omitted zero displacement and also requires the
consecutive TEST / LEA / POP BP / JS sequence, verifying flag preservation.
The archived original test remains unchanged in its provenance archive.

Evidence is under
`/mnt/build/chickenpxe-llvm-reconciliation-20260908/compiler-checks/`,
with runtime artifacts under
`/mnt/build/chickendos-c23-xms-20260908/far-load/`.


## Production compile follow-up

Compiling the unchanged ChickenPXE timer and TFTP translation units exposed
additional 8086 instruction selection paths:

- Unsigned word division constructed MOV32r0 to initialize the high half,
  which became `xorl %edx, %edx`. X86ISelDAGToDAG now constructs MOV16ri for
  an IA-16 word division while preserving other target paths.
- X86FlagsCopyLowering introduced SETCCr after ordinary custom insertion,
  bypassing the pre-386 branch expansion. Once its dominator-based analysis
  completes, it now expands these instructions using the existing
  SETCC_IA16 branch/PHI helper and carries EFLAGS live-ins across the split.

Both new IR regressions failed object emission with the original 386 floor
error before the fixes. Both now pass ELF/OMF object emission and machine
verification. Six focused/existing flags and division tests passed, including
flags-copy-lowering.mir, copy-eflags.ll, copy-eflags-liveinlists.mir, and the
IA-16 opaque-eflags-copyfromreg regression.

The exact timer.c and tftp.c production compiler commands, with only output
paths redirected for evidence, both now succeed under `-march=8086`. A GNU
C23 QEMU fixture tests borrow/no-borrow across 16- and 32-bit boundaries and
word division; it exits 33 (pass). Its sources and artifacts are archived in
`/mnt/build/chickenpxe-llvm-reconciliation-20260908/flags-runtime/`.

## History consolidation

After validating the combined implementation, merge the published repair tip
`51996ddd50b0b6155f345447a0c57d2ddebdc538` into the canonical integration branch.
The merge retains the canonical return-definition formatting and memops comments
(the code is equivalent), and the stronger verified epilogue check allowing a
zero BP displacement. No implementation differs from the pre-merge validated
canonical source; the original PXE memops note is additionally retained. This
records actual branch ancestry as well as the patch-equivalence audit.
