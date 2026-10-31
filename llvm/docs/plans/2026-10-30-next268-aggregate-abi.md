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

## Final compiler and consumer qualification

Candidate `1b7273cda752` additionally qualifies char-only structures, unions and
nested scalar results in D0, and preserves the historical two-byte record
minimum under modern packing caps of two or more. Explicit byte packing and
the conservative packed/bitfield return exclusions remain intact. Independent
review and focused frontend/backend tests cover NeXT C/C++, Linux controls,
static-chain A0 alongside sret A1, variadic calls and classic Pascal controls.
The final compiler reproduces the guest-tested interoperability executable
byte-for-byte.

The affected consumer cohort was rebuilt from source: compiler-rt, all 241 raw
libc members with genuine guest archive ordering/indirections, all 18
WindowServer archive groups, and the original support providers. Fresh runtime
ABI smoke, native VM generation and arithmetic restore returned zero. The
server SHA-256 is
`efb9b7ddcc425ef6b62de140d8bab5e2ce213cf196d3bbc9a7f80be23553b388`.

The initial generic VM bundle omitted the separately approved calibrated-color
initializer. Its missing `nxsetgray` and desktop restart failures were preserved
as invalid desktop qualification. Regenerating with the maintained explicit
calibrated-color bundle restored the initializer and passed both color probes;
no compiler or archived-source workaround was added. The corrected matched VM
SHA-256 is
`4d0279b5805d460507d0827252cb6c58e1d03ebe70a44b6c439043ebc760c693`.
A separate replay with the frozen integrated linker reproduced the same server
and all 72 guest-bundle payload hashes, preserving the earlier receipts.

On the accepted SPL272 source kernel, that exact server/VM pair reaches
Workspace. Retained Edit creates a document, renders keyboard input, saves it,
closes it and reopens it through the normal desktop UI. Read-only extraction
confirms the saved RTF content and SHA-256
`ede892b90b7f66f52692ca25fa9a4d01587f6c6e8acaae320c40df537c996011`.
Kernel, server, VM, retained Edit and shared-runtime hashes match the tested
inputs, and the parent image is unchanged. The owned headless guest and exporter
are stopped. This is bounded mixed-binary desktop acceptance, not a complete
source-built OS or Terminal acceptance; #278 remains separate.
