# VAX backend acceptance status

This is an **incomplete, experimental implementation**. The upstream-main
acceptance branch is `work/vax-main-acceptance-20260920`; the original development
branch is `work/vax-patty-challenge-20260915`. Both are published for preservation
and review. VAX is not yet accepted for integration into `metachicken` or for
production use. Tracking issue: https://github.com/ChickenParts/llvm/issues/44.

## Rebased build and accepted checks

The acceptance branch is based on `metachicken` commit `67e3a0b6b9e2`, including
the first Watcom compatibility slice and upstream LLVM main
`0bd330675f9eb08126e467505a0800f167084473`. Clang, LLVM tools and LLD build with
assertions enabled. VAX adaptations cover the upstream StringSwitch and
target-machine constructor API changes. The focused CodeGen, MC and LLD suite
has 38 tests, all passing with no skips.

The bounded integer subset now covers scalar loads/stores, signed and unsigned
byte/word extension, arithmetic, AND and shifts, all ten integer comparisons,
selects and branches, frame locals, and ordinary direct/indirect CALLS. Frames
use AP+4 arguments; caller-clobbered registers are R0-R5, and the preservation
set is R6-R11. The call-preserved mask separately retains AP/FP. CALLS counts
argument longwords and restores the outgoing argument area through RET.

Independent GNU assembler comparisons cover instruction operand order, immediate
widths, signed displacement boundaries, narrow memory operations and arithmetic.
GNU-calibrated restricted assembly models check carry propagation, defined shift
counts 0..31, comparison outcomes and call frames, with deliberately incorrect
variants rejected. These model checks are distinct from CPU execution.

The assembler no longer applies fixup offsets twice. MC, LLD and the object
reader now agree with GNU's VAX PC-relative base at the end of the displacement
field. Tests cover PC8/PC16 signed boundaries, PC32 wrapping, nonzero-offset data
fixups and FDE relocation ranges. GNU and LLD link the checked unwind sections
without stripping them. This validates their structure and relocation, not full
unwind semantics. VAX LLD tests are enabled explicitly in the lit configuration.
Clang's bare-metal ELF driver now recognizes VAX unknown-OS triples and selects
the `elf32vax` LLD emulation; its driver and LLD emulation tests check that route
and the resulting `EM_VAX` executable.

Absolute `R_VAX_32` relocations write the low 32 bits, matching GNU ld for low,
sign-boundary, high and wrapping symbol values. Tests compare five fixed-address
links and confirm that absolute `R_VAX_8` and `R_VAX_16` relocations still reject
values outside their signed-or-unsigned field ranges.

The consumer MC slice now assembles `.word`, register autoincrement, `clrb`,
`sobgtr`, immediate-to-SP and immediate-to-memory `movl`, memory `clrl`, absolute
`tstl`, and deferred `callg` forms. It checks local PC8/PC16 boundaries and
rejects out-of-range local branches. Independent GNU binutils comparisons match
bytes for eight of nine consumer forms; the ninth uses a longer valid deferred
`callg` encoding, which GNU disassembles with the same operands. External-symbol
CALLG, MOVL and BRW objects retain GNU-compatible RELA addends, and fixed-address
`.text` output matches for GNU and LLVM assembled callers linked by both GNU ld
and LLD. The following consumer forms also assemble with GNU-identical bytes:
register-to-register `movl`, immediate `addl2`/`subl2` on SP, immediate `mnegl`,
immediate-to-displacement `movb`, immediate `cmpl`, and immediate-count `ashl`.
The 13-form GNU assembler oracle covers short and extended immediates; all 13
match. Symbolic immediate operands retain GNU-compatible `R_VAX_32` addends,
and symbolic `ashl` and `movw` immediates use `R_VAX_8` and `R_VAX_16`; GNU-as
and LLVM-mc callers link to identical `.text` with GNU ld and LLD. The focused
MC, CodeGen and VAX LLD lit tests pass 38/38; the separate Clang VAX driver test
also passes.

## CPU execution and reproducibility

`llvm/utils/vax/simh-smoke/` contains a portable Ruby runner and its IR, C and
assembly fixtures. Tool paths and a fresh output directory are explicit inputs;
the runner records input/tool hashes, generated artifacts and simulator logs.

LLVM IR and Clang C at both `-O0` and `-O2` pass real SIMH execution with GNU ld
and with the repaired LLD. Guest checks cover subtraction, nested direct calls,
indirect calls, memory, R6 preservation and restored SP. Each mode also runs a
wrong-result control which must take the guest failure path. C assertions check
little endian, 8-bit char, 16-bit short, 32-bit int/long/pointers and 64-bit long
long. These are small compiler/ABI probes, not a Rooster boot acceptance claim.

Native i32 signed and unsigned division and remainder pass 176 boundary CPU
cases with both GNU ld and LLD under SIMH. Each linker run also rejects a
wrong-result control. The cases use nonzero divisors and exclude signed
division overflow (`INT_MIN / -1`); LLVM leaves division by zero and that
signed overflow undefined, so the backend makes no defined-result claim for
those inputs. No i32 runtime helper symbols are required.

i64 multiply, division and remainder select GNU libgcc helpers and pass 38 SIMH
cases with LLD, plus a wrong-result control.

Global and function address values now materialize with MOVAB while folded
global loads and direct calls retain their memory and call forms. Tests cover
positive and negative signed addends, pointer selects, and a shared global used
both as an address and as a load. A separate linker-symbol harness passes all
seven address checks at `-O0` and `-O2` with GNU ld and LLD under SIMH; each
configuration also rejects a deliberately wrong address.

Split i64 shifts now mask intermediate counts and avoid speculative shifts by
32. Register copies and allocation spills/reloads use flag-preserving INSV;
selected arithmetic and memory instructions declare their flag effects. The
original 15 failing shift cases and wrong-result pressure select are repaired.
All 30 independent shift CPU cases and four pressure cases pass on the rebased
compiler/LLD, with rejecting controls. The pressure fixture confirms actual
spills; this is not exhaustive validation of every flag-sensitive instruction.

## Remaining acceptance gates

- GNU interoperability for aggregates, byval, varargs, structure return,
  recursion and substantial register/stack pressure remains unvalidated.
- The MC parser still lacks indexed operands. Privileged `mtpr` inline-assembly
  constraints and long-branch relaxation require separate validation.
- Floating-point representation and lowering are unvalidated. IEEE values and
  VAX formats cannot be made interoperable merely by selecting libcalls.
- Full CFA/prologue/epilogue unwind rules, carry-dependent instruction forms,
  atomics and jump tables are unvalidated.
  Dynamic linking, PIC/GOT/PLT and TLS remain outside the initial static target.
- LLVM-built Rooster/Chick has not passed its full SIMH acceptance gate.

A separate GNU GCC/binutils reference at Rooster revision
`f4b5a38fd150e302894b407704577e2cd36ec6b8` reached
`Hello, world! from Chick!` under SIMH with configuration `timeout: 0`.
That reference bypassed missing interactive input/timer support and a simulator
resume-at-menu artifact; it is not evidence that an LLVM-built image boots.

Next, close the remaining compiler and GNU ABI gaps required by that consumer,
then build and boot LLVM-produced Rooster/Chick with explicit guest markers and
negative controls. Keep each claim tied to its compiler revision and artifacts.
