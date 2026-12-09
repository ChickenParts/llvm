# IA16 protected-mode far-call stack implementation plan

> **For agentic workers:** Implement in the dedicated `work/issue408` worktree. Keep the existing real-mode `__ia16_farcall32_on_stack` ABI unchanged.

**Goal:** Add a C-only IA16 386+ operation that invokes a same-CPL 16-bit protected-mode far procedure on a runtime-selected SS:ESP and restores the caller's full SS:ESP.

**Architecture:** The new builtin takes a runtime packed selector:offset target, writable stack selector, full 32-bit ESP, source argument words, compile-time word count, and the existing full register image. It enters through a 16-bit IRET frame and returns through a real code-section landing label. A fixed record after the arguments is found through the current SS after RETF; LAR selects 16-bit or 32-bit SS addressing, and a 32-bit LSS restores the caller's selector and full ESP. No data access depends on CS, and no executable bytes are written to a stack.

**Tech Stack:** Clang builtin/Sema/CodeGen, LLVM X86 intrinsic and pseudo lowering, MC emission, LLVM lit tests, IA16 DOS acceptance.

---

### Task 1: Define and test the public call form

**Files:**
- Modify: `clang/lib/Headers/ia16intrin.h`
- Modify: `clang/include/clang/Basic/BuiltinsX86.td`
- Modify: `clang/lib/Sema/SemaX86.cpp`
- Test: `clang/test/Sema/ia16-farcall32-on-pm-stack.c`

- [x] Add the red Sema test proving the installed compiler lacks the operation.
- [ ] Define `__ia16_farcall32_on_pm_stack(target, ss, esp, words, count, regs)` with `esp` as `__ia16_u32` and `count` constant in `[0, 32739]`.
- [ ] Accept dynamic target/selector/ESP/argument/register pointers, permit a null words pointer only for zero count, and reject non-386 functions.
- [ ] Run the focused Sema test and verify dynamic ESP passes while dynamic or oversized count fails.

### Task 2: Stage the operands and prove the IR contract

**Files:**
- Modify: `clang/lib/CodeGen/TargetBuiltins/X86.cpp`
- Modify: `llvm/include/llvm/IR/IntrinsicsX86.td`
- Modify: `llvm/lib/Target/X86/X86ISelLowering.cpp`
- Test: `clang/test/CodeGen/X86/ia16-farcall32-on-pm-stack.c`
- Test: `llvm/test/CodeGen/X86/ia16-farcall32-on-pm-stack.ll`

- [ ] Stage the 36-byte GPR/selector image, runtime ESP, target and far pointers in the IA16 stack address space. Reuse the input FLAGS word in the hidden IRET frame rather than copying it twice.
- [ ] Pass the constant argument count as an immediate to a distinct protected-mode intrinsic.
- [ ] Check that the IR retains the intrinsic call and count without changing `__ia16_farcall32_on_stack`.

### Task 3: Emit protected-mode entry and return

**Files:**
- Modify: `llvm/lib/Target/X86/X86InstrCompiler.td`
- Modify: `llvm/lib/Target/X86/X86InstrInfo.cpp`
- Modify: `llvm/lib/Target/X86/X86MCInstLower.cpp`
- Modify: `llvm/lib/Target/X86/X86IA16FirmwareEmitter.h`
- Modify: `llvm/lib/Target/X86/X86ISelLowering.cpp`
- Test: `llvm/test/CodeGen/X86/ia16-farcall32-on-pm-stack.ll`

- [ ] Keep the return landing code in the actual CS code section; never execute scratch bytes from the stack.
- [ ] Detect the supplied SS descriptor's B bit with LAR and use low-16-bit stack addressing for B=0 or address-size-32 stack addressing for B=1.
- [ ] Load the supplied protected SS:ESP with LSS, copy arguments and the 46-byte bootstrap (36-byte GPR/selector image, six-byte IRET frame, four-byte RETF frame), then use a 16-bit IRET to enter the target with IF/TF clear.
- [ ] Capture return FLAGS before cleanup, save result GPRs/segments, find the 12-byte metadata record after the fixed-count arguments through SS, copy results, and restore caller SS:ESP with 32-bit LSS.
- [ ] Verify selected instruction forms include LSS ESP, LAR, IRET16, and the plain RETF frame, with the real-mode pseudo unchanged.

### Task 4: Document limits and verify the implementation

**Files:**
- Modify: `llvm/docs/IA16Interrupts.md`
- Test: `clang/test/Sema/ia16-farcall32-on-pm-stack.c`
- Test: `clang/test/CodeGen/X86/ia16-farcall32-on-pm-stack.c`
- Test: `llvm/test/CodeGen/X86/ia16-farcall32-on-pm-stack.ll`

- [ ] Document metadata offsets, 46-byte below-ESP bootstrap, argument/metadata bounds, selector validity, same-CPL D=0 target, IF/TF policy, target stack preservation, and no asynchronous reentry.
- [ ] State that B=0 preserves the high ESP sentinel while stack memory uses low SP; B=1 uses full ESP for stack instructions, while ordinary IA16 C argument/local accesses remain limited to 16-bit offsets.
- [ ] Run focused Clang and LLVM lit tests and the DOS acceptance at O0/O2/Oz if the existing protected-mode fixture is available.
- [ ] Report the tested source revision, compiler/resource hashes, exact assembly contract, and any environment or acceptance limitation.
