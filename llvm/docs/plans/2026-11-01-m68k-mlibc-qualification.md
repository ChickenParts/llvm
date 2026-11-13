# M68k mlibc compiler and static-link qualification

Tracker: #282. Contributor checkpoint: 11c82b30fb38, rebased for integration
without modifying its branch. This is compile/static-link acceptance, not a
guest-runtime, shared-object, or complete M68k platform acceptance claim.

## Root causes and fixes

- A truncated arithmetic test created a target operation with one result even
  though its contract produces a value and CCR. EmitTest now constructs both
  results and returns the flag result directly.
- The generic select-of-binops DAG fold admitted three-operand ADDE and dropped
  its incoming carry. It now requires two operands for each candidate while
  preserving all result types and the selected result number.
- On 68020 and later, PC-relative calls and LEAs may relax to index-suppressed
  full 32-bit displacement forms. Feature detection also covers later CPUs.
  Old CPUs retain a diagnosed 16-bit range limit rather than illegal encodings.
- The reported static libcall mismatch depended on actual math-library commands
  appending fPIC after fno-pic. Direct large/static libcalls already used absolute
  R_68K_32 on the baseline. The reduced static/PIC cases are retained as tests.
- LLD implements static LE, IE, GD and LD TLS paths with the M68k TP/DTP biases.
  IE/GD/LDM addends select the same GOT entries as zero addends, matching GNU ld;
  LE/LDO retain object addends and signed range checks.

Independent review caught the initial GOT addend error and weak selection-test
checks. The revised tests cover positive and oversized GOT addends, retained LDO
addends and LDO16 overflow, flag-dependent branch results, carry chains, and
selected division arguments. Re-review independently passed the two revised
codegen tests and four focused TLS tests. The generic DAG change also passed
focused existing X86 and ARM select regressions. MC tests cover 68020/30/40/60
and the old-CPU range boundary.

## Consumer evidence

The private component-linked validation compiler uses read-only shared-build
archives plus rebuilt replacement LLVM objects. It is not a clean whole-branch
build. Its source, link recipe and results are preserved in the issue282
validation artifacts; no shared source or compiler was modified for experiments.

All 468 members of the original mlibc static archive compiled in their recorded
order with recorded commands followed by O2. The two workaround translation
units use byte-identical pre-workaround strings.cpp and time.cpp, so optimization
off pragmas in newer consumer sources do not manufacture the result. The
original stdio.cpp also compiles under the actual large/PIC profile.

The existing ChickenOS hello source links with this archive, its original CRT
and m68040 soft-float libgcc using both the patched private LLD and GNU ld. A
compiler-generated GD/IE/LD fixture likewise links with the actual mlibc
__tls_get_addr. GNU ld comparisons agree on TLS ABI values and effective GOT
addresses; they need not use identical valid GOT layouts.

## Remaining gates

M68000/010 long PIC references remain restricted to their supported word range.
M68k ELF shared objects and PIE remain explicitly rejected by LLD; dynamic TLS
and loader behavior are unqualified. The consumer executables have not been run
in a guest. Keep #282 open for these remaining platform/runtime gates. Do not
describe the static qualification as full dynamic-linking support.

## Related Objective-C driver checkpoint

#283's separate fix consumes both existing related-result inference options with
normal last-option-wins behavior, preserving ordinary and rewriter defaults.
Independent review found no remaining issue; root reran both focused driver/
semantic lit tests. With the ordinary driver spelling, unchanged AppKit Button
and Cursor compile to byte-identical objects compared with the earlier explicit
frontend-option profile. Their warning output remains visible.

The shared 52db compiler is held unchanged while the approved legacy Objective-C
mode is built privately. A coordinated canonical Ninja update and final combined
regressions are required before calling these fixes deployed to shared users.

## 2026-11-12 older-CPU follow-up

The earlier remaining-gates paragraph records the November 1 state. Subsequent
ELF shared/PIE and TLS work is integrated, and the private issue282 branch adds
full-width GOT-base, call and TLS references for M68000/M68010 large PIC. A
synthetic M68000-code shared-library and PIE fixture exercised GD, LD and IE
TLS reads and writes and calls on a 68040 ChickenOS guest, after an unchanged
Toybox baseline. This validates those fixture paths through the guest loader;
it is neither a real 68000 execution nor qualification of a rebuilt consumer.
Receipts and inputs are under `/mnt/build/llvm/issue282-oldcpu-runtime/`.

The branch also relaxes compiler-generated far branches in ordinary ELF large
PIC functions on the old CPUs. The position-independent veneer temporarily
uses eight bytes below SP, preserving SP, all general registers and CCR. For
functions requiring unwind information, this code model reserves A6 as frame
pointer, including in leaf functions; the frame has the corresponding size
and instruction overhead. The compiler permits a veneer only where its CFI
state proves an A6-based CFA. It conservatively rejects sites after inline
assembly with unknown CFI effects and sites in basic-block sections, where a
separate FDE may change the initial state. The ordinary ABI stack must be
usable. Naked functions and hand-written assembly do not receive this veneer;
ineligible branches diagnose when out of range. Text assembly uses conservative
veneers for eligible branches so reassembly does not depend on an internal MC
relaxation marker.

A guest sentinel exercised taken, skipped, forward-unconditional and backward-
conditional paths and checked every data/address register, SP and N/Z/V/C/X.
An intentionally wrong X-flag expectation failed with the expected status 31.
This ran M68000-targeted code on the 68040 guest, not on actual older hardware.
The fixture sources are in `llvm/test/CodeGen/M68k/Inputs/`; commands, hashes and
serial logs are under `/mnt/build/llvm/issue282-branch-runtime/`. Keep #282 open
until independent review, combined-tree validation and the real consumer and
older-CPU acceptance gates are complete.
