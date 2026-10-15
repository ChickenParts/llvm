# NeXTSTEP register-asm output implementation plan

> For agentic workers: use subagent-driven-development, test-first implementation,
> independent specification and quality review, and verification before completion.

Goal: qualify original NeXT firmware register-declared mixed asm outputs without
editing the original sources. Bryce approved this mode on 2026-10-15.

Architecture: default-off `-fgnu-register-asm-outputs` for C and Objective-C
selects a target-valid register constraint for a scalar output naming a local
variable declared `register`, when both register and memory alternatives are
available. Lower that output by value. Preserve normal defaults, ordinary locals,
memory-only outputs, unrelated inputs, and explicit hard-register variables.
Do not parse mnemonics, infer widths, initialize partial outputs, change global
backend preferences, or inject source changes. Unsupported forms retain normal
diagnostics rather than acquiring an invented constraint.

The original `register int ret; asm("movw sr,%0":"=dm"(ret))` otherwise
lowers as an indirect i32 output. Big-endian memory writes the high word while
`(short)ret` reads the low word. Hardware breakpoints observed saved SR 0x2710
restored as stale 0x8354, clearing supervisor mode before POST. The source only
partially defines an int for the memory alternative: this is a compatibility
gap, not an established strict compiler miscompile. GCC 1.36 source gives
eligible register locals pseudo-register RTL, but no historical compiler
executable has been run and final historical selection is unproven.

## Compiler implementation

- [ ] Add tests first in `clang/test/Driver/gnu-register-asm-outputs.c`,
  `clang/test/CodeGen/gnu-register-asm-outputs.c`, and an Objective-C test.
  Exercise `register int r; asm volatile("movw sr,%0":"=dm"(r));` under
  M68k, assert direct `=d` output with the mode, and indirect `=*dm` without.
  Check negation/last-flag-wins, C/ObjC language guards, memory-only and ordinary
  locals, hard-register variables, read/write constraints and multiple outputs.
- [ ] Record baseline failure with the maintained llvm-lit runner using
  `/mnt/build/llvm/ce-arm-validation-20261011` before implementation.
- [ ] Add a benign default-off CodeGen option in
  `clang/include/clang/Basic/CodeGenOptions.def`, driver/cc1 flags in
  `clang/include/clang/Options/Options.td`, forwarding in
  `clang/lib/Driver/ToolChains/Clang.cpp`, and C/ObjC language guard in
  `clang/lib/Frontend/CompilerInvocation.cpp`. Follow KeepStaticFunctions.
- [ ] Implement constrained output selection in
  `clang/lib/CodeGen/CGStmt.cpp`, using target validation and preserving matching
  input/output semantics. Document the bounded compatibility contract in
  `clang/docs/UsersManual.rst`. Avoid unrelated refactoring.
- [ ] Root builds private clang with Ninja `-j8`, runs focused tests and the
  existing broad NeXT/M68k/MC/linker runner, and inspects low-word SR assembly.
- [ ] Independent spec review, followed by quality review; fix and retest any
  findings. Root commits and immediately pushes the feature branch.

## Original firmware and integration acceptance

- [ ] Adapt the existing Ruby/Ninja no-inline firmware qualifier into a fresh
  `/mnt/build/llvm/next181-register-asm-20261015/` evidence directory. Add only
  the new compiler flag to existing qualified O1/no-inline flags. Run original
  source identity, maintained helper tests, boot, diagnostics, release040 and
  rom-package Ninja targets. Preserve all 60 compiler-input identities and
  unmodified capacity/CRC checks. Record actual sizes, not previous estimates.
- [ ] Prepare fresh candidate and stock guest overlays with the existing Ruby
  helper and pinned QEMU. Feed raw 131072-byte `mon.bin` to `-bios`, never the
  S-record `mon.prom`. Test POST and original disk boot without guest patches
  or deadlines. Record new failures honestly; packaging is not runtime proof.
- [ ] Rebase feature work onto current `github/metachicken`, integrate by
  fast-forward rebase, immediately push metachicken, and incrementally update
  the shared compiler from tested integrated code. No merge or force push.
- [ ] Repeat shared regressions and firmware qualification. Freeze a new handoff
  prefix, preserve all older bundles, update #181/#82/#98 and checked-in results.

No promise that arbitrary partial asm outputs become defined or that clearing
this compatibility gap completes all firmware correctness and runtime work.
