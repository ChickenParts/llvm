# M68k strict FPU implementation plan

> Execute each slice with a failing regression, independent guest controls,
> a reviewable commit and a push. This plan tracks Linux hard-float only.

The slice checklists below preserve the original development and release
gates. Later paragraphs record implemented subsets and private integration
checks; an unchecked item does not mean that none of its constituent tests
has run. Enabled traps and physical FPSP qualification remain open.

**Goal:** Preserve constrained rounding, accrued status and exception order
for f32/f64 operations without changing the NeXT or soft ABI.

**Architecture:** Before SelectionDAG loses rounding metadata, M68k IR
preparation replaces supported constrained operations with effectful calls
whose inputs and outputs are integer bit patterns. A hard-ABI runtime computes
integer classifications and results and invokes one native exception raiser
when needed. Raw bits cross load and stack argument boundaries without an FPU
transfer; native arithmetic and FP0 are used only where their behavior is
proved. The transformation is initially limited to inputs whose bits can be
preserved end to end, then extended systematically to complete functions.

**Tech stack:** LLVM IR target passes and SelectionDAG, compiler-rt C and M68k
assembly, Ninja, llvm-lit, Ruby exact-integer oracles and headless M68k guests.

## Existing hooks and evidence

`M68kTargetMachine.cpp` registers strict preparation and the fail-closed guard
at the new pass manager optimizer pipeline start and the full and thin LTO
pipeline starts. The legacy `M68kPassConfig::addIRPasses` repeats preparation and the
guard immediately before DAG construction, including for direct llc input;
repeating the pass leaves already prepared calls unchanged. `visitConstrainedFPIntrinsic` in `SelectionDAGBuilder.cpp`
currently discards rounding metadata. An isolated llc probe bitcasting a
single-use f64 stack argument or ordinary f64 load to i64, splitting it into
two i32 arguments and calling an integer helper produced only integer moves;
no FPU instruction appeared. This is evidence for those specific shapes, not
for arbitrary SSA values, calls, PHIs, volatile loads or return paths.
QEMU independently shows a typed load/store quiets an sNaN and that native
integer FMOVE raises invalid for qNaN. The kernel's enabled-SIGFPE control
fails even for direct assembly; it cannot establish hardware trap delivery.

## Slice 1: strict f64 to i32 from raw stack arguments and ordinary loads

Files: `llvm/lib/Target/M68k/M68kNativeFPUAsmEffectsPass.cpp`,
`compiler-rt/lib/builtins/m68k/hard-float-strict-convert.c`,
`compiler-rt/lib/builtins/m68k/hard-float-raise.S`,
`compiler-rt/lib/builtins/CMakeLists.txt`,
`llvm/test/CodeGen/M68k/hard-float-strict-fptoi.ll`, and
`llvm/utils/m68k/native-fpu/strict-fptoi.{c,ll}` plus its Ruby oracle.

- [x] Add a codegen regression for a single-use f64 argument and a single-use,
  nonvolatile, nonatomic f64 load consumed by constrained signed/unsigned
  fptoi. Require integer loads and a hard-runtime call; forbid FPU input
  transfers. Keep a separate test proving unrelated NeXT and soft lowering is
  unchanged. Run the test against the current candidate and record its failure.
- [x] At the M68k IR preparation hook, gate on Linux hard ABI and strict
  exception behavior. Rewrite only those exact inputs: bitcast f64 to i64,
  split high and low words, and call `__m68k_strict_fixdfsi_bits` or
  `__m68k_strict_fixunsdfsi_bits` with the two i32 words. Give the call normal
  side effects; retain it even if the result is unused. Do not rewrite volatile
  or atomic loads, multi-use inputs, other widths or non-strict conversions.
- [x] Implement helpers using integer sign, exponent and significand. Truncate
  toward zero; classify NaNs, infinities and signed/unsigned bounds before
  arithmetic. Sub-unit nonzero inputs yield zero and inexact. Out-of-range
  inputs raise invalid, without a preceding inexact. Use unsigned integer
  arithmetic for shifts and bounds, avoiding C signed overflow.
- [x] Implement separate native raisers for sNaN, other invalid and inexact.
  Each must preserve FPCR and accrued status and execute only one matching
  exception-producing operation. sNaN uses a single transfer of the original
  raw value; other invalid uses an integer FMOVE of a quiet NaN; inexact uses
  an integer FMOVE of an exactly represented fractional value. Record the
  hardware vector/status distinction and the exact assumptions about a signal
  handler inspecting synthetic operands; do not claim physical trap delivery.
- [x] Compare f64 signed and unsigned conversion against an integer oracle at
  zero, subnormal, both signs, fractional values, signed limits, unsigned
  limits, infinities, qNaNs and sNaNs under all four caller rounding modes.
  Assert result when defined, accrued invalid/inexact, pre-existing flags,
  unchanged FPCR, and survival of unused strict operations. Test raw sNaN
  movement and direct hardware raisers independently in the guest.
- [x] Run the M68k CodeGen suite and the full hard guest. Repeat the same guest
  with staged profile builtins. Commit only after all promised cases pass.

## Slice 2: complete raw dataflow and ABI boundaries

- [x] Extend the single-use argument/load slice to f32. Preserve the load chain
when copying f32 bits to a call stack slot, including an intervening store.

- [x] Preserve multiple uses when all uses are supported strict conversions.
  Guest controls clear FPSR between repeated sNaN conversions and overwrite a
  loaded value between conversions to verify that the raw value is retained.
- [x] Preserve a select of two single-use stack arguments as an integer select.
  Test that an unselected sNaN does not signal and a selected sNaN does.
- [x] Preserve PHIs of single-use stack arguments as integer PHIs, including
  actual branch calls in the guest. A hard-ABI f32 bitcast of an ordinary load
  uses an integer load with the same chain; test an intervening aliasing store.

Extend raw-bit handling to f32 and f64 values with mixed uses,
spills, volatile and atomic loads, function arguments and return values, and
calls. Preserve one memory access and its ordering; never reconstruct a value
through an FP register merely to pass its bits. Add tests for each shape and
for sNaNs across call boundaries. A single-use argument/load slice must not be
presented as full strict support. Re-evaluate whether whole strict functions
need integer-backed FP values; preserve non-strict ABI and existing #83 asm.

### Integer-backed SSA graph slice

- [x] For each candidate conversion, collect its transitive input graph consisting
only of arguments, FP constants, ordinary non-atomic/nonvolatile loads,
selects, PHIs and freezes. Reject the graph if a nonconstant node has a user outside
that graph or the supported strict conversions. Cache one integer shadow per
original node so multiple conversions and loops retain the same raw value.
Create argument bitcasts in the entry block, integer loads at the original
load positions with the same alignment and applicable alias metadata, integer
selects at the original select, and integer PHI placeholders before recursing
through incoming values. This handles loop cycles without reloading a value
after an intervening store. Remove only now-dead original nonvolatile loads
and FP selection nodes. Continue to reject calls, arithmetic, unsupported mixed
uses, volatile and atomic inputs until each has its own semantics and tests.

- [x] Test a multi-block PHI fed by ordinary loads on both branches, a nested
select/PHI graph, a loop-carried value, an intervening write, selected and
unselected sNaNs, and a mixed-use negative control. Verify disassembly contains
no FPU data transfers in accepted graphs; check one original memory access and
its order. Run the same 155-test M68k suite and staged-runtime hard guest.

### Mixed bit-preserving uses

- [x] Permit a graph node's additional uses when they are same-width integer
bitcasts or ordinary non-atomic/nonvolatile stores. Replace bitcasts with the
cached integer shadow and replace each store in place with an integer store of
the same width, alignment and applicable alias metadata. Continue to reject
volatile/atomic stores and any other mixed use. Test an sNaN copied to memory
and viewed as integer before a strict conversion: the copy must retain the
signaling bits and an FPSR read between copy and conversion must see no invalid.
Check optimization-disabled and normal compilation, and run the complete M68k
and staged-runtime guest suites before committing.

### Freeze nodes

- [x] Mirror an FP `freeze` with an integer freeze of the same bits: for an ordinary
value this preserves its representation, and for poison or undef both forms
choose one arbitrary bit pattern. Cache that integer freeze so all uses observe
the same choice. Test f32/f64 sNaNs, multiple uses and an FPSR read before
conversion; keep unsupported producers and mixed uses outside the graph.

### Volatile binary32 copies

- [x] Keep volatile f32 loads/stores FP-typed in LLVM IR. For an eligible raw
graph, take the loaded bits through an adjacent bitcast and keep the original
volatile store with an integer-to-f32 bitcast as its value; use the existing
tied-register integer identity when a volatile copy and strict consumer share
the load so early optimization cannot cancel both bitcasts. At SelectionDAG,
fold a normal, single-use, non-atomic f32 load into one i32 load only when a
volatile access has at least 2-byte alignment, carrying the original chain and
MMO. The store bitcast fold likewise retains the original volatile store MMO.
The accepted shapes lower to one integer `move.l` per access, with no FPU data
transfer; this is not a claim of hardware bus atomicity. Continue to reject
align-1 volatile f32, volatile f64 and direct FP atomic accesses. AtomicExpand
remains responsible for the existing integer-backed atomic path.

### Existing integer-backed atomic inputs

- [x] Before AtomicExpand, preserve an aligned atomic f32 load or store as a
single i32 access with the same ordering, synchronization scope, alignment,
and volatility; the ordinary target atomic lowering still runs later.
AtomicExpand can also represent an atomic f32 load as an ordered i32 load
followed by an i32-to-f32 bitcast. Accept that bitcast as a raw graph leaf when
its integer input is an integer value; reuse that value without rewriting or
duplicating its computation or any atomic operation. Computed and call-produced
integer bit patterns can feed strict operations without an FPU transfer.
Accept an atomic store only when AtomicExpand already exposes it through an
ordinary integer bitcast user. Check original ordering and exact access count
in MIR and test sNaN data without an early FPU transfer. Do not claim new
target atomic widths or operating-system atomic services.

## Slice 3: static rounding and remaining operations

### i32/u32 to binary32 and binary64

- [x] Before SelectionDAG, rewrite strict i32/u32-to-f32 operations with an explicit
rounding mode into a hard-runtime call carrying that mode as an integer. The
runtime constructs binary32 bits using integer shifts, remainder and tie
classification, raises one inexact exception when needed, then returns the
exact result in FP0. Preserve FPCR, prior accrued flags and the conversion's
FPSR; the final result load cannot add rounding. Dynamic binary32 conversions
and exact binary64 conversions also become side-effecting runtime calls before
SelectionDAG, preserving their order with other prepared operations and status
observers without changing generic SelectionDAG sequencing. Test every supported static mode with a deliberately different
current FPCR, signed and unsigned boundaries, ties, zero, prior accrued flags,
unused results and the full guest. A mixed exact/inexact dynamic sequence checks
the current and accrued FPSR fields across all FPCR precisions and rounding
modes. This slice does not imply that static
rounding is supported for other operations.

### Strict binary32-to-binary64 widening

- [x] Reuse the raw input graph to pass binary32 bits to a hard-runtime helper.
Widen finite numbers and NaN payloads using integer operations; an sNaN raises
one SNAN exception and becomes quiet, while finite values and qNaNs are exact.
Return the resulting bits in FP0 with the result condition codes and the
operation's current/accrued FPSR preserved across the transfer. Keep unsupported
mixed producer graphs outside the raw path. Test raw arguments, loads,
unselected sNaNs, unused results, payloads and both optimization modes against
an integer oracle; inspect FPSR before and after the operation. Physical trap
delivery and handler visibility remain separate platform qualifications.

### Strict binary64-to-binary32 narrowing

The first raw-input lowering and runtime path is implemented. Guest tests cover
all five static modes, all four dynamic modes and disabled-trap boundary
status. The unchecked items below retain the remaining qualification work.

- [ ] Capture the constrained operation's rounding metadata before DAG
  lowering, and pass the raw binary64 bits and rounding mode to a hard-runtime
  helper. Resolve dynamic rounding from FPCR without changing FPCR. Construct
  the binary32 result with integer arithmetic, including all five LLVM static
  modes, signed zeros, infinities, NaN payloads, and signaling NaNs. Round using
  guard, remainder and tie information even when the shift exceeds the
  significand width. Test static modes with conflicting caller FPCR modes.
- [ ] Match the MC68040 exception sequence, including cases where the rounded
  result crosses a normal/subnormal or finite/infinite boundary. The MC68040
  User's Manual sections 9.7.4 and 9.7.5 specify underflow detection before
  rounding and overflow detection after rounding. An exact tiny result can
  cause an enabled underflow exception even though accrued underflow requires
  both tininess and inexactness. Preserve existing accrued flags and generate
  the correct current exception conditions; do not infer enabled-trap behavior
  solely from the accrued flags. Synthetic raisers must also be reviewed for
  exception priority, the number of traps, and handler-visible state.
- [ ] Compare independently generated exact-rational boundary and random cases
  in every rounding mode against guest results and direct native controls,
  including tiny exact values, the largest subnormal, the smallest normal,
  the largest finite value, halfway cases, NaNs, and existing FPSR flags. Test
  unused results and operations separated by FPSR observers. Inspect emitted
  accesses for premature signaling. Run both optimization modes, the complete
  M68k suite and the staged hard-runtime guest. Physical FPSP and enabled
  trap-handler qualification remain separate release gates.

Preserve each constrained operation's explicit rounding metadata in the IR
helper interface before SelectionDAG discards it. Test each static mode against
an intentionally different current FPCR and test `round.dynamic` against all
four FPCR modes. Apply the raw-bit/exception contract to comparisons, width
conversions, add/sub/sqrt and multiply/divide. Prove exactly one correct trap
per source operation, including sNaN and boundary cases, and preserve prior
FPSR state. Qualify compiler-rt shared-library links and both runtime profiles.

### Strict comparisons from two raw inputs

The raw-graph implementation handles both widths and all valid
constrained predicates. Guest tests cover both exception behaviors, NaNs,
ordinary boundary values, shared conversion inputs and a pre-comparison O0
observer. Enabled-trap behavior and physical FPSP qualification remain open.

- [ ] Extend graph ownership to both operands without accepting an unsupported
  mixed use of either graph. Pass their integer shadows to a runtime helper;
  never load a signaling NaN into an FP register before the source comparison.
  Preserve one execution of the helper even for a constant predicate or unused
  result. Map all ordered and unordered LLVM predicates from the helper result.
- [ ] Classify both operands in integer code. A quiet comparison raises SNAN for
  a signaling NaN; a signaling comparison also raises invalid for a quiet NaN.
  Check both operand orders, both NaNs and exception priority. Compare signed
  zeros equal, order finite values and infinities correctly, and handle all NaN
  payloads without premature signaling. Preserve FPCR and accumulated flags.
- [ ] Characterize the architecture's comparison condition codes, including
  infinities, signed zeros and NaNs, with direct assembly controls before
  changing FPSR. Test both widths, all predicates, both exception behaviors,
  load/argument/select/PHI graphs, observers before and after, unused results,
  and both optimization modes. Test enabled traps on a physical FPSP platform;
  synthetic operands and handler-visible instruction addresses need separate
  acceptance. Reject unsupported input graphs and do not
  enable FENV_ACCESS on the strength of this slice alone.

### Strict addition and subtraction

An initial raw-input path implements both widths and all static and dynamic
rounding modes. Rational vector and disabled-trap guest tests include caller
FPCR precision modes, NaNs and O0 observation. Enabled-trap delivery and
hardware/FPSP behavior remain unqualified; the checklist remains open.

- [ ] Preserve both operand graphs and static rounding metadata before DAG
  lowering. Use a bit-level result algorithm or prove an equivalent native
  sequence that does not change the caller's FPCR or expose intermediate
  exceptions. Do not load a signaling NaN before the source operation.
- [ ] Independently verify signed zero rules, cancellation, subnormals,
  exponent alignment and sticky bits, every rounding mode, overflow and
  inexact flags, infinities, and NaN selection. Exact subnormal sums of same
  width operands need particular care: their mathematical values are integer
  multiples of the smallest subnormal, but enabled underflow exception behavior
  still needs architectural qualification. Check every operand ordering.
- [ ] Build exact-rational f32/f64 oracles with edge and random vectors. Test
  static modes against conflicting FPCR modes, dynamic modes, existing FPSR
  flags, O0 input observers, unused results, and shared raw graphs. Compare
  direct native controls where applicable, then run the full CodeGen and hard
  guest suites. Track enabled-trap priority, trap-frame operands and physical
  FPSP behavior independently; do not infer these from QEMU accrued flags.

### Strict square root

An initial raw-input path handles both widths, all static and dynamic rounding
modes, and special values. Rational and guest controls include caller FPCR
precision modes and an O0 signaling-NaN observer. Enabled-trap and physical
FPSP qualifications remain open.

- [ ] Preserve the input graph and rounding metadata before DAG lowering.
  Build an integer-square-root reference from exact rationals and use it to
  test all static modes, all dynamic FPCR modes, and all FPCR precisions. A
  nonzero finite binary32 or binary64 input has a normal square root, including
  the smallest input subnormal; prove the exponent bounds in the implementation.
- [ ] Handle signed zero, positive infinity, negative finite/infinite invalid,
  qNaN and sNaN separately without premature FP data movement. Preserve caller
  FPCR and existing FPSR flags, and construct an exact FP0 result without a
  precision-sensitive binary64 reload. Test O0 observers and unused results.
- [ ] Independently verify correct rounding, inexact and invalid status, prior
  flags, payload behavior and operation ordering. Test direct native controls,
  the full guest and CodeGen suites, then separately qualify enabled traps and
  physical FPSP behavior. Do not enable FENV_ACCESS until all strict operations
  and producer/consumer graphs meet the release gates.

### Strict multiplication and division

An initial raw-input path implements both widths, all static and dynamic
rounding modes and special values. Independent rational and guest controls
cover the result and disabled-trap status. Enabled-trap delivery and physical
FPSP behavior remain unqualified; the checklist remains open.

- [ ] Preserve both input graphs and static rounding metadata before DAG
  lowering. Compute the binary32/binary64 result without changing FPCR or
  executing intermediate FP operations that can trap. Use an exact integer
  product or restoring quotient and retain guard, remainder and sticky data
  through subnormal rounding; prove overflow after rounding and tininess before
  rounding separately.
- [ ] Classify zeros, infinities, qNaNs and sNaNs before FP data movement.
  Handle 0/0, infinity/infinity, zero times infinity and division by zero with
  the appropriate single operation's exception. Preserve prior status and FPCR;
  return exact binary64 via extended bits. A synthetic exception's trap frame
  and enabled-trap delivery require their own qualification.
- [ ] Test both widths, operations, signs and all static/dynamic modes against
  an independent exact-rational oracle with extreme exponents and subnormals.
  Include cancellation-independent boundary and tie cases, FPCR precision
  settings, existing status, O0 pre-operation sNaN observers, unused results,
  shared input graphs and direct native controls. Run the full CodeGen and
  hard-runtime guest suites; physical 040/FPSP acceptance stays a release gate.

### Integer-backed strict operation results

Strict i32/u32-to-binary32 results with a direct supported strict consumer can
join these graphs. Lower each conversion to an integer-result helper at the original operation,
using its explicit or dynamic rounding mode and updating FPSR condition codes
as well as exception status. Reuse existing raw-result materialization only at
qualified ABI returns. Components with other FP uses must retain the standalone
conversion path or fail the constrained-operation guard; do not transfer an
intermediate value through FP registers. Guest checks cover signed and unsigned
ties and boundaries in every dynamic FPCR mode and precision, status observers,
an upward static mode and direct return. Integer-to-binary64 producers and
integer-to-binary32 producers connected only through select or PHI were outside
the initial slice. The later raw-root extensions cover those producers and
integer-to-binary64 while retaining rejection of unsupported graph escapes.

Arithmetic, square-root and width-conversion producers can feed supported strict
consumers across branches and loop-carried PHIs without a floating transfer.
O0 guest checks cover an intervening FPSR observer, conflicting static
rounding, branch selection and a loop. Direct operation results and select/PHI
trees containing only strict-operation results can be returned from integer bits
with status preserved. Returns that may include an unprocessed input remain
diagnosed.

- [ ] Support a strict FP operation feeding another strict operation without
  transporting its result through FP registers between the operations. The
  producer must execute exactly once at its original location and return raw
  result bits; preserve its current/accrued status and update condition codes
  before any intervening observer. The consumer then reuses those bits and its
  own rounding metadata. Cache shadows across selects, PHIs and cycles.
- [ ] Initially accept only connected components whose producer results are
  consumed by supported strict operations or bit-preserving copies; reject an
  entire component when a result escapes to an unsupported FP use or ABI return.
  Later qualify raw-result materialization at ABI boundaries independently.
  Do not duplicate calls or replace an observable volatile/atomic access.
- [ ] Test f32 and f64 arithmetic-to-conversion, arithmetic-to-comparison,
  nested operations, signaling NaNs, an FPSR observer between source operations,
  mixed rounding metadata, unused results and unsupported escape controls in
  both optimization modes. Keep enabled-trap and physical FPSP acceptance open.

## Release gates

Each private validation lit site configuration must keep `llvm_obj_root` in
its own private lit-exec directory, so generated test `Output` files do not
land in the shared compiler build or the source tree. Preserve this override
when regenerating the site configuration.

Enable public Clang FENV_ACCESS only after all constrained operations and
dataflow emitted by Clang for this target have correct sequencing, raw
movement and rounding. Qualify enabled CPU exceptions with a control that enters
the expected vector. Track OS signal delivery, exception-frame restart, and
physical 68040 unsupported-data/FPSP handling separately. The canonical shared
build has an eighteen-instance runtime graph. Validate that graph and staged
hard and soft consumers in a coordinated integration candidate before updating
the shared toolchain; the private strict qualification rebuilt the four Linux
M68k tiers separately.

The native FPU `build.rb` can build the `hardware-trap-control` Ninja target
with `M68K_NATIVE_FPU_TARGETS=hardware-trap-control`. Run the executable with
each of `operr` and `inex`, each paired with `masked` and `enabled`. The
control executes `FSQRT(-1)` or extended `1/3` directly and reads back FPCR
before the operation. In masked mode, exit 0 confirms the expected accrued
FPSR flag. In enabled mode, exit 0 means the process received SIGFPE. Exit 77
means the instruction completed and accrued the flag without a signal. Exits
69, 70 and 71 identify signal setup, FPCR and FPSR failures respectively.
Keep this target out of the default masked-exception qualification suite.

In QEMU 11.1.3 user mode, both 68040 and 68060 passed the masked controls and
returned 77 for both enabled controls. The same executable on the 68040
system guest in QEMU 11.1.1 produced the same four outcomes. The guest
recorded ordinary exit status 77 for both enabled cases.

The standalone Hatari control passed on its emulated 68040 and 68060 with
softfloat and JIT disabled. It observes accrued OPERR and INEX with
exceptions masked, then observes vectors 52 and 49 first from
direct instructions and again from LLVM-lowered strict square root and division
linked with the installed hard-float compiler-rt. Each enabled case must reach
the expected handler before returning to its caller. This establishes vector
delivery for those cases in Hatari. OS signal delivery, instruction restart,
and physical 68040 FPSP remain separate qualification work.
[Standalone Hatari control](../utils/m68k/native-fpu/README.md)

## C call argument boundaries (2026-11-14)

The next raw-graph extension preserves ordinary C call arguments using the
existing stack ABI. An unchanged-backend probe of integer-to-f32/f64 bitcasts
already emits integer-only argument stores at both O0 and O2. The current
strict preparation instead rejects the call user before reaching that path.

- [x] Add failing direct, indirect and variadic call tests, including mixed
  strict results, original arguments, selects and repeated arguments.
- [x] Close each accepted graph over every f32/f64 argument of its C calls.
  Require the existing supported producers and users for all of those values.
  Exclude intrinsic/inline-asm calls, operand bundles, musttail and other
  calling conventions. Preserve the original call instruction and attributes.
- [x] Use cached integer shadows for the arguments and bitcast them back only
  at the call boundary, leaving the backend's integer stack stores available.
  Prove no FP moves are introduced at O0/O2 or optimizer/LTO entry.
- [x] Qualify result bits and FPSR at the callee entry, including selected and
  unselected signaling NaNs, two simultaneous FP arguments, repeated uses and
  ordinary FP return paths. Keep call-produced FP inputs outside this slice.
- [x] Run maintained compiler tests and fresh headless guest controls, review,
  push and integrate by rebase, then rebuild shared tools incrementally and
  repeat deployed acceptance before publishing completion.

Private qualification passed 549 M68k CodeGen/MC tests and 41 headless guest
checks: 32 maintained hard programs plus O0 call/integer-conversion controls,
three soft controls and two programs each under full and thin LTO. Call graph
ownership follows bitcast/select/PHI/freeze users as well as producers.
Standalone i32/u32-to-f32 conversions use integer-returning helpers; the legacy
ordinary-arithmetic fallback cannot bypass rejected call graphs. Call-produced
FP values were outside that slice; the following slice qualifies selected
ordinary C call results. Unsupported call forms and broader FENV/trap gates
remain open.

## Ordinary FP call results (2026-11-14)

Preserve the existing C FP0 result ABI. Capture each supported ordinary C call
with a side-effecting `FMOVEM.X` into a distinct, 4-byte-aligned entry-block
slot immediately after the call. Capture FPCR in the fourth word of that
16-byte slot, then load/decode all words into SSA integers before any later
instruction or loop iteration can reuse the slot. The 12-byte extended image
is copied without data conversion or FPSR changes (M68000 Programmer's
Reference Manual, FMOVEM: https://www.nxp.com/docs/en/reference-manual/M68000PRM.pdf).

The integer-only runtime decoder preserves NaN sign, signaling/quiet class and
available payload bits, retaining a nonzero payload when truncation would
produce infinity. Finite values are rounded to the declared IEEE type using
the captured FPCR mode, including subnormal and overflow boundaries; extraction
preserves the callee's FPSR and does not add arithmetic exceptions. Correctly
typed C ABI returns are the interoperability contract; this is not a promise
about arbitrary invalid FP0 encodings or physical trap delivery.

- [x] Add failing direct/indirect/multiple-call/PHI result regressions.
- [x] Keep original producer calls and their attributes/side effects; replace
  only supported FP uses. Never erase the producer with dead raw graph nodes.
- [x] Qualify the integer decoder with independent exact-integer/Rational
  vectors, native undefined-behavior checks and source-built target runtime.
- [x] Exercise raw sNaN/QNaN/finite returns, callee-side-effect counts, changing
  FPCR after the call, loops, pressure and intervening calls in headless guests.
- [x] Review and qualify privately before rebasing into metachicken and
  incrementally rebuilding the shared compiler/runtime and deployed fixtures.

Call-produced raw values remain outside the quiet-only direct-return guard.
Invoke, musttail, operand bundles and other calling conventions are separate.

Private qualification at `6ff80c09149a` passed 550 LLVM M68k CodeGen/MC and
79 Clang CodeGen regressions, plus 49 headless guest checks: 34 maintained
hard-float programs, four O0 controls, three soft-float controls and four each
under full and ThinLTO. The decoder passed 3,280 independently computed exact
vectors both under native undefined-behavior checks and in the guest. Source
CFI verification covered 32 assembly functions, 703 reachable instruction PCs
and 46 C helper functions. All four qualification guests were reaped.

The LTO checks exposed #314: native-FPU preparation must retain effective
per-function CPU/features when Clang processes LLVM IR whose settings exist
only in its live target machine. Preserve missing attributes independently
for native-FPU definitions, including ordinary producers, while leaving every
explicit attribute intact. This scopes the fix to prepared native-FPU IR;
unprepared raw bitcode still requires its own target configuration. Full and
ThinLTO now link and execute the call-result fixtures without consumer flags
that mask the lost configuration.

Deployed qualification at `fc0c8d0309d9` passed 1,030 maintained regressions,
the eighteen-instance Ninja runtime graph and eighteen driver runtime queries,
and all 49 fresh shared-toolchain guest checks. Four guests were reaped. The
source-built hard-float archive contains 79 function FDEs across fourteen
relevant members, including the new integer-only result decoder. The broader
FENV_ACCESS, unsupported call forms, enabled exception delivery and physical
FPSP acceptance gates remain open; this slice does not enable them.

## Integer-to-binary64 raw graphs (2026-11-14)

Extend the existing integer-backed strict-conversion design to signed and
unsigned i32-to-binary64 roots. Every input is exact in binary64 regardless
of rounding mode or FPCR precision. Integer-returning runtime helpers construct
the result bits, clear current exception status, preserve accrued flags and
quotient, and set the result condition codes. Reuse the existing graph ownership,
integer SSA transport, strict consumers and qualified quiet ABI return path.
Keep the existing standalone fallback for ordinary arithmetic, but never use it
to bypass rejection of an unsupported C call graph. No frontend mode, hard-float
ABI change or archived consumer source change is required.

- [x] Add failing direct/store/call/select/PHI/strict-consumer compiler tests
  and a rejected non-C double-call control.
- [x] Extend graph roots and integer helper emission to binary64; construct
  exact bits without host FP math, keeping original operation sequencing.
- [x] Check signed/unsigned boundary and deterministic random inputs against
  exact Ruby integer vectors and native undefined-behavior instrumentation.
- [x] Exercise graph result bits, before/after FPSR, FPCR precision/modes,
  original call counts, loops, unused conversions and direct returns in guests
  at O0/O2 and full/ThinLTO.
- [x] Review and privately qualify; push/rebase into metachicken, incrementally
  update the eighteen-runtime shared toolchain and repeat deployed acceptance.

Private qualification at `d7b80024523a` passed 552 LLVM M68k CodeGen/MC
and 79 Clang CodeGen tests, a GCC UBSan harness for 279 exact signed/unsigned
input pairs, and 53 headless guest checks (40 hard including five O0 controls,
three soft, five full-LTO and five ThinLTO). The new guest exercises all six
static/dynamic rounding metadata values under four FPCR modes and three
precision settings. It checks exact result bits, conversion status and
condition codes, FPCR preservation, calls, PHIs/selects, loop-carried values,
unused conversions and raw FP0 return images. All four guests were reaped.

This exposed #315 in the already-shipped binary32 path: a PHI used only by a
terminal bitcast/store/return could first acquire an integer shadow after the
deferred-PHI fill phase. Materialize every terminal-copy shadow before filling
those edges, preserving the existing cache, sequencing and later erasure.
Verifier-backed O0/O2 tests cover both widths and cyclic raw graphs; the
binary64 guest includes a loop-carried terminal PHI. Source CFI checks cover
32 assembly functions/703 instruction PCs and 48 C helpers. The independently
inspected installed archive has 81 function FDEs in fifteen relevant members.

Shared qualification at `e339f8e5fa00` passed 1,032 maintained regressions,
all eighteen runtime targets and driver queries, and the same 53 fresh guest
checks with all four guests reaped. Source-built archive CFI checks passed.
Broader FENV_ACCESS, unsupported graph/call forms and physical trap/FPSP
acceptance remain separate gates.

## Raw sign operations (2026-11-15)

Extend the existing integer SSA graph to scalar f32/f64 `fneg`, `llvm.fabs`
and `llvm.copysign`. LangRef's NaN representation rules define these as bit
operations preserving quiet/signaling class and payload. Use integer XOR,
AND and OR on the sign bit, with no FP transfer or FPSR/FPCR change. Own both
copysign operands, follow these operations through forward call closure, and
retain the unsupported-call fallback guard. A transformed value is eligible
for the existing quiet-only return path only when its magnitude is already
proven quiet; a copysign sign source need not be quiet. Reject operand bundles,
unsupported widths and unsupported uses instead of dropping semantics.

- [x] Add failing negation/absolute/copy-sign compiler tests at both widths,
  plus forward-closure, mixed-graph and rejected raw-return controls.
- [x] Extend raw graph collection, integer emission and quiet classification;
  preserve existing soft/NeXT/default paths without a runtime ABI change.
- [x] Run headless O0/O2/full/ThinLTO fixtures with signed zeros, subnormals,
  infinities, quiet/signaling NaN payloads and unchanged status before strict
  consumption, including branches, PHIs, C calls and quiet-result returns.
- [x] Review, push/rebase, update the shared eighteen-runtime toolchain and
  repeat maintained regressions and deployed acceptance.

Private qualification at `477f44994cbf` passed 554 M68k CodeGen/MC tests,
79 Clang CodeGen tests and 57 headless guest checks: 42 hard including six O0
controls, three soft and six each under full/ThinLTO. The sign fixture covers
literal positive/negative representations of eleven value classes, six sign
sources, all four FPCR rounding modes and three precision settings. Assembly
observers check exact incoming bits and FPSR before FP transfers. The return
checks cover exact finite and quiet-NaN magnitudes, both original NaN classes,
raw signaling-NaN sign sources, extended FP0 images and precise status. All
four guests were reaped. Runtime sources and ABI remain unchanged.

Deployed qualification at `2a5d0d2154d2` passed 1,034 maintained regressions,
all eighteen runtime targets and discovery queries, and 57 fresh shared guest
checks. All four guests were reaped. Remaining strict-IR limits include
conversions outside i32, constrained FMA/remainder, unsupported call forms,
unproven-quiet returns and observable f64/underaligned f32 memory accesses.
Frontend FENV_ACCESS and physical exception/FPSP acceptance remain separate.

## Signed/unsigned 64-bit integer conversions (2026-11-15)

Extend the existing raw ABI to all eight i64/u64-to-f32/f64 and f32/f64-to-i64/u64
strict conversions. Keep source values and results in integer SSA and reuse
existing graph ownership, sign transforms and quiet-result returns. Integer
inputs arrive as two i32 words; integer outputs use the existing i64 D0/D1 ABI.

The independently testable integer kernels return result bits plus status:
`__m68k_i64_to_fp_bits(value, width, mode, is_signed, &inexact)` and
`__m68k_fp_to_i64_bits(bits, width, is_unsigned, &flags)`. Width is 32 or 64;
rounding modes are zero=0, nearest-even=1, positive=2, negative=3, nearest-away=4.
The first kernel rounds directly once to the requested precision, never via
double. The second truncates toward zero and checks bounds on that integer,
including signed minimum and negative fractions truncating to unsigned zero.
Its flags are exact=0, inexact=1, invalid=2 or signaling-NaN=4; invalid returns
zero, matching the existing runtime convention. Avoid shifts by 64, signed
overflow, host FP operations and runtime-helper recursion.

Runtime wrappers read dynamic FPCR mode when needed, raise/clear current status
with maintained helpers, preserve accrued flags/quotient and FPCR, and set FP
result condition codes for integer-to-FP operations. Kernels have no FP state
access; wrappers are kept separate for native UBSan verification. Enabled traps
and physical FPSP remain unqualified, and frontend FENV_ACCESS remains disabled.

- [x] Write failing compiler tests for all eight conversions and unsupported
  escape controls. Keep rejecting widths outside the explicitly supported set.
- [x] Implement/test the pure kernels and header in `hard-float-int64.c/.h`
  with a Luna xhigh agent; root owns LLVM integration and runtime wrappers.
- [x] Independently verify boundaries, ties, random inputs, NaN classes and
  overflow with exact Ruby integer/Rational vectors and native UBSan tests.
- [x] Build/install the runtime from source and qualify O0/O2/full/ThinLTO
  status, FPCR modes/precision, calls, stores and quiet returns in guests.
- [x] Review specification and code quality, push/rebase, incrementally update
  the shared eighteen-runtime toolchain and repeat deployed acceptance.

Private qualification at `fdbc52552632` passed 556 M68k CodeGen/MC and
79 Clang CodeGen tests, plus 6,000 integer-to-FP and 1,512 FP-to-integer exact
vectors under GCC and Clang UBSan and through the source-built runtime in a
headless M68k guest. The maintained conversion/status/ABI fixtures passed
65 further guest checks: 46 hard including eight O0 controls, three soft and
eight each under full/ThinLTO. They cover all eight casts, six rounding
metadata choices, four FPCR modes, three precision settings, current/accrued
status and condition codes, raw inputs, FP arguments and quiet FP0 return
images, unused operations, connected conversions, selects and PHIs. Both
kernel and fixture specification/code-quality reviews passed. All owned
guests were reaped; generated smoke media were retired with hashes retained.
Source CFI verification covered 32 assembly functions/703 instruction PCs
and 58 C helpers; the installed archive has 91 function FDEs in seventeen
relevant members. Wider unsupported types and graph escapes still diagnose.

Deployed qualification at `36cd153d6913` passed 1,036 maintained regressions,
all eighteen runtime targets and discovery queries, and 65 fresh shared guest
checks. All four guests were reaped. The source-built installed hard runtime
contains the new helpers and passes the same seventeen-member/91-FDE check.
Remaining conversion gaps include narrow i8/i16 forms and unsupported wider
types. Constrained FMA/remainder, unsupported call/return graphs, observable
f64 or underaligned f32 memory, frontend FENV_ACCESS and physical trap/FPSP
acceptance remain separate gates.

## Narrow integer conversions (2026-11-15)

Continue the existing raw conversion ABI for scalar integer widths 1 through
32; retain the separately qualified i64 path and reject other wider types.
Sign-extend signed inputs and zero-extend unsigned inputs to i32 before using
the existing f32/f64 helpers. In particular, signed i1 true represents -1.
For FP-to-narrow casts, perform the existing i32 signed/unsigned conversion
then truncate the integer result. SelectionDAG's strict `PromoteIntRes_FP_TO_XINT`
uses this promotion pattern and considers out-of-range original results
undefined; do not invent a new narrow-width invalid-status kernel or promise
portable integer results outside the destination range. Preserve strict
sequencing, metadata, raw ownership and unsupported escape diagnostics.

- [x] Add failing O0/O2 compiler tests covering i1/i7/i8/i16/i24/i31, both
  signednesses, both FP widths and both directions; retain wider/vector and
  unsupported graph rejection controls.
- [x] Implement the minimal input extension/result truncation in the raw pass,
  with existing i32/i64 behavior and the runtime ABI unchanged.
- [x] Qualify exact defined-range bits, rounding, current/accrued status,
  condition codes and FPCR through integer-interface O0/O2/full/ThinLTO guests.
- [x] Review specification and code quality; push/rebase, incrementally update
  the shared tools and repeat maintained regression/runtime/guest acceptance.

Private qualification at `649a19fd0220` passed 558 M68k CodeGen/MC tests,
79 Clang tests and 69 headless guest checks: 48 hard including nine O0 controls,
three soft and nine each under full/ThinLTO. The integer-interface fixture
covers i1/i7/i8/i16/i24/i31 in both directions, both signednesses and FP formats,
six metadata modes, four FPCR modes and three precision settings. It verifies
exact defined-range bits, current/accrued status, condition codes, FPCR,
unused operations and connected select/PHI/roundtrip graphs. Directed O0/O2
assembly checks distinguish sign/zero extension and narrowing; isolated
assembly mutations fail those checks. Separate core and fixture specification
and quality reviews passed. All four guests were reaped, source was clean and
compiler/runtime input hashes were stable. Existing runtime sources and ABI
are unchanged; coherent private link inputs were preserved before promotion.

Deployed qualification at `f58f01141e46` passed 1,038 maintained regressions,
all eighteen runtime targets/discovery queries and 69 fresh shared guest
checks. All four guests were reaped. The unchanged source-built hard-float
runtime passed the seventeen-member/91-function-FDE check. Scalar integer
widths 1 through 32 and exactly 64 are covered by the supported conversion
paths; other wider/vector types still diagnose. Constrained FMA/remainder,
unsupported call/return graphs and observable f64/underaligned f32 accesses,
frontend FENV_ACCESS and physical trap/FPSP acceptance remain separate gates.

## Strict scalar remainder (2026-11-15)

Extend the approved integer-backed raw architecture to f32/f64 constrained
`frem` with strict exception behavior. LangRef defines truncating-quotient
remainder with the dividend's sign; its rounding metadata has no effect because
the result is exact. Do not substitute a nearest-quotient remainder or use
unsupported 68040 FMOD/FREM instructions.

Use a pure integer bit kernel plus separate status wrappers. Normalize finite
significands, compute their modulus with bounded shift/subtract steps across
the exponent difference, and encode the exact normal/subnormal result or
signed zero. No host FP operation, division helper recursion, or unbounded
shift is allowed. Handle finite dividend/infinite divisor and zero dividend
exactly. Propagate/quiet NaNs using the existing sNaN-left, sNaN-right,
qNaN-left, qNaN-right priority; raise SNAN once when needed. Infinite dividend
or zero divisor without a NaN yields canonical quiet NaN and invalid, without
divide-by-zero. Exact finite results clear current status without introducing
inexact/underflow, preserve accrued flags and FPCR, and set result condition
codes through maintained helpers. Physical enabled-trap behavior remains
unqualified, as in the existing arithmetic paths.

- [x] Add failing compiler tests for both widths, terminal/call/quiet return,
  shared/select/PHI graphs and unsupported strictness/type/escape controls.
- [x] Implement and independently test the pure kernel and status wrappers;
  extend maintained compiler-rt targets and source unwind verification.
- [x] Extend only the supported raw pass paths, retaining all existing gates.
- [x] Compare exact Ruby Rational vectors and native UBSan results; build the
  runtime from source and run O0/O2/full/ThinLTO status/ABI guests including
  signed zeros, subnormals, exponent extremes, NaN classes and invalid cases.
- [x] Review core and fixtures, push every commit, rebase integrate and qualify
  the shared eighteen-runtime toolchain before publishing completion.

Private qualification at `0232eff7f51b` passed 560 M68k CodeGen/MC and
79 Clang regressions. An independent Ruby Rational oracle generated 3,072
operand records; their forward and reversed results (6,144 cases) passed
both GCC and Clang UBSan and the source-built target kernel. The maintained
source-built runtime and all 41 hard programs compiled/linked; 77 headless
guest checks passed: 52 hard including eleven O0 controls, three soft and
eleven each under full/ThinLTO. The fixture checks every vector in one baseline
environment and a bounded sample across all six metadata modes, four FPCR modes,
three precision settings and empty/preset accrued flags. It also verifies
unused operations, C arguments, quiet FP0 return/call-result consumption and
distinct reversed-operand PHI/select paths. All four guests were reaped and
tool/runtime input hashes were stable. Independent core and compiler/fixture
specification and quality reviews passed. The pure target kernel has no
undefined helper references. Source CFI checks cover 32 assembly functions,
703 reachable instruction PCs and 61 C functions; the installed private archive
has 94 function FDEs in nineteen relevant members. Its integer runtime sources
were compiled with the prior qualified compiler, through maintained Ninja
build/install targets, into the private resource prefix; no archive was copied
from an older toolchain. Coherent relink inputs were frozen before promotion.

Deployed qualification at `0a0d4601ffd4` passed 1,040 maintained regressions,
all eighteen runtime targets/discovery queries and 77 fresh shared guest checks.
All four guests were reaped. The source-built runtime passed the same
nineteen-member/94-function-FDE check. Helpers were built into the shared
resource archive before updating the compiler. Constrained FMA, unsupported
call/return/memory graphs, frontend FENV_ACCESS and enabled-exception/physical
FPSP acceptance remain open; this remainder work does not enable those gates.

## Volatile binary32 align-2 codegen (2026-11-28)

Extend the hard-float raw graph to word-aligned volatile f32 copies. The
original FP-typed volatile load/store remains in LLVM IR; integer bitcasts feed
the raw graph. M68k SelectionDAG selects one integer longword instruction for
each accepted memory access while reusing its chain and MMO. A tied-register
identity keeps a shared volatile load/copy from collapsing back to a direct FP
use before instruction selection. Keep align-1 rejection and the separate
align-4 atomic path. This codegen check does not establish bus atomicity,
enabled exception delivery or physical 68040/FPSP behavior.

- [x] Add align-2 volatile load-to-conversion and strict-result-to-store cases
  at O0 and the default optimization level. Check one volatile s32 MIR access
  and one `move.l` instruction per access.
- [x] Retain the align-4 volatile and atomic controls and change the negative
  volatile control to align 1; keep atomics at align 4.
- [x] Run the focused tests and `ninja -C /mnt/build/llvm/issue292 -j8
  check-llvm-codegen-m68k`; all 192 M68k CodeGen tests passed in the private
  build. No guest or shared-toolchain validation was performed for this slice.

## Volatile f32 IR type preservation (2026-11-28)

The align-2 strict raw path previously rewrote volatile f32 loads/stores to
volatile i32 in LLVM IR. Preserve the original FP-typed volatile operations
through the M68k IR pass. SelectionDAG may select a raw integer move for the
existing access only with its original MMO and chain; no volatile access is
added, removed, split, or merged. The raw copy identity prevents O2 from
cancelling the bitcast pair when a load feeds both a volatile store and a strict
consumer. Tests check post-pass and O2 IR types, MIR volatility/alignment,
single `move.l` accesses, no FPU transfer, the paired copy/convert shape, and
the preserved align-4 and align-1 controls. Atomics remain on the existing
AtomicExpand path. No hardware bus atomicity or physical 68040/FPSP behavior is
claimed.

Validation in the private `/mnt/build/llvm/issue292` build:

- The focused volatile-access test passes at O0/default codegen, MIR, IR after
  the M68k pass, optimized IR, and the combined atomic-volatile controls.
- `ninja -C /mnt/build/llvm/issue292 -j8 check-llvm-codegen-m68k` passes all
  192 tests; `ninja -C /mnt/build/llvm/issue292 -j8 check-llvm-mc-m68k` passes
  all 369 tests.
- No guest or shared-toolchain validation was performed for this compiler
  lowering repair.

## Strict binary32 fused multiply-add (2026-11-28)

The Linux M68k hard-float raw path now accepts strict constrained f32 FMA when
its three inputs fit the existing bit-preserving graph. It passes raw operand
bits and the explicit LLVM rounding mode to `__m68k_strict_fmasf_raw`; dynamic
rounding reads FPCR in the runtime wrapper. The helper forms the exact product
and sum with integer arithmetic and rounds once. Existing status raisers
preserve accrued FPSR and FPCR, and the result bridge sets condition codes.
Unused results retain the side-effecting helper call. Unsupported graphs remain
fail-closed; frontend FENV_ACCESS is unchanged.

- [x] Add f32 codegen coverage for static/dynamic rounding metadata, chained
  operations, returned/stored/unused results, and rejection of an unsupported
  f64 input graph.
- [x] Add an independent Ruby Rational oracle for all five static modes across
  signed zeros, subnormals, normals, infinities, qNaNs and sNaNs, plus
  deterministic random triples. Include exact fused-versus-unfused and signed
  halfway controls.
- [x] Build the pure integer kernel with host UBSan and in the source-built
  hard-float compiler-rt archive; check kernel bits/flags and guest FPSR/FPCR
  against 39,430 exact vectors and the dynamic FPCR controls.
- [x] Run the focused M68k CodeGen suite and the fresh headless guest; retain
  unsupported forms on the existing fail-closed path.

Private qualification on `work/issue292-strict-fma-f32` passed 194 M68k
CodeGen tests and 39,430 UBSan-checked host oracle comparisons. The source-built
hard-float archive linked the guest fixture; a fresh M68k guest passed all
vectors, current/accrued FPSR checks, unchanged FPCR checks and directed
dynamic-rounding controls. The discriminator
`fma(0x3f800001, 0x3f7ffffe, 0xbf800000)` returns exact `0xa8800000` under all
rounding modes; separate multiply-then-add rounds to zero or `-2^-24`. Enabled
exception delivery and physical 68040/FPSP qualification remain open.

## Strict binary64 fused multiply-add (2026-11-29)

The Linux M68k hard-float raw path now also accepts strict constrained f64 FMA
for the same bit-preserving input graphs. The compiler passes six 32-bit
operand words and the rounding mode to `__m68k_strict_fmadf_raw`; the helper
forms the exact binary64 product and sum in a 50-limb integer workspace, then
rounds once. The binary32 kernel keeps its eight-limb workspace and four
16-bit partial products. Static and dynamic rounding, current/accrued FPSR
status, FPCR preservation, condition codes and unused-result side effects use
the existing runtime protocol. Unsupported input graphs and exception modes
still fail closed. Frontend FENV_ACCESS remains unchanged.

- [x] Add f64 codegen checks for returned, stored, unused, chained, selected,
  loaded, and FP0-returned results at O0 and O2; keep unsupported graphs and
  exception modes on the fail-closed path.
- [x] Extend the Ruby exact Rational oracle to binary64 across all five
  rounding modes, including subnormals, cancellation, ties, NaNs, infinities,
  overflow, underflow and deterministic random triples.
- [x] Build and run the shared f32/f64 integer kernel with host UBSan against
  39,430 exact vectors per format. Run both guest fixtures against a
  source-built hard-float compiler-rt archive and check raw result bits,
  current/accrued FPSR, FPCR preservation, and dynamic rounding controls.
- [x] Pass the focused M68k CodeGen and MC suites and a fresh headless guest
  containing the f32 and f64 runtime fixtures.

Private compiler qualification passed all 195 M68k CodeGen tests and 369 MC
tests. The host UBSan run passed 39,430 vectors for each format. A fresh
headless M68k guest reported success for both f32 and f64 fixtures; the f64
fixture passed its exact vector matrix, status checks and dynamic controls.
The compiler-generated ABI probe also passed the fused-versus-unfused
discriminator, upward rounding, unused overflow status and FPCR preservation.
Enabled exception delivery and physical 68040/FPSP qualification remain open.

## Word-aligned volatile binary64 (2026-11-29)

The backend uses a single longword MOVEM pair for a volatile binary64 load or
store with at least two-byte alignment. The high word occupies a data register
and the low word occupies a non-SP address register, so the mask orders the
words correctly even if their values are identical. The compiler keeps the
original eight-byte volatile memory operand and its chain. This preserves the
access and its order in the generated instruction stream. MOVEM does not
guarantee bus atomicity. Atomic accesses and byte-aligned accesses follow their
separate lowering paths.

All 195 M68k CodeGen tests and 369 MC tests passed. A headless 68040 guest
checked low-word-only use of a volatile load, load/store ordering around a
strict conversion, an identical-word store, and an ordinary strict binary64
round trip. Moving the signaling NaN kept the FPSR status intact until the
conversion consumed it.

## mlibc floating environment (2026-11-29)

[ChickenParts/mlibc 7e8821c7](https://github.com/ChickenParts/mlibc/commit/7e8821c7)
gives hard-float `fenv_t` the 12-byte layout its assembly saves for FPCR, FPSR
and FPIAR. Soft-float retains its four-byte layout and software `fenv`
implementation. Meson/Ninja built both Linux M68k static libraries. The
maintained fenv regression linked statically against each library and passed
under QEMU user mode on a 68040 and 68020, respectively. The hard-float test
checked the guard words after the save and verified restored rounding and
accrued status. The soft-float test checked nearest rounding and rejection of
unsupported rounding and exception requests.

The shared Clang and LLD at `a98a51ea532e` also built and installed both
profiles from source, including the startup files, shared libraries and
dynamic loaders. All four installed static and PIE test executables passed
under QEMU. LLVM MC accepts the original GNU address-register arithmetic,
`%fp` and `@GOT` forms and resolves bare local jumps to PC-relative addressing.
LLD writes the link-time `_DYNAMIC` address at GOT[0] for the single-GOT shared
and PIE outputs, where the loader reads it before applying relocations.

Hard-float `feholdexcept()` now masks all eight FPCR exception enables while
preserving rounding and precision. The regression reads FPCR and FPSR directly
and checks that `fesetenv()` restores the saved environment. Static and PIE
tests passed on QEMU 68040 and 68060 with hard-float mlibc and on 68020 with
soft-float mlibc.
[ChickenParts/mlibc 1a5488b0](https://github.com/ChickenParts/mlibc/commit/1a5488b0)

A direct assembly control in QEMU 11.1.3 user mode read back FPCR with the
operand-error exception enabled, took the square root of negative one and
observed accrued invalid status. Execution continued past the instruction.
That leaves enabled exception delivery and physical 68040/FPSP qualification
open, along with frontend `FENV_ACCESS`.

## Byte-aligned volatile binary64

Linux M68040 and M68060 hard-float raw graphs may load and store a
byte-aligned volatile binary64 using one `MOVEM.L` instruction with the
original eight-byte volatile memory operand. This keeps the value's raw bits,
including signaling NaNs, out of the FPU until the strict operation consumes
them. It does not guarantee a single bus transfer or atomicity: the Motorola
[M68040 manual, section 7.3](https://www.nxp.com/docs/en/data-sheet/M68040UM.pdf)
and [M68060 manual, section 7.6](https://www.nxp.com/docs/en/data-sheet/MC68060UM.pdf)
allow odd data addresses but describe splitting noncacheable misaligned accesses.
Atomic operations retain their separate lowering. Strict byte-aligned
volatile binary32 remains rejected; this slice does not enable FENV_ACCESS.

## Byte-aligned volatile binary32

Linux M68040 and M68060 hard-float raw binary32 graphs now use a chained
target memory node for an odd-address volatile load or store. Instruction
selection emits one integer `MOVE.L` and retains the original four-byte
volatile memory operand. This preserves raw signaling-NaN bits and ordering
until a strict operation consumes the value. The processor may split an
unaligned access into multiple bus transfers; this does not establish MMIO
atomicity. Atomic accesses remain on their existing separate lowering path,
soft-float targets do not use these nodes, and mixed unsupported graphs still
fail closed. The [M68040 manual, section 7.3](https://www.nxp.com/docs/en/data-sheet/M68040UM.pdf)
and [M68060 manual, section 7.6](https://www.nxp.com/docs/en/data-sheet/MC68060UM.pdf)
describe odd-address operands and noncacheable transfer splitting.

This slice does not enable frontend `FENV_ACCESS` or establish enabled-trap,
asynchronous-signal, or physical 68040/FPSP behavior.

## Strict same-format integral rounding

Linux M68040/M68060 hard-float raw graphs support scalar f32 and f64
constrained `ceil`, `floor`, `trunc`, `rint`, `nearbyint`, `round` and
`roundeven` with
`fpexcept.strict`. Fixed-direction operations ignore FPCR rounding;
`rint` and `nearbyint` follow their valid static mode or the current FPCR
mode for `round.dynamic`. The integer bit kernel preserves signed zero and
infinities, quiets signaling NaNs with invalid status, and retains NaN sign
and payload. For nonintegral finite inputs this implementation raises inexact
for `rint`; `nearbyint` and `roundeven` never raise inexact. `ceil`, `floor`,
`trunc`, and `round`
choose the permitted behavior of not raising inexact. Current status,
accrued status, result condition codes, and FPCR use the existing raw-helper
protocol. The calls remain effectful when their result is unused.

Vector and other formats, `fpexcept.ignore`/`fpexcept.maytrap`, operand
bundles and unsupported input or result graphs remain rejected. This does not
change the frontend `FENV_ACCESS` gate or qualify enabled traps, asynchronous
signal observation, physical 68040 unsupported-data exceptions, or FPSP.
The Rational oracle in `strict-round-oracle.rb` covers 17,500 signed f32/f64
vectors and five rounding modes. Source-built hard-float compiler-rt and the
compiler-generated call paths were checked in QEMU user mode on M68040 and
M68060 with disabled traps, including status and FPCR preservation. A C
`FENV_ACCESS` matrix was also emitted by Clang's experimental strict frontend,
optimized with the private M68k pipeline and executed against that runtime.

Clang's experimental strict C frontend emits constrained `round[f]` and
`roundeven[f]` at O0 and O2; their ties are away from zero and to even,
respectively, independent of FPCR. A separate unchanged C inventory found that
`lrint`, `lround`, their long-long forms, `fmod`, `remainder`, `sin`, `log`,
`exp`, `pow`, and `sqrt` are ordinary library calls in this configuration,
even after the O2 pipeline. This inventory does not qualify those libraries'
flags, NaN handling, or ABI.

## Strict integer-result rounding

Linux M68040/M68060 hard-float raw graphs support f32/f64 constrained
`lrint`, `llrint`, `lround`, and `llround` returning i32 or i64 with strict
exception behavior. The first two use their valid static rounding mode or
FPCR for `round.dynamic`; the latter use ties away from zero. The exact
integer-only implementation rounds first and checks the rounded value against
the signed destination range. It raises invalid for NaNs, infinities, and
out-of-range results and inexact for fractional valid inputs, as specified by
the constrained intrinsic overview. An invalid integer result is
unspecified. Current status is replaced and accrued status is retained;
invalid takes precedence over inexact on overflow.

Other formats, result widths, call forms, and unsupported raw graphs remain
outside this path. This does not enable frontend `FENV_ACCESS` or qualify
trap-enabled, asynchronous-signal, or physical 68040/FPSP behavior.
The independent Rational oracle covers 24,720 signed source/result/mode
cases. The compiler-generated O0 and O2 calls and runtime status bridge
passed those vectors on QEMU M68040 and M68060 with traps disabled, including
FPCR and seeded accrued exception state. The runtime CFI checker verifies the
new helper functions along with the existing hard-float runtime.

### Constrained minNum and maxNum

The native Linux hard-float raw graph supports scalar f32 and f64 constrained
`minnum` and `maxnum` with strict exception behavior. These implement IEEE
754-2008: a signaling NaN raises invalid and produces a quiet NaN; a lone quiet
NaN yields the numeric operand. Opposite-signed zeros select negative zero for
minNum and positive zero for maxNum. The separate `minimum` and `maximum`
operations propagate quiet NaNs and remain rejected. Vectors, non-strict
exception modes, and unsupported graphs remain rejected. This does not enable
frontend `FENV_ACCESS` or qualify enabled floating-point traps.

### Mixed raw and quiet FP0 returns

A supported strict graph may return a select or PHI combining a raw operand
with a quiet computed result. Its raw integer shadow is widened to extended
precision by integer operations and loaded into FP0 using static `FMOVEM.X`.
The Motorola 68040 User's Manual section 9.6.2 and 68060 User's Manual section
6.6.2 identify FMOVEM as non-exception-generating and suitable for signaling
NaNs; the M68000 Family Programmer's Reference Manual describes FMOVEM as
performing no conversion or rounding. The 040 and 060 QEMU disabled-trap tests
check extended FP0 bits and FPCR/FPSR, including signaling NaNs. They do not
qualify physical hardware, enabled traps, or operating-system FPSP behavior.

Argument spills are rewritten only for a single, nonescaping entry-block store
of a matching FP argument. Volatile locals and aligned atomic f32 locals retain
their existing raw-load eligibility. Nonescaping slots initialized by integer
arguments or constants also support multiple integer stores. In a function
with a supported strict operation, promotable nonescaping scalar f32/f64
locals with multiple stores are promoted to SSA before raw graph validation.
This covers ordinary loop-carried locals without a premature FP spill; volatile
and address-taken locals are not promoted. Unsupported graphs still fail
closed. Raw returns outside the supported mixed
select/PHI graph remain rejected. The frontend FENV_ACCESS gate is unchanged.

### Strict C local-loop audit

An experimental strict C inventory on M68040 at O0 and O2 covers ordinary
local loops, branches, calls, volatile state and fenv observations. Scalar
nonescaping multi-store loop locals now reach the existing raw PHI lowering.
Original C and IR guests on QEMU 68040/68060 check zero and multiple loop
iterations, signaling-NaN payloads, all FPCR rounding modes, and inexact
observations through both FPSR and `fetestexcept` with traps disabled. The
inventory includes address-taken locals and mixed add/round/raw-return graphs.
Public `FENV_ACCESS` still requires qualifying floating-point traps.

### Reusing an ordinary FP call result

In a supported strict graph, a promotable nonescaping scalar FP local with a
single ordinary C call-result store can be promoted before graph validation.
The same rule covers a temporary storing a constrained operation result, as
in a chain with multiple consumers and intervening calls. The source call
executes once, and FP0 is captured with FMOVEM before later calls can clobber
it. Multiple strict consumers reuse the integer shadow. The capture
slot's padding is initialized before loading its full first word; the decoder
uses only its sign/exponent half. This avoids an incorrect O0 halfword lowering
and does not assume that FMOVEM initializes the padding. Escaped slots and
unsupported call forms or graphs remain rejected. C and IR guest checks on
QEMU 68040/68060 cover finite, quiet and signaling NaNs, repeated arithmetic,
intervening FP0 clobbers, call counts and status with traps disabled. This does
not qualify enabled traps, physical hardware, or FPSP.

### Call-visible strict FP locals

A scalar f32/f64 stack local may be passed by address to ordinary C calls in
an otherwise supported strict graph. The original object and call positions
remain intact; strict-result stores and subsequent scalar loads use same-width
integer bits at their original sites, preserving alignment and alias metadata.
A call may retain and mutate the pointer, including through a later call; no
readonly or nocapture assumption is made. Eligibility requires direct
nonvolatile, nonatomic accesses, supported strict-result stores, lifetime
markers and ordinary C calls taking only the slot pointer. GEP aliases, pointer
returns and stores, operand bundles, and other call forms or producers remain
rejected. QEMU 68040/68060 disabled-trap guests
exercise original C and IR at O0/O2 and optimized IR, including retained-pointer
mutation, intervening reloads, signaling and quiet NaNs, FP0 clobber and status.
This does not enable public FENV_ACCESS or qualify enabled traps or physical
FPSP behavior.

### Nonescaping sign and PHI locals

A nonescaping scalar f32/f64 local with one store of a validated raw sign,
select or PHI graph can be promoted before strict graph lowering. This covers
unchanged C such as `float a = x < 0.0f ? x : -x; return a + 1.0f;` without
materializing the raw value through an FP instruction. An unsupported producer
or escaped local remains rejected; volatile accesses are not promoted. Exact C
and IR guests on QEMU 68040/68060 cover finite values, signed zeros, qNaNs,
sNaNs, signaling comparison status and all FPCR rounding modes with traps
disabled. This is not physical or enabled-trap qualification, and it does not
change the public `FENV_ACCESS` gate.

### Constrained minimum and maximum

The strict raw-graph path also handles scalar binary32 and binary64 IEEE
minimum and maximum. Unlike minNum/maxNum, a quiet NaN propagates when the
other operand is numeric; a signaling NaN is quieted and raises invalid.
Both operations order negative zero below positive zero. Other widths,
vectors, unsupported exception behavior and unqualified raw graphs remain
fail-closed. The integer oracle and QEMU 68040/68060 tests cover both widths,
NaNs, signed zeros, accrued status, and O0/O2; enabled traps and physical FPSP
remain separate gates.

The four new operations use distinct runtime symbols, so an older builtins
archive cannot silently apply minNum/maxNum semantics. The
`strict-minimum-old-runtime.rb` acceptance check requires a pinned older archive
and verifies that linking fails on all four missing symbols.

With this Clang frontend, ordinary C23 `fminimumf` is a libm call; scalar
`__builtin_elementwise_minimum` emits an unconstrained intrinsic even with
experimental `FENV_ACCESS`. Neither path is claimed to use this constrained
lowering. The public frontend gate remains closed.

### Constrained `ldexp`

The hard-float raw graph lowers scalar `ldexp` with a C `int` exponent
through the hard-float `ldexpf` and `ldexp` libm ABI. Only the floating-point
argument is materialized from raw bits. Other exponent widths are diagnosed.
The CodeGen checks cover both widths and a chained strict addition. QEMU
68040 and 68060 comparisons against direct mlibc calls at `-O0` and `-O2`
cover values, rounding modes and accrued flags, including subnormal inputs,
overflow, underflow and NaNs with traps disabled.
