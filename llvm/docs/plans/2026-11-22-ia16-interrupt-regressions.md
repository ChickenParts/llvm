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

- [ ] #329: reproduce the supplied `set_date` failure with the reported OMF,
      8086, small-model, Oz and Watcom-compatible flags. Establish the failing
      allocation constraint, retain a regression and fix its cause without
      discarding the register-operand optimization globally.
- [ ] #329: compile the original reproducer and relevant register-pressure/ABI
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
