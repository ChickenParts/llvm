# IA-16 Open Questions and Known Issues

## What Works (Phase 1 Status)
- C source -> LLVM IR -> ELF object -> flat binary -> boots in QEMU
- Assembly boot sectors assemble, link, and boot correctly
- Simple C programs (inline code, no function calls across compilation units) work at -O1
- 16-bit int, 16-bit pointers, correct data layout
- Near cdecl calling convention (2-byte stack slots, BP+4 for first arg)
- Frame lowering: pushw %bp / movw %sp,%bp / popw %bp / retw
- ELF32/i386 object format with correct 16-bit instruction encoding
- QEMU serial output test harness

## Critical Blockers

### 1. physreg copy crash (complex functions at -O1)
**Symptom:** `Cannot emit physreg copy instruction` in ExpandPostRA
**Cause:** Optimizer uses 32-bit ops (xorl %eax, movzwl, leal) and register allocator tries to copy between GR32 and GR16 register classes, which `copyPhysReg` doesn't handle as a cross-class copy.
**Root cause:** i32 is "legal" in the type legalizer, so the backend freely generates 32-bit instructions. These need 66h prefixes in 16-bit mode (works on 386+) but the register allocator doesn't know how to bridge sizes.
**Fix:** Need i32 type legalization for IA-16 — either promote all i32 operations to use i16 pairs, or teach the register allocator about the sub-register relationship. The GCC IA-16 backend handles this by keeping i32 legal and letting the MC layer handle prefixes — but that requires the whole register file to support both sizes seamlessly.

### 2. -O0 addressing mode assertion
**Symptom:** `Assertion 'RMfield && "invalid 16-bit base register"' failed`
**Cause:** FastISel allocates arbitrary GPRs for memory addressing. 8086 only allows BX, BP, SI, DI as base registers.
**Fix:** Either constrain register allocation for address operands (new GR16_ADDR register class) or disable FastISel for IA-16 and use SelectionDAG ISel at all optimization levels.

### 3. 32-bit instruction leakage at -O1
**Symptom:** movl %esp, %ebp, xorl %eax, leal, movzwl etc. in output
**Impact:** Code works on QEMU (386+ in real mode) but would fail on real 8086
**Fix:** ISA gating via feature predicates, and/or i32 type legalization

## Deferred Issues

### Calling Convention
- i32 return in DX:AX not implemented (needs custom lowering)
- 64-bit return convention not defined
- FastISel arg stores use 32-bit MOV for 16-bit args at -O0

### ISA Gating
- No mechanism to prevent 186+ instructions on 8086
- Feature predicates not wired to instruction definitions

### Debug Info
- DWARF uses ESP/EIP register numbers (shared with SP/IP)
- Stack growth correctly set to -2

### Output Formats
- Only ELF + flat binary via llvm-objcopy/ld.lld works
- COM, MZ, ELKS, ROM output not implemented (Phase 3)
