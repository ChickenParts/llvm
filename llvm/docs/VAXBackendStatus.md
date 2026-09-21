# VAX backend draft status

This is an **incomplete, experimental implementation**, checkpointed on
`work/vax-patty-challenge-20260915` for preservation and review. It is not ready
for integration into `metachicken` or production use. Tracking issue:
https://github.com/ChickenParts/llvm/issues/44.

## Source included

The draft adds the VAX triple and data layout, a Clang target, LLVM instruction
selection and frame/call lowering, an MC assembler/encoder/disassembler, ELF
relocations and object writing, and a static LLD target. CodeGen, MC and LLD
regression tests are included. Presence of source or tests is not a claim that
these features work correctly.

## Recorded validation before this checkpoint

The matching LLVM 24 TableGen and VAX backend libraries built. The executable
`llc`, `llvm-mc`, `llvm-readobj`, `llvm-objdump`, `FileCheck`, and LLD subsequently
built as well. Basic assembly smoke tests succeeded. The independent validation
suite remains failing: broad GNU instruction-byte parity has not been established,
scalar code generation fails the machine verifier, and focused tests do not all
pass. Builds and successful smoke tests do not establish ABI correctness.

The 2026-09-20 displacement checkpoint builds and passes an independent GNU
object-byte comparison for signed constant `D(%register)` MOVL loads/stores.
Three enabled MC lit tests pass, including byte/word/long displacement
boundaries, signed 32-bit limits, malformed operands and MOVL register/immediate
source order. The displacement test also checks textual `llvm-mc` assembly
roundtripping. This does not validate object disassembly roundtripping or the
broader MC/CodeGen suite. Deferred and indexed operands are explicitly rejected
instead of silently losing their addressing semantics.

The 2026-09-20 MC operand checkpoint independently compares 34 integer
instruction forms with GNU as 2.45, plus 35 CALLS count and PUSHR/POPR mask
cases. All byte comparisons pass. GNU bytes also roundtrip through LLVM
disassembly and GNU assembly for all 69 cases. This covers source/destination
order, tied operands, corrected MNEGL/MCOML/POPR opcodes, immediate widths and
signed payloads. Eight MC lit tests pass, including overflow diagnostics and
truncated immediate decoding. This is a bounded instruction/operand fixture
set, not acceptance of every VAX opcode or addressing mode.

The frame/select checkpoint passes `llc -mtriple=vax -verify-machineinstrs`
and the new `CodeGen/VAX/frame-select.ll` lit regression. It covers AP+4
arguments, frame locals without post-allocation virtual registers, direct
register-based memory, symbolic loads, address formation, subtraction operand
order and all ten integer select conditions. Stack spill hooks carry memory
operands; generated load/store pseudos retain their memory effects. A restricted
Ruby assembly interpreter, calibrated against independent GNU GCC output,
passes 31 scalar cases and 360 comparison cases. This is not CPU execution or
full ABI acceptance; byval, varargs and register preservation remain untested.

Five of six independent scalar probes compile; ordinary calls still fail at
`callseq_end`. The broader CodeGen suite remains 1/6 passing: arithmetic and
64-bit tests expose missing mul libcalls/shift selection; general branches and
narrow extending loads are also incomplete. Object comparison found an extra
return-value register byte after RET, so assembly results do not yet establish
object correctness. GNU linking resolves the sampled local conditional
branches correctly, but reports malformed `.eh_frame`; GNU assembly comparison
requires omitting unsupported `.cfi_*` directives from the oracle input.

A follow-up MC checkpoint adds numeric byte/word immediate moves and
register-deferred operands, including indirect CALLS targets. All 21 additional
GNU byte comparisons and GNU/LLVM/GNU decoding roundtrips pass. Eleven MC lit
tests pass, including immediate overflow and malformed deferred operands.

The subsequent call/branch checkpoint passes all six original scalar probes.
Ordinary direct and register-indirect CALLS now allocate the outgoing area per
call, encode the argument-longword count, and rely on the callee to pop that
area. R0-R5 are caller-clobbered; R6-R11 remain the spill/preservation set and
AP/FP have a distinct call-preserved mask. The instruction explicitly defines
SP because returning pops arguments. Calls exceeding 255 argument longwords
are rejected rather than truncating the count. General branch selection and
conditional-plus-unconditional CFG analysis are implemented.

Five focused call/frame/branch lit tests pass with the machine verifier. A
GNU-calibrated call-frame model passes 20 cases with caller-saved clobbers and
repeated calls, plus six post-call local-memory cases; four deliberate ABI
mutations are rejected. All ten integer branch conditions pass 360 scalar
cases. The four call probes' linked `.text` matches GNU exactly (166 bytes),
after omitting unsupported GNU CFI directives and removing the known-invalid
LLVM `.eh_frame` from the comparison copy. This is bounded static validation,
not execution of LLVM output on a VAX CPU. The full CodeGen suite still has
three failing tests: variable arithmetic, 64-bit arithmetic and narrow loads.

## Known blockers

- MC parsing still lacks indexed operands and deferred forms beyond simple
  register-deferred operands. The checked
  integer operand forms above pass independent comparisons; other addressing
  modes, symbolic operands and instruction variants still need validation.
- Variable arithmetic, narrow extending loads and wider arithmetic still
  fail instruction selection in the existing suites.
- GNU-compatible calling conventions remain unvalidated. The reference ABI
  preserves R6-R11, starts ordinary stack arguments at 4(AP), uses R1 for an
  aggregate-return destination and returns that address in R0. Argument copies,
  callee entry masks, outgoing stack cleanup and register preservation need
  explicit interoperability tests.
- PC-relative relocations require validation against GNU objects, including
  the displacement-field-width adjustment. Recognition of a relocation name
  is not proof of correct relocation semantics.
- Floating-point representation and lowering are not validated; using libcalls
  alone does not reconcile IEEE and VAX representations. Do not rely on floating
  point, aggregates, varargs, 64-bit arithmetic, atomics or jump tables until
  their respective tests and ABI checks pass.
- Dynamic linking, PIC/GOT/PLT and TLS are outside the initial static target.

## Consumer reference and next acceptance gates

A separate GNU GCC/binutils reference at Rooster revision
`f4b5a38fd150e302894b407704577e2cd36ec6b8` reached
`Hello, world! from Chick!` under SIMH using the documented configuration
`timeout: 0`. This changed no stage1, stage2 or kernel ELF bytes. It bypasses
missing interactive input/timer support and a SIMH resume-at-menu artifact.
This is reference evidence only: LLVM-built Rooster has not passed acceptance.

Next: repair MC byte parity, scalar instruction selection and frame lowering;
validate calling conventions with independent GNU interoperability probes;
then validate LLVM-built Rooster/Chick against the reference configuration.
Keep each result tied to the actual compiler revision and command used.

Local `.vax-challenge` build products, oracle binaries and Patty run logs are
not part of this source checkpoint.
