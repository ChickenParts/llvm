# IA16 interrupt regressions #329 and #330

Baseline: `30f169685876`. Branch: `work/ia16-interrupt-regressions`.

## Ownership and constraints

Two Luna xhigh implementation agents investigate concurrently. The #329 agent
owns ordinary `EmitIA16IntCall` and register-pressure tests. The #330 agent owns
saved-vector chaining helpers and separate FLAGS tests. Both functions currently
live in `clang/lib/CodeGen/TargetBuiltins/X86.cpp`; changes must stay within their
assigned functions. Additional backend ownership requires coordination.

The coordinator owns Git, private Ninja builds, review and shared publication.
Original ChickenDOS sources and fixtures remain unchanged. Maintained sources
and regression tests live here; only reproducible outputs belong under
`/mnt/build/llvm/interrupt-regressions`. No source repositories or unique evidence
belong under the build root. Use Ruby helpers and headless guests without program
timeouts; verify guest cleanup against the host-visible process list.

## Investigation and acceptance

- [x] #329: reproduce the supplied `set_date` failure with the reported OMF,
      8086, small-model, Oz and Watcom-compatible flags. Establish the failing
      allocation constraint, retain a regression and fix its cause without
      discarding the register-operand optimization globally.
- [x] #329: compile the original reproducer and relevant register-pressure/ABI
      cases across memory models and optimization levels. Check ordinary and
      386-compatible paths and run the maintained interrupt runtime matrix.
- [x] #330: compare the supplied old/new probe evidence and trace FLAGS input,
      target entry, synthetic IRET frame, returned FLAGS and caller restoration.
      Do not assume that a missing push is responsible: the existing chaining
      helper already emits explicit FLAGS transfer instructions.
- [x] #330: qualify local and opaque register images, both input flag states,
      returned arithmetic flags, IF preservation, cleared DF and an unchanged
      stack. Retain a compiler-free DOS control; add no speculative compiler fix.
- [x] Independently review the repair and diagnostics, run the compiler suites, actual
      reported reproducers and adjacent five-model runtime checks on a private
      candidate before updating the consumer compiler.
- [x] Commit and push each tested change; fetch and integrate by rebase onto
      `metachicken`. No merge commits or unsolicited pull requests.
- [x] Incrementally update the shared compiler with its maintained Ninja targets,
      verify exact source revision and runtime discovery, repeat affected
      acceptance, report sanitized evidence and close only qualified issues.

The shared compiler was held at the baseline until private qualification passed.

## #329 private qualification

Greedy's trace identifies a `GR16_ADDR` reload for the DX input immediately
before the second inline asm. BP is reserved and BX/SI/DI are already live as
fixed inputs, leaving no legal address-class register. Both allocators fail;
disabling inlining happens to compile but is not a repair.

The fix stages only BX input in private SS slot 4, freeing BX during operand
preparation. Slot 4 is subsequently overwritten by returned FLAGS. AX, CX,
DX, DI and the private-frame SI address remain tied inputs, and all five GPR
outputs remain SSA values. The seven-word staging image does not grow.
Independent review confirmed the operand counts and slot lifetimes.

Private qualification passed:

* All 75 IA16 Clang CodeGen/driver tests, including the original reproducer
  body on five 8086 memory models and six additional small-model CPU profiles.
* Thirty original-reproducer compile lanes: OMF and ELF, all five models,
  O0/O2/Oz, with machine-instruction verification enabled.
* All 45 maintained interrupt runtime configurations, with nonzero BX input
  `0x0207`, returned BX `0x2222`, distinct returned CF/DF, register/segment
  preservation and stack checks. All owned guests were reaped.
* The full unchanged ChickenDOS COMMAND.COM sources compile and link through
  an external copy of the maintained Ninja configuration. No consumer source
  or source-tree build configuration was modified.

For private Clang lit runs, select the tool with `CLANG=/path/to/bin/clang`;
the `-D clang=...` parameter does not override this suite's configured compiler.
The incorrect shared-tool run was retained as a failing baseline, not counted
as candidate acceptance.

## #329 shared publication

Repair `167903f65bfa` is rebased onto `metachicken`, pushed and built in the
shared compiler. The published tools pass the same 75 Clang tests, 30 repro
compile configurations, full unchanged COMMAND.COM compile/link and all 45
interrupt runtime configurations. All guests were reaped and all 19 target
runtime queries remain valid. Staging BX adds seven bytes to each measured
generic 8086 frame-call wrapper; scalar AX/BX calls and the 386 path are
unchanged. The complete date function is 628 bytes versus 715 bytes with the
available pre-batch compiler; that comparison includes other batch changes.

## #330 investigation and compiler-free control

The original unchanged INT2F probe reproduces the sole AX=1200h difference on
the pinned MS-DOS 6.22 image: `F0094` with the preserved older compiler and
`F0080` with the baseline/current candidate, using the same linker and runtime.
The deterministic synthetic chaining fixture passes O0/O2/Oz and opaque-image
Oz tests for input FLAGS, handler IF/TF, synthetic IRET FLAGS, returned FLAGS
and caller restoration.

A separate LLVM-owned, single-build MS-DOS probe produces both `F0080` and
`F0094` while holding register-frame inputs constant and varying only stack
padding. Only AF/PF vary in the sampled results; CF remains clear. This points
to a layout-dependent DOS result rather than omitted FLAGS transfer.

The maintained diagnostic is in `llvm/utils/ia16/intrchain-runtime`. A separate
NASM-only COM control constructs the exact synthetic IP:CS:FLAGS frame, sets
live FLAGS to `0x0043`, supplies frame FLAGS `0x0243`, fixes the original GPR
and segment inputs and captures returned FLAGS with PUSHF as the first return
instruction. No Clang or LLVM linker participates in this raw control.

Independent coordinator replay on the same DOS image confirms `0x0080` at
actual handler-entry SP `0xFFD2` and `0x0094` at `0xFFD6`. Twelve entry-stack
contexts produce `0x0080`, `0x0084`, `0x0090` and `0x0094`: AF and PF vary,
while CF stays clear in these samples. This establishes that the reported
values can arise without Clang lowering. It correlates the result with stack
context (including memory around SP); it does not identify a particular DOS
instruction or establish SP as the sole changing environmental input.

Both the C diagnostic and raw control pass independent headless guest runs.
The recorded consumer FLAGS snapshot is therefore unsuitable as sole evidence
of a compiler transfer regression. No compiler patch to force a historical
AF/PF value is justified, and the original consumer/fixture remains unchanged.
The deterministic synthetic-handler fixture now accepts matching C/NASM FLAGS
parameters while preserving its original defaults. Its Ruby/Ninja runner
passes 27 headless configurations: direct SS, plain local and opaque SS
pointers at O0/O2/Oz for default `0747 -> 0446`, AF-positive `0757 -> 0456`
and AF-return-set `0747 -> 0456` profiles. The last profile verifies AF changes
from clear on input to set on return, rather than forwarding the input bit.
An initial deliberately mismatched AF input produced exit 83 before the C
parameterization, confirming that the handler-entry assertion detects it.
All 27 final configurations exit 33 and all owned guests are reaped.

Consumer-oracle work is tracked separately in
[ChickenDOS #178](https://github.com/ChickenParts/ChickenDOS/issues/178).
The original source and fixture were not changed by this compiler work.
