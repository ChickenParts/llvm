# X86 frame-free far-jump entry32 implementation plan

> Implementation is in the isolated `work/issue380` branch. The 32-bit
> protected entry is ring-0, same-CPL, and initially requires SS.B=1. The
> IA16 real-mode entry is 386+ code in a 16-bit code segment. Neither entry
> reads a caller frame or returns through the incoming stack.

**Goal:** Add C-only, nonreturning entry points that capture a far-JMP machine
state, switch to provider-owned data and stack segments, and pass a read-only
snapshot to ordinary C.

**Architecture:** Use separate Clang attributes and snapshot types for IA16
real mode and protected i386. Both entry sequences are opaque X86 pseudos,
inserted before any C prologue, and use MC emission to save the complete input
state before replacing DS, ES, FS, GS, SS, or ESP. The C body is `noreturn`;
normal function return is rejected. The incoming SS:SP/ESP scratch is
writable, disjoint from the provider storage, and nonwrapping: 48 bytes below
incoming SP in IA16 real mode and 60 bytes below incoming ESP in protected
i386. The caller keeps IF clear from entry through the provider-stack switch.

**Tech Stack:** Clang attributes and Sema, IA16/i386 Clang headers, X86
SelectionDAG pseudos, X86 frame lowering and MC emission, LLVM lit, Ninja,
Ruby, and a headless QEMU 486 guest.

---

## Files and boundaries

- `clang/include/clang/Basic/Attr.td`, `clang/include/clang/Basic/DiagnosticSemaKinds.td`,
  and `clang/include/clang/Sema/SemaX86.h`: declare separate IA16 and i386
  entry attributes and diagnostics.
- `clang/lib/Sema/SemaX86.cpp`: validate 386 ISA, target/code mode, linker
  symbols/selectors, read-only snapshot pointer, `noreturn`, and ordinary
  direct/indirect call rejection.
- `clang/lib/Headers/ia16intrin.h` and
  `clang/lib/Headers/x86interruptintrin.h`: publish 48-byte read-only snapshot
  types with static size/offset assertions.
- `clang/lib/CodeGen/TargetInfo.cpp`: attach the frontend marker and preserve
  the non-callable entry ABI.
- `llvm/lib/Target/X86/X86FrameLowering.cpp` and
  `llvm/lib/Target/X86/X86InstrCompiler.td`: create opaque entry pseudos before
  the C prologue; validate the nonreturning body and provide its snapshot
  pointer argument.
- `llvm/lib/Target/X86/X86AsmPrinter.h`, `X86AsmPrinter.cpp`, and
  `X86MCInstLower.cpp`: emit separate IA16 and protected i386 save/switch
  sequences. Keep them independent from `X86OwnedInterrupt32Emitter` and its
  #382 edits.
- `clang/test/Sema/{ia16-far-jump-entry32,x86-owned-far-jump32}*.c` and
  `clang/test/CodeGen/{ia16-far-jump-entry32,x86-owned-far-jump32}.c`:
  attribute, signature, diagnostics, IR marker, and entry ordering.
- `llvm/test/CodeGen/X86/ia16/far-jump-entry32.ll` and
  `llvm/test/CodeGen/X86/x86-owned-far-jump32.ll`: optimization-independent
  assembly checks for all state captures before segment/stack changes, no
  frame reads, no return sequence, and the exact scratch sizes.
- `llvm/utils/ia16/far-jump-entry32-runtime/`: C-only guest, Ruby/Ninja build,
  headless QEMU runner, GDB oracle, linker script, and acceptance README.
- `llvm/docs/IA16FarJumpEntry32.md` and
  `llvm/docs/X86FarJumpEntry32.md`: public contracts, exact scratch ranges,
  IF policy, and limitations.

## Task 1: Public declarations and failing Sema tests

- [ ] Add one positive and one negative Clang Sema test for each target. The
  positive tests use the exact API spellings below and `const` snapshot
  pointers. Negative cases cover pre-386 IA16, IA16 code mode/model mismatch,
  invalid stack/data symbol or selector, non-void/variadic/returning entries,
  wrong snapshot type, ordinary direct calls, and ordinary indirect calls.
- [ ] Run the new Sema tests against the current Clang and confirm they fail
  because the attributes/types are missing, not because of malformed test
  syntax.
- [ ] Add public types and diagnostics. The shared conceptual layout is 48
  bytes: eight dwords `eax, ebx, ecx, edx, esi, edi, ebp, esp`; six words
  `ds, es, fs, gs, ss, cs`; then a dword `eflags`. Use `const` pointer typedefs
  and IA16 address-space 2 for the real-mode snapshot.
- [ ] Re-run both Sema tests. They must accept only the approved target forms
  and reject all listed invalid uses.

## Task 2: IA16 real-mode entry

- [ ] Add CodeGen and X86 tests first. Require the first state operation to
  capture incoming EFLAGS; preserve every full GPR and all six segments before
  setting provider selectors; use only low SP for 16-bit stack addressing;
  establish provider SS:SP before copying/passing the snapshot; clear FS/GS
  before the C body; emit no RET/RETF/IRET. The expected incoming scratch is
  exactly the number of bytes used by the first instruction sequence, below
  the original SP, writable, disjoint, and nonwrapping.
- [ ] Run these tests and verify failure due to the missing entry attribute
  and pseudo.
- [ ] Implement the IA16 attribute lowering, entry pseudo, and MC sequence.
  Preserve full ESP from the 386 save image while using the low SP for actual
  memory operands. Do not inspect any word as an incoming return address.
- [ ] Run focused Sema, Clang CodeGen, and X86 CodeGen lit tests at O0/O2/Oz
  (where applicable) through the private Ninja build.

## Task 3: Protected i386 entry

- [ ] Add CodeGen and X86 tests first for the same-CPL ring-0 entry. Seed
  distinct client/provider DS and SS bases, verify full EBP/ESP and every GPR,
  DS/ES/FS/GS/SS/CS/EFLAGS capture before changing segments, and verify that
  `mov SS` is adjacent to its ESP update. Require FS/GS=0 before C. Verify no
  interrupt frame, return address, or caller-supplied stack word is read.
- [ ] Run the tests and verify failure specifically because the entry
  attribute/pseudo is missing.
- [ ] Implement a separate protected far-jump entry pseudo and MC emitter.
  Require SS.B=1 in this first slice, a writable nonwrapping scratch range
  below ESP, caller IF=0 through the stack switch, and a provider stack top
  and provider selectors satisfying the C data/stack base contract.
- [ ] Run focused Sema, Clang CodeGen, X86 CodeGen, and existing owned
  interrupt/exception lit targets through Ninja. Do not modify or merge into
  #382's owned interrupt emitter.

## Task 4: Runtime qualification and documentation

- [ ] Build a guest fixture whose caller reaches each entry with a real far
  JMP and no pushed return words. The host GDB oracle seeds full EBP, ESP,
  EBX, EDI, other GPRs, segment selectors, and FLAGS while leaving both
  incoming stacks' canaries intact.
- [ ] Exercise two round trips in each direction. Check snapshot layout and
  read-only access, destination DS/ES/SS:SP/ESP, FS/GS zeroing, DPMI AX/CX/DX/SI
  and EBX/EDI values, full EBP, flags, untouched canaries, and normal DOS
  batch continuation.
- [ ] Use Ruby to generate the guest Ninja build and run the QEMU 486 guest
  headless with explicit `-display none`; never add a timeout. Record exact
  sources, tool binaries, image, guest process ownership, and exit status.
- [ ] Document each attribute's target restrictions, state offsets, incoming
  scratch byte count and bounds, IF precondition, segment-base constraints,
  snapshot lifetime, and the protected SS.B=1 restriction. State that SS.B=0,
  16-bit protected stacks, and wrap/limit handling are deferred to #382.
- [ ] Recompute all hashes, verify guest cleanup from the host process list,
  run relevant Ninja targets, commit the implementation and evidence, and push
  only the validated `work/issue380` branch. Do not modify the shared build or
  open a PR.
