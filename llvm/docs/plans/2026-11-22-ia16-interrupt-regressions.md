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
- [ ] #330: compare the supplied old/new probe evidence and trace FLAGS input,
      target entry, synthetic IRET frame, returned FLAGS and caller restoration.
      Do not assume that a missing push is responsible: the existing chaining
      helper already emits explicit FLAGS transfer instructions.
- [ ] #330: add a failing compiler/runtime regression for the established cause.
      Qualify local and opaque register images, both input flag states, returned
      arithmetic flags, IF preservation, cleared DF and an unchanged stack.
- [ ] Independently review both fixes, run the focused compiler suites, actual
      reported reproducers and adjacent five-model runtime checks on a private
      candidate before updating the consumer compiler.
- [ ] Commit and push each tested change; fetch and integrate by rebase onto
      `metachicken`. No merge commits or unsolicited pull requests.
- [ ] Incrementally update the shared compiler with its maintained Ninja targets,
      verify exact source revision and runtime discovery, repeat affected
      acceptance, report sanitized evidence and close only qualified issues.

The shared compiler remains at the baseline until private qualification passes.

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

## #330 investigation checkpoint

The original unchanged INT2F probe reproduces the sole AX=1200h difference on
the pinned MS-DOS 6.22 image: `F0094` with the preserved older compiler and
`F0080` with the baseline/current candidate, using the same linker and runtime.
The deterministic synthetic chaining fixture passes O0/O2/Oz and opaque-image
Oz tests for input FLAGS, handler IF/TF, synthetic IRET FLAGS, returned FLAGS
and caller restoration.

A separate LLVM-owned, single-build MS-DOS probe produces both `F0080` and
`F0094` while holding register-frame inputs constant and varying only stack
padding. Only AF/PF vary in the sampled results; CF remains clear. This points
to a layout-dependent DOS result rather than omitted FLAGS transfer. Retain
and independently verify that diagnostic before final issue disposition;
do not force historical flags in Clang or rewrite the consumer fixture.
