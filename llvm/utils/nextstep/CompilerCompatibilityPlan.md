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

## Remaining original floating-point assembly (#162–#164)

Continue with native parser fixes in isolated Luna xhigh worktrees. Reuse the
private build above before updating the shared compiler. Both original
`fp/dpintmach.030.s` and `fp/fixedmach.030.s` have maintained Ninja object
targets in the WindowServer overlay; their complete, unchanged assembly is the
consumer gate for this batch.

- [x] Recognize bare data-register pairs under the existing register-prefix
      policy and contextual Sun syntax (#162). Preserve high:low ordering,
      scalar fallback, symbols in default mode, and CPU restrictions.
- [x] Match complete conditional jump names before removing an optional final
      `s`, and normalize aliases independently of input case (#163). Original
      GAS ignores the extra mnemonic `s`; retain canonical forced-short
      `.b`/`.s` behavior separately.
- [x] Qualify and support original `eorb #16,cc` and `fintd` spellings (#164),
      using the existing CCR and double-format FINT encodings. Do not globally
      reinterpret symbols named `cc`.
- [x] Run combined maintained regressions, unchanged-input checks, both original
      object targets, and the archive attempt. Rebase and push tested code before
      incrementally updating the shared compiler.

The combined batch also fixes #165: all M68000/M68010 relaxable branches stop
at word width, while M68020+ retains long relaxation. The unchanged shared
WindowServer retry still exposes unsuffixed FMOVEM mask spellings in
`pslib/setjmpmach.s`, now tracked separately in #166.

## Original assembly debug records (#161)

Treat object emission and final-link preservation as separate checkpoints.
At the investigation baseline, the generic parser rejected `.stabs` and LLD
dropped input STABS records even though object readers recognized them. Original blacktrap/whitetrap
assembly uses forward-referenced `N_SO` and `N_FUN` values. Original GAS derives
their section ordinal from the eventual symbolic value, despite a zero section
operand in the directive.

- [x] Emit native big-endian Mach-O records with correct strings, section/value
      resolution, local symbol counts, and invalid-input diagnostics.
- [x] Preserve supported assembly records through LLD independently of DWARF
      compile units. Check record order, relocated live-section addresses,
      section ordinals, absolute values, and debug omission controls.
- [x] Qualify dead/folded code handling and any additional record kinds before
      claiming broader STABS support. Object-only success does not satisfy the
      final-link gate; stripping directives or editing sources is not allowed.

## FMOVEM and pointer-target compatibility follow-up (#160/#166)

- [x] Infer unsuffixed Sun FMOVEM format from the control/data mask in either
      operand order. Bound lookahead to one statement and keep EA symbols,
      malformed masks, CPU gates, canonical bytes and round trips covered.
- [x] Add the default-off nonpedantic C/Objective-C flag
      `-fnext-pointer-target-qualifier-compat`, forwarded by the normal driver.
      Check original NXRegisterOps, recursive const/volatile compatibility,
      assignment/call/write diagnostics, pedantic-errors, default C/C++, ABI,
      and historical conditional composite selection.
- [x] Document the bounded type-system scope, including Clang's existing
      erasure of top-level function-parameter qualifiers. Preserve non-CV
      qualifiers; do not claim complete historical GCC behavior.
- [x] Independently review and validate the root-owned batch, rebase it onto
      `metachicken`, and push every commit. Worker branches remain preserved.
- [x] Record the updated shared-toolchain regression run, unchanged original
      object/partial-link acceptance, source hashes, and archive retry.
- [ ] Resolve the genuine original declaration/representation mismatches in
      #167 only after their own qualification and any specific source-change
      authorization. #140/#147/#152 and full WindowServer/guest acceptance stay
      separate open gates.

## C90 and historical GNU declaration qualification (#168–#171)

- [x] Qualify block-scope static declarations against the bundled frontend and
      implement explicit C/Objective-C support without changing default linkage
      diagnostics or accepting nested definitions (#168).
- [x] Correct C90 bare-return severity using WG14 N739; retain diagnostics,
      C99+/C++ behavior and no invented values; run IR and O0/O2 side-effect
      checks (#169).
- [x] Qualify old GNU function qualifiers, accept bounded void callback types
      and preserve direct volatile-void nonreturning declarations without
      attributing indirect purity/noreturn (#170).
- [x] Implement narrow extern-to-const object compatibility; verify readonly
      globals and writes, reject prior definitions and other qualifiers (#171).
- [x] Reuse private/shared builds, independently review, rebase/push four
      commits, run 616 shared regressions and 14 original object targets,
      verify all 339 input hashes and retry the full archive.
- [ ] Resolve the seven blocked archive units and TestMouseRect findings in
      #167 through their own explicit dispositions. Preserve original inputs;
      source fixes need specific authorization. Do not mask missing arguments,
      wrong storage indirection, coordinate representation changes or unresolved
      pointer contracts. Full server/guest and #140/#147/#152 gates stay open.
