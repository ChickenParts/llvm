# i386 Owned Exception Entry Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add a compiler-owned i386 same-CPL exception entry that stages the CPU error code and exception frame on a provider stack, supports safe GPR/EIP/arithmetic-flag edits, and returns with one error-word discard.

**Architecture:** Add a distinct Clang attribute and state type while retaining the existing foreign-only owned-entry calling convention. Mark the exception variant in LLVM IR and teach X86 MC emission to capture the shifted hardware frame, stage the second C argument, merge allowed edits, discard the error word, and `iretd`. Add a separate C-only DOS/QEMU guest fixture; leave the #374 entry and runtime files unchanged.

**Tech Stack:** Clang C23 attributes and Sema, LLVM IR function attributes, X86 MC emission, lit/FileCheck, Ruby guest harness, Ninja, QEMU 486 and QEMU GDB stub.

---

## Files and responsibilities

- Modify `clang/include/clang/Basic/Attr.td`, `clang/include/clang/Basic/DiagnosticSemaKinds.td`, `clang/include/clang/Sema/SemaX86.h`, `clang/lib/Sema/SemaDeclAttr.cpp`, `clang/lib/Sema/SemaDecl.cpp`, and `clang/lib/Sema/SemaX86.cpp` for the attribute, signature validation, existing foreign-only convention, redeclarations and prohibited combinations.
- Modify `clang/lib/CodeGen/Targets/X86.cpp` to attach separate exception stack/selector/entry IR attributes while preserving the ordinary C body ABI.
- Modify `clang/lib/Headers/x86interruptintrin.h` to declare and assert the new 64-byte state layout without changing the existing type.
- Modify `llvm/lib/Target/X86/X86AsmPrinter.h`, `llvm/lib/Target/X86/X86AsmPrinter.cpp`, and `llvm/lib/Target/X86/X86MCInstLower.cpp` to select a separate error-frame emitter path.
- Add `clang/test/Sema/x86-owned-exception32.c`, `clang/test/Sema/x86-owned-exception32-errors.c`, and `clang/test/CodeGen/X86/x86-owned-exception32.c` for the source contract and emitted function metadata.
- Add `llvm/test/CodeGen/X86/x86-owned-exception32.ll` and `llvm/test/CodeGen/X86/x86-owned-exception32-safety.ll` for frame offsets, argument staging, EIP writeback, the single error discard, and invalid IR rejection.
- Add `llvm/utils/ia16/owned-exception32-runtime/` as an independent C-only guest fixture. Keep `llvm/utils/ia16/owned-interrupt32-runtime/` unchanged as the #374 regression.
- Update `llvm/docs/X86ProtectedInterrupts.md` with the approved public spelling and semantics.

## Task 1: Frontend contract and layout

- [ ] Add `X86OwnedException32` with three operands and matching diagnostics in `Attr.td` and `DiagnosticSemaKinds.td`.
- [ ] Validate freestanding i386 ELF, aligned external stack symbol, nonzero ring-0 selector constants, and exact `void (state *, unsigned int)` signature in `SemaX86.cpp`.
- [ ] Give the exception function the existing foreign-only owned-entry calling convention, reject direct and indirect ordinary calls, reject conflicts with the no-error entry and all other interrupt entries, and apply the existing safety attributes.
- [ ] Define `x86_owned_exception32_state_t` with this exact 64-byte order:

```c
typedef struct x86_owned_exception32_state {
  unsigned int ss, gs, fs, es, ds;
  unsigned int edi, esi, ebp, esp, ebx, edx, ecx, eax;
  unsigned int eip, cs, eflags;
} x86_owned_exception32_state_t;
```

- [ ] Add static size and offset assertions. Keep every declaration and assertion for `x86_owned_interrupt32_state_t` unchanged.
- [ ] Add positive Sema and IR tests for the approved prototype and negative tests for wrong state type, wrong argument count/type, variadic/non-void functions, bad selectors/stack symbols, conflicting attributes, and ordinary calls.
- [ ] Run the focused Clang tests with the local Ninja test target and confirm the new negative tests fail with the intended diagnostics.

## Task 2: Error-frame machine entry and return

- [ ] Attach `x86-owned-exception32-stack-top`, `x86-owned-exception32-data-selector`, and `x86-owned-exception32-stack-selector` to the generated LLVM function without changing the existing `x86-owned-interrupt32-*` attributes.
- [ ] Teach `X86AsmPrinter::emitFunctionBodyStart` to dispatch to an exception emitter only when the exception marker is present; keep the existing marker path byte-for-byte selected for #374.
- [ ] Emit `pushad` and selector snapshots before clobbering registers, retaining original client SS in FS while switching DS/ES/SS to provider values. Read the error code at scratch offset 52; read exception EIP/CS/EFLAGS at offsets 56/60/64.
- [ ] Stage the 64-byte exception state with EIP at state offset 52, CS at 56 and EFLAGS at 60. Pass the state pointer and error code via ordinary i386 stack arguments: state pointer at outgoing `[esp]`, error code at `[esp+4]` before `call`.
- [ ] After C returns, apply seven GPR edits, EIP to hardware-frame offset 56, and arithmetic EFLAGS bits to offset 64. Preserve original selectors, ESP, CS, non-arithmetic flags and error code.
- [ ] Restore client SS and ESP adjacently. Skip the 20-byte selector save area, then run `popad` on the saved GPRs. Skip the four-byte hardware error word after `popad` so `iretd` begins at EIP. Preserve the nonreturning terminal-transfer path.
- [ ] Add LLVM IR/FileCheck coverage for both exception-frame capture and return, plus malformed-marker/signature rejection and safety checks for FS/GS, DF, IF assumptions and stack switching.
- [ ] Build focused Ninja targets and run the new X86 tests plus the unchanged `x86-owned-interrupt32` Clang and LLVM tests.

## Task 3: Documentation and C-only guest qualification

- [ ] Document the new interface in `llvm/docs/X86ProtectedInterrupts.md`, including the 68-byte total client-stack demand, exact state/error semantics, writable client-CS-relative EIP, preserved structural fields, restrictions, and one-word cleanup.
- [ ] Create a separate Ruby/Ninja guest fixture under `llvm/utils/ia16/owned-exception32-runtime/`; all consumer C sources remain C-only and use existing public `x86_lldt` and `x86_context_transfer32` interfaces.
- [ ] Qualify #GP retry: issue invalid `x86_lldt` from C, check selector error code and full captured state, repair the GDT descriptor in the provider handler, return with unchanged EIP, and verify the instruction retries successfully.
- [ ] Qualify #GP redirect: use a known client code offset, set state EIP to that offset, and verify IRETD skips the faulting LLDT and resumes the expected client path.
- [ ] Qualify #SS without guest assembly: stop through QEMU GDB at the compiler-emitted `mov ss` in `x86_context_transfer32`, clear P in the already-loaded target descriptor, continue into the actual hardware #SS, restore P in the C handler, and verify IRETD retries and completes the transfer on the valid target stack.
- [ ] Exercise repeated exceptions, distinct client DS/SS and provider bases, entry and provider stack guards, selector preservation, full GPR/EIP/EFLAGS capture, correct error values, terminal context transfer and DOS cleanup. Include a wrong-error expected-value guest that the host runner rejects.
- [ ] Run positive and negative guest lanes at `-O0`, `-O2` and `-Oz` with explicit headless QEMU display settings; preserve receipts, image hashes, compiler hashes, debugger stops and guest logs under `/mnt/build/llvm/issue375`.
- [ ] Review the generated bytes and GDB stop address before claiming #SS qualification; a software INT at the exception vector is not acceptable evidence.

## Task 4: Regression review and branch handoff

- [ ] Run the focused Clang and LLVM Ninja test targets from a build rooted at `/mnt/build/llvm/issue375`, independent of the shared VAX build.
- [ ] Re-run all existing `x86-owned-interrupt32` Sema, CodeGen, LLVM and retained guest checks to prove #374's no-error ABI is unchanged.
- [ ] Inspect the diff, check `git status`, and commit the reviewed feature on `work/issue375` with the tests actually run in the commit description.
- [ ] Push each commit to the `github` remote branch `work/issue375`; do not rebase, merge, update `metachicken`, alter the shared build, or open a PR in this task.
