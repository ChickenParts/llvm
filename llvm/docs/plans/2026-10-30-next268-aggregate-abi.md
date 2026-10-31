# NeXTSTEP aggregate ABI qualification plan

**Goal:** Match the archived NeXT M68k compiler for aggregate memory results and
qualified record layout, with independent interoperability evidence.

**Architecture:** Compare cc-31.1's executable output and archived target/layout
sources with current Clang output. Implement target-specific record layout and
C calling-convention lowering at their respective existing boundaries, retaining
other triples and C++ ABI decisions. Keep #267's conservative register-result
exclusions until the matching layouts are independently qualified.

**Source pin:** base `7413f00d88dc`, with cc-31.1 `cc1` SHA256
`498cd83c165bdc7d6e72bb10e3019b315c252972c5a884b88f7d6a36881bbcdb`.

1. Run `llvm/test/CodeGen/M68k/Inputs/next-aggregate-oracle.i` and
   `next-packing-oracle.i` through archived cc1 at O0 and O, retaining assembly,
   diagnostics, statuses and hashes. Compare one-byte records, nested offsets,
   bitfield initialized bytes, large caller/callee, pragma pack and attributes.
   Qualify extension support before interpreting ignored attributes as layout.
2. Add focused Clang layout tests and backend calling-convention tests showing
   current failures. Determine how Clang represents a memory result separately
   from nontrivial C++ indirect results; trace A1 allocation and caller/callee
   stack cleanup, including varargs and ordinary explicit arguments. Preserve
   non-NeXT controls and avoid unqualified packed register classification.
3. Implement only oracle-supported target behavior. Build a separate narrowly
   configured M68k compiler with Ninja after coordinating disk and build use.
   Run maintained focused Clang and LLVM regressions and inspect assembly.
4. Independently exercise both directions of C/assembly interoperability with
   source-built runtime: A1 pointer, explicit stack arguments and stack balance;
   layout bytes and offsets; compare baseline failure and candidate success.
   Record exact binary and source hashes. Rebuild affected original consumers
   without source adapters or assertion suppression.
5. Review results and source pins before proposing integration. Push every
   reviewable commit; do not modify the shared compiler during qualification.

## Archived compiler observations

A disposable source-kernel guest ran both probes at O0 and O. The extracted
archive SHA256 is `0177cddd953d6f9cfce005134f2ab3fd72c8464d09a92d82e7b0cc1b4465a623`;
extracted compiler and input hashes matched the staged inputs. Both successful
layout compilations show one-byte-only struct and union size 2, nested size 6
and nested offset 2. The bitfield initializer bytes are `ab c5 a0 00`. Large
result callers put the destination in A1 and visible arguments on the stack;
the callee returns with RTS and also returns the destination in D0. Current
baseline Clang gives sizes 1, 1, 3 and offset 1, and bitfield bytes
`ab b0 5a 00`; its memory-result pointer is stack-passed and callee-popped.

The packing input failed with status 33 in both modes: this compiler rejected
the attribute syntax, so its partial assembly is not packing qualification.
Keep modern packed, pragma-pack and explicit-alignment behavior conservative
until separately established. The guest and read-only exporter were stopped.

The follow-up guest oracle returned zero for the independent layout probe at
both optimization levels. It confirms a six-byte record uses A1; an ordinary
one-char structure has size and alignment 2 and returns in D0; a zero-width
field produces bytes `a0 00 60 00` in the probe. The archived compiler ignores
`#pragma pack(1)` in this input (size 4 and short offset 2). Both attempted
attribute spellings were rejected, so they are not evidence of supported
packing semantics. The extracted oracle archive SHA256 is
`38dfff2b15e284439124c60799992fa0cab480a6af71c0d5ed6eea8f17dd8d1f`.

An independently assembled bridge linked with the source-built runtime tested
both caller and callee paths for large results, a six-byte memory-mode result,
layout and crossing bitfield reads and writes. The candidate exited zero with
`NEXT_AGGREGATE_ABI_PASS`; the old compiler exited 11. Guest-extracted
executables matched staged hashes. The result archive SHA256 is
`273170e82a3c7d7d4f25e193913513805cdc2c8b05b7d1058d84c56d02e194bb`.
This tested compiler was built from `84e309fd9fc1`; small char return
qualification continues separately. The guest and exporter were reaped.
