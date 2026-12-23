# VAX backend acceptance status

This is an experimental VAX backend with a bounded, consumer-validated subset.
The pinned Rooster boot path described below passes under SIMH. That acceptance
does not claim complete VAX ISA/ABI compatibility or production readiness;
broader limits remain tracked at https://github.com/ChickenParts/llvm/issues/44.

## Parking boundary and restart criteria

The initial milestone is native toolchain support for the pinned Rooster
consumer. Broader userspace/runtime work follows the ChickenOS VAX port rather
than blocking this milestone. Preserve the tests and fix regressions in the
accepted scope; do not infer untested ISA, ABI or platform support from a boot.

The supported consumer route is immediate-default selection (`timeout: 0`).
The standard `timeout: 3` image also reaches the menu cleanly in an
event-bounded SIMH run, but the pinned VAX port has no `mach_getchar` or
`machine_get_ticks_ms` override. The common weak hooks return no input and no
clock, so keyboard selection and the countdown cannot work. This consumer
gap is tracked at https://github.com/ChickenParts/Rooster/issues/5. The separate
PSL failure after injected menu input remains unattributed; the GNU stage2
control exhibits it too. This does not certify interactive boot.

`llvm/utils/vax/rooster-boot/` provides the reproducible positive/negative
automatic-boot procedure for a supplied native LLVM-built ISO. Keep the
consumer source pin, compiler build provenance and tool identities alongside
its image hashes. Resume broader VAX development when Rooster exposes a new
compiler requirement or the ChickenOS port needs additional ABI, runtime,
floating-point, debugging or userspace support.

## Rebased build and accepted checks

The integration checkpoint rebases the VAX work onto `metachicken`.
Assertion-enabled Clang, LLVM tools and LLD build successfully. VAX adaptations
cover the upstream StringSwitch and target-machine constructor API changes.
The focused CodeGen, MC, LLD and Clang driver suite passes 49/49 tests.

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

The backend's five emitted i64 helpers now have a maintained compiler-rt
archive target. Its generic integer implementations and their dependencies
build from source, and the conventional Clang resource path is selected by
`--rtlib=compiler-rt` and the `-print-libgcc-file-name` compatibility query.
An LLVM-only driver link and a SIMH VAXstation run pass signed and unsigned
division/remainder and multiplication at `-O0` and `-O2`; each mode also rejects
a wrong-result control. The archive also provides IEEE binary32 and binary64
software arithmetic, comparisons, and conversions using the VAX CALLS ABI.
See `llvm/docs/VAXBuiltins.md` for standalone and opt-in Rooster build commands.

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

## Native Rooster acceptance, 2026-09-23

Checkpoint `e901be9304d5` passed 49 focused VAX lit tests and an independent
SIMH run of the pinned Rooster `snprintf` implementation. GNU GCC 15.2 probes
establish four-byte ABI and storage alignment for `long long`, `double`, and
`long double`, with their eight-byte sizes unchanged. Correcting LLVM's
previous eight-byte assumptions prevents aliasing the halves of an i64 local
on a four-byte-aligned CALLS frame. This is storage-layout evidence, not
floating-point representation or arithmetic acceptance.

The same compiler, native LLVM assembler and LLD built stage1, stage2, and
Chick from Rooster revision `f4b5a38fd150e302894b407704577e2cd36ec6b8`.
The isolated consumer copy only enables its existing LLVM toolchain path in
CMake. The full image runs under SIMH revision `9c20f9ca`: it loads its
configuration, processes 12 Crow requests, prints `Hello, world! from Chick!`,
reports VAX with 4096-byte pages and a 16384 KB HHDM window, and reaches the
Chick idle loop at `0x80402cc0`.

The boot test uses the GNU reference's immediate-default selection: one ISO
configuration byte changes `timeout: 3` to `timeout: 0`. Consumer source,
ELF files, and executable payload bytes are unchanged. A second one-byte
configuration change selects nonexistent `boot://xhick`; this control fails
kernel loading and never reaches Chick. Both runs stop at observable events
or the idle breakpoint, without a wall-clock execution limit.

Interactive menu acceptance remains separate. Both the LLVM stage2 image
and a control with the exact GNU stage2 fail with SIMH's `Unreasonable PSL
value: 04000000` when an EXPECT action resumes execution at `Enter: Boot`.
This shared result does not establish an LLVM-specific defect. The current
boot milestone certifies immediate-default selection, not interactive input
or timer behavior. Generic `Boot media: NONE` and `Handoff: unstated` metadata
also occur in the GNU reference and do not negate the observed kernel handoff.

Evidence is retained in `/tmp/llvm-acceptance-20260923/` and mirrored under
`/mnt/build/parallel-acceptance-20260922/acceptance-20260923/`:
`vax-abi-acceptance.json`, `rooster-abi-boot/identities.json`, the positive/negative ISO manifests, and
simulator logs. The manifests record exact byte changes and image/tool hashes.
The independent formatting reproducer is under
`/tmp/vax-printf-parent-20260923/`; it fails before the alignment correction.

Additional accepted CPU checks cover absolute numeric JSB/JMP addressing,
ordinary dynamic allocation with nested calls, and 16/32-byte dynamic
allocation alignment with stack/register preservation and rejecting controls.
The consumer-required MTPR inline-assembly operands and compiler-generated
long branches have focused and CPU coverage; this is not validation of every
privileged instruction or arbitrary assembler relaxation.

The VAX DAG combiner preserves the generic canonical form for inverted
boolean masks. The reduced ChickenOS reproducer finishes at `-O0`, `-O1`,
and `-O2`. SIMH checks both boolean values.

Indirect branches use register-deferred JMP. The ChickenOS survey's string
switch passes SIMH for absolute and table-relative jump tables, including
missing cases and out-of-range inputs.

The integrated assembler and disassembler cover the valid instructions in
the ChickenOS kernel mnemonic survey, including trap and process-context
instructions, queue and interlocked bit operations, and string instructions.
The survey encodings match GNU as, including byte-displacement branches and
extended immediates. The survey's `wait` spelling is rejected by GNU as and
LLVM. A SIMH test executes the interlocked bit set/clear, aligned word add,
and string copy instructions.

## Atomic runtime ABI

VAX emits naturally aligned 1-, 2-, and 4-byte atomic loads as native byte,
word, and longword reads. It preserves relaxed, acquire, and sequentially
consistent load ordering in LLVM IR; the VAX architecture documents that
aligned memory reads are single-copy atomic and that reads and writes are
observed in program order. Only the system and single-thread scopes use this
path. Other load sizes, alignments, scopes, or orderings use the standard
`__atomic_*` runtime ABI.

Atomic stores, read-modify-write operations, and compare-exchange remain on the
runtime ABI, including naturally aligned byte, word, and longword stores. A
native store could interleave with a lock-based runtime read-modify-write and
break its atomicity. Keeping stores on the ABI preserves that shared-lock
protocol. The runtime must publish each successful read-modify-write with one
aligned store of the matching width so native loads can observe its old or new
value atomically. Clang does not guarantee lock-free atomic operations at any
width; `__atomic_always_lock_free` remains false for byte, word, and longword
objects.

The ordering basis is VSI's *OpenVMS Programming Concepts Manual*, volume I,
sections 6.2.1–6.2.3: VAX aligned byte, word, and longword accesses are atomic
with respect to threads on uniprocessors and multiprocessors, and reads and
writes appear in program order. The manual cautions that unaligned accesses may
take multiple operations and does not give multiprocessor atomicity to
quadwords. See [the manual's concurrency chapter][vax-memory-order].

System-scope fences call the platform's full `__sync_synchronize()` barrier.
Single-thread fences, including C's `atomic_signal_fence()`, retain a compiler
memory barrier without a runtime call.

The platform supplies these entry points. It must implement their requested
memory orders and coordinate locking across the sized and generic entry points
that can access the same object. The integer compiler-rt profile does not
provide an atomic runtime. The SIMH ABI check exercises data and order
arguments, failed compare-exchange writeback, and fence dispatch using a test
provider. The vDSO probe exercises native aligned loads. Mixed native-load and
runtime-RMW behavior needs qualification with the platform's provider.

[vax-memory-order]: https://docs.vmssoftware.com/docs/vsi-openvms-programming-concepts-manual-volume-i.pdf#page=172

## VAX ELF PIC and dynamic linking

Clang emits GNU VAX `R_VAX_GOT32` and `R_VAX_PLT32` for interposable
references in PIC. Local and hidden references use direct PC-relative
operands. LLD uses the GNU VAX RELA numbers and the GOT-indirect operand
form for dynamic bindings. It emits a single slot for each symbol in each
table and diagnoses inconsistent addends to that slot. LLVM assembly can
spell these relocations explicitly as `symbol@GOT32` and `symbol@PLT32`.
VAX uses standard RELA output. LLD diagnoses `--apply-dynamic-relocs` for VAX
because the lazy GOTPLT slots contain trampoline addresses.

SIMH user-mode probes cover eager and lazy binding, local and imported PIE,
and the unchanged ChickenOS vDSO at two load addresses. The vDSO fits its
one-page file budget with `-Os`, or with `-O2` and `--hash-style=sysv`. See
[the validation notes](plans/2026-12-09-vax-pic-atomics.md) for the measured
cases.

## VAX ELF TLS

Native static TLS uses Variant I with a hidden `__vax_read_tp` routine
entered by JSB and returning by RSB. It returns the thread pointer in R0,
preserves the other registers and may change condition codes. The platform
provides this routine. LLVM emits `R_VAX_TPREL32` (25) for a 32-bit offset
from that pointer, including `PT_TLS.p_vaddr % PT_TLS.p_align`. Native Clang
TLS expressions use an ordered VAX address intrinsic so the thread pointer
is read again across a call that can change the current thread.

Non-PIC compilation uses local-exec for static programs. PIC and PIE select
local-exec, initial-exec or general-dynamic according to the TLS model.
Local-dynamic uses the general-dynamic descriptor sequence as well.
Initial-exec loads a TP-relative offset from a GOT word, and general-dynamic
passes a pointer to a two-word GOT descriptor to the runtime's ordinary
CALLS `__tls_get_addr` function. Both GOT operands use a long PC-relative
displacement from the end of the field, without the extra indirection of
an ordinary interposable VAX GOT reference.

The additional relocation numbers are `R_VAX_GOTTPREL32` (26),
`R_VAX_TLSGD32` (27), `R_VAX_DTPMOD32` (28) and `R_VAX_DTPREL32` (29).
The dynamic loader writes the module index and module-relative offset into
the GD descriptor. A dynamic `R_VAX_TPREL32` writes the requested symbol's
offset in the static TLS area. For symbol-index-zero TLS relocations the
module is the image containing the relocation, and the relocation addend
is the offset within that module. DTP offsets have no bias. The loader
must place each module's TLS block at an address congruent to its PT_TLS
virtual address modulo its alignment. LLD preserves the IE and GD
sequences and marks libraries using IE with `DF_STATIC_TLS`.

`-femulated-tls` selects the ordinary emulated TLS runtime ABI.
The [static](../utils/vax/tls-runtime/README.md) and
[dynamic](../utils/vax/tls-dynamic/README.md) SIMH fixtures qualify the
compiler and linker using small independent test runtimes.

## VAX assembly addressing

The longword ADD, SUB, and MUL instructions accept memory source and
destination operands without interpreting address specifiers as immediate
values. The assembler also accepts the reported CMPL and BICL2 operand
forms. Supported address spellings include auto-decrement, deferred
auto-increment and displacement, and a single index on a memory base.
LLVM disassembles deferred PC-relative operands, including the form used
by linked GOT and PLT references.

## Remaining acceptance gates

- GNU interoperability for arbitrary aggregates, byval, varargs, structure
  return, recursion and substantial register/stack pressure is not established
  by the bounded compiler tests and consumer run.
- Explicitly over-aligned static stack objects need separate frame-alignment
  validation. Coverage of untested VAX instruction and operand combinations
  remains open.
- Native VAX F/D/G formats and their ABI remain open. ChickenOS mlibc still
  needs its VAX architecture headers and floating-point environment support.
- Full CFA/prologue/epilogue unwind rules, carry-dependent instruction forms,
  and platform atomic runtime behavior are unvalidated.
- Full operating-system userspace dynamic-loader acceptance remains open.
- Interactive menu/input/timer acceptance and stronger VAX handoff metadata
  remain consumer/emulator work distinct from the immediate-boot milestone.
