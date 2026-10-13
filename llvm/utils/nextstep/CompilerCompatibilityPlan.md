# Original NeXT compiler compatibility implementation plan

Approved scope: implement #153 and #154 inside Clang/LLVM, then attempt the
unchanged NeXT sources again. No source adapter, translated assembly, injected
diagnostic, shadow header, or runtime shim is authorized. The user approved
parallel implementation on 2026-10-13. Native workers use Luna xhigh; a separate
$0.25 Patty review allowance covers this batch.

## Historical C cast-lvalues (#153)

The bundled GCC 1.36 manual (`cc-31.1/cc/doc/gcc.texinfo:2485-2515`) and
`cc/c-typeck.c` establish the intended behavior. Add default-off
`-fgnu-lvalue-casts` for C/Objective-C. Ordinary C/C++ diagnostics remain
unchanged. A cast in a value context remains a normal conversion, not a memory
load through a reinterpreted address.

- [x] Add failing Sema, driver, CodeGen, and execution regressions.
- [x] Require the explicit cast chain to end in a real modifiable object for
      stores; reject non-lvalues and read-only targets. Check addressability
      separately for the documented address-of extension.
- [x] Implement simple assignment using the bundled GCC frontend behavior:
      start with the original RHS, convert inward through each immediate
      operand type, store in the underlying object, then convert the stored
      result outward. The GCC manual describes a different preliminary outer
      conversion; executable `cc/c-typeck.c` is the compatibility reference. Compound assignments and increments compute at the cast
      type with the historical promotions and evaluate the designator once.
- [x] Check nested casts, signedness/width conversions, pointer increments,
      volatile access counts, side effects, pre/post increments, const and
      non-object errors, default-mode errors, and C++ controls.
- [x] Attempt original libdb, WindowServer, and firmware C inputs with this
      explicit flag. Report unrelated declarations and SDK mismatches without
      adding declarations or editing source.

## Native assembler dialect (#154)

Extend the M68k parser for historical fused mnemonic suffixes and Sun operand
syntax. Keep canonical parsing/printing and instruction encodings unchanged.
Any required index-form encoder change needs independent byte/fixup coverage.
Do not introduce a text preprocessing translator.

- [x] Add failing tests for `movew`, `movel`, `movw`, `movl`, `@`, `@+`, `@-`,
      displacement, register/index widths, and actual original branch aliases.
- [x] Preserve canonical controls: `move.w %d1,%d0` encodes `30 01`, and
      `move.l %d0,(%a0)+` encodes `20 c0`.
- [x] Validate CPU gates, invalid operands, expression/fixup behavior, and
      scaled PC-relative indexes against native canonical forms and ISA bytes.
- [x] Compile the original WindowServer bitmap standalone assembly and
      inline-assembly C caller. Inventory standalone/ROM syntax and record
      unsupported instructions/directives; broader firmware builds remain open.

## Build, review, and integration

Reuse the existing private compiler build
`/mnt/build/llvm/ce-arm-validation-20261011`, whose source is
`/mnt/build/llvm/issue85-i386-bswap`. Root owns changes and Ninja jobs there;
workers may run its binaries but cannot compete for its configuration/build.
The baseline is `fd6a3e6e9f42`; all 202 M68k MC tests pass. New feature worktrees
belong below `/mnt/build/llvm/worktrees/`. Do not create duplicate full builds.

- [x] Review each committed worker delta, apply it to the private validation
      branch, and incrementally build `clang`, `llvm-mc`, and needed test tools
      with Ninja. Run maintained llvm-lit and independent raw-source checks.
- [x] Run the bounded Patty review, grade its concrete findings, and record
      actual cost/version. Implementation and tests proceed independently.
- [x] Rebase root-owned integration branches onto `metachicken`, preserving
      contributors' active branches. Commit and push every checkpoint; no PRs.
- [x] After regression and unchanged-input checks pass, update the shared
      source/build incrementally with Ninja. Keep source integrity checks active.
- [ ] Reassess original declaration/SDK/generator gaps and restore only faithful
      original build recipes. Full library, firmware, WindowServer, and guest
      acceptance stay open until their own gates pass.
