# IA-16 performance work: issues 68–70

Baseline: `b4b503652280`. Consumer: RIPLey `4e8e426`, with its compiler-managed
INT 15h dispatcher and 386 service helper. The three issue descriptions define
the acceptance criteria. Preserve the public ABI, editable interrupt context,
16-bit addressing and 8086 compatibility throughout.

## Independent work

- **#68, segment reloads:** identify repeated ES loads after far pseudo expansion;
  eliminate only loads proven redundant within a basic block. Invalidate facts
  on calls, inline assembly, segment clobbers and overlapping source-register
  writes. Do not infer facts across control-flow joins or equate DS with SS.
- **#69, interrupt traffic:** trace saved-frame/context/forwarding copies through
  IR and machine instructions. Remove avoidable copies or spills at their source;
  retain required full-width, segment, stack and FLAGS preservation. Ordinary
  forwarding must continue to work without a private stack.
- **#70, 386 arithmetic:** compare narrowly selected combines with broader i32
  legalization. Account for operand prefixes and pair-ABI shuffles when judging
  profitability. Do not register GR32 globally or change external call/return
  conventions. Record unprofitable experiments as such.

## Execution and validation

1. Preserve source and baseline assembly/object artifacts under
   `/mnt/build/llvm/perf-68-70/`. Reproduce each issue and establish failing
   reduced tests before changing implementation.
2. Implement in separate owned source areas on `work/ia16-perf-68-70`, with
   serialized Ninja use in the existing candidate build. Review changes before
   integration. Agents do not edit the shared compiler source/configuration.
3. Run compiler/MIR regressions and mixed 8086/386 checks, including aliasing,
   calls, far pointers and full/subregister writes. Exercise O0/O2/Os/Oz as
   relevant and report actual instruction counts, raw/compressed bytes and stack
   demand separately; do not infer physical CPU timing from emulator counts.
4. Rebuild the pinned RIPLey consumer and run its full-register/foreign-stack
   probe, forced-failure control, older-CPU checks, extended/small floppy boots
   and cold ROM boot. Verify service32 and private-stack contracts separately.
5. Commit and push each accepted change. Rebase into `metachicken`, push, then
   incrementally update `/mnt/build/llvm/metachicken-llvm` using maintained Ninja
   targets. Close issues only when their acceptance criteria are met; report
   any remaining limitations explicitly.

No program deadlines, full LLVM rebuilds or consumer-source rewrites are needed
for the initial investigation. Use Ruby for new measurement/runtime scripts.
