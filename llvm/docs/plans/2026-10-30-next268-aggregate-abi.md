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
