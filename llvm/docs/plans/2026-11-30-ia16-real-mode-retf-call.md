# IA16 real-mode RETF call implementation plan

> **For agentic workers:** This work is already authorized by the #379 consumer sign-off. Execute the steps in order and retain the acceptance evidence.

**Goal:** Add a 386+ C-only operation that invokes a packed real-mode far procedure on a supplied `SS:SP`, copies word arguments, and returns through a two-word RETF frame while preserving the existing #376 IRET contract.

**Architecture:** Add `__ia16_farcall32_on_stack(target, ss, sp, words, count, regs)` using `ia16_realmode_regs32_t`. Clang stages the call operands in the existing IA16 SS address space, and the X86 firmware emitter performs the stack switch and return trampoline. The target-visible far frame is exactly IP then CS at `SP-4`; a separate compiler-owned IRET entry frame below it loads requested input FLAGS with IF/TF clear. The RETF continuation's first instruction captures live FLAGS before CLI, CLD, or arithmetic.

**Tech Stack:** Clang TableGen builtins, Sema and CodeGen; LLVM X86 intrinsic lowering, pseudo emission and MC lowering; LLVM lit tests; Ruby/Ninja-driven DOS guest acceptance.

---

## Files and responsibilities

- `clang/include/clang/Basic/BuiltinsX86.td`: builtin spelling and scalar types.
- `clang/include/clang/Headers/ia16intrin.h`: public wrapper and ABI contract.
- `clang/lib/Sema/SemaX86.cpp` plus `clang/include/clang/Basic/DiagnosticSemaKinds.td`: IA16-only, 386+, and constant count validation.
- `clang/lib/CodeGen/TargetBuiltins/X86.cpp`: SS-relative staging record.
- `llvm/include/llvm/IR/IntrinsicsX86.td`, `llvm/lib/Target/X86/X86ISelLowering.cpp`, `llvm/lib/Target/X86/X86InstrCompiler.td`, and `llvm/lib/Target/X86/X86MCInstLower.cpp`: opaque firmware pseudo selection and emission.
- `llvm/lib/Target/X86/X86IA16FirmwareEmitter.h`: stack setup, target entry, RETF capture, output copy, and monitor restoration.
- `clang/test/Sema/ia16-farcall32-on-stack.c` and `clang/test/CodeGen/X86/ia16-farcall32-on-stack.c`: diagnostics and intrinsic staging.
- `llvm/test/CodeGen/X86/ia16-farcall32-on-stack.ll` or an IA16 MIR test: selected pseudo and opcode regression.
- `llvm/utils/ia16/realmode-farcall32-runtime/`: C-only DOS test guest, linker/runner, and debugger oracle for true RETF behavior.
- `llvm/docs/IA16Interrupts.md` and `llvm/docs/IA16ContextTransfer.rst`: user-facing constraints and stack layout.

## Tasks

### 1. Add public API and semantic tests first

- [ ] Add Sema coverage for a valid i386 tiny-model call, runtime count, zero count with null words, constant maximum count, count overflow, non-IA16 target, and non-386 target.
- [ ] Run the focused Clang Sema test and confirm the new builtin is rejected as unknown before implementation.
- [ ] Add the builtin declaration, public wrapper, target/CPU gating, and constant count bound. Keep a dynamic count documented with the same runtime range precondition.
- [ ] Run the focused Clang Sema test and CodeGen test; inspect one generated SS record at O0 and Oz.

### 2. Add isolated X86 lowering and emitter support

- [ ] Add an opaque side-effecting IA16 firmware intrinsic and pseudo for the new operation without changing the #376 intrinsic or frame contract.
- [ ] Extend Clang CodeGen to stage target, SS, SP, count, word pointer, and the 38-byte register image in SS-relative storage.
- [ ] Emit a separate hidden entry IRET frame below the target-visible RETF frame; copy argument words in ascending order; keep all transient segment, stack, and register state inside one pseudo.
- [ ] Make the RETF stub's first emitted instruction `PUSHF`; only then disable interrupts and capture GPR/segment outputs, restore the monitor stack and FLAGS, and clear DF for ordinary C.
- [ ] Verify emitted assembly and MC tests before adding the guest acceptance.

### 3. Qualify true RETF under DOS

- [ ] Add a C-only callee and caller that exercise distinct ordered words, full-width GPR and FS/GS inputs/outputs, arithmetic FLAGS and DF, with IF/TF clear at entry.
- [ ] Run the same guest at `-O0`, `-O2`, and `-Oz`; assert the callee returns with a real `RETF`, returned FLAGS match the immediate post-RETF observation, the monitor `SS:SP` is restored, and two calls complete before normal DOS exit.
- [ ] Include zero arguments with a null word pointer and the negative constant-count diagnostic in the acceptance record.
- [ ] Run focused Clang/LLVM lit tests and the C-only guest under headless QEMU; verify guest ownership and host-visible QEMU cleanup.

### 4. Review and hand off

- [ ] Document scratch bytes, executable suspension, stack bounds/non-overlap, flags policy, and IRQ behavior; distinguish the compiler's IF/TF policy from DPMI 0301h requirements.
- [ ] Verify #376 tests remain unchanged and pass, review the final diff, commit reviewable changes, and push only `work/issue379-farcall32`.
- [ ] Send ChickenDOS the revision, API contract, compiler/resource hashes, build commands, and immutable acceptance evidence path.
