# IA-16 Phase 2 Complete Design: i32 SETCC, 8086 Compat, Far Pointers, Memory Models

## Overview

Four workstreams to bring the IA-16 backend from "compiles simple functions" to "compiles real C programs with full segmented memory support."

## 1. i32 SETCC Type Legalizer Fix

### Problem
`icmp eq i32 %a, %b` infinite-loops in the SelectionDAG type legalizer. The type legalizer's `ExpandIntOp_SETCC` and `PromoteIntRes_SETCC` interact in a cycle: result promotion (i1→i8) creates a new SETCC that gets re-queued for operand expansion, which may recreate nodes needing promotion.

### Solution
Intercept i32 SETCC before the generic type legalizer path. In `X86ISelLowering.cpp`, handle SETCC with i32 operands via Custom operand lowering. When the type legalizer encounters SETCC with expanded (i32→i16 pair) operands, provide a target-specific expansion in `ReplaceNodeResults` or by setting the SETCC i32 operand action.

**Concrete approach:** In `X86TargetLowering::LowerOperation` or via a DAGCombine, detect SETCC with i32 operands in 16-bit mode and manually expand:

For equality (`eq`/`ne`):
```
XOR i16 (a_lo, b_lo) → z_lo
XOR i16 (a_hi, b_hi) → z_hi
OR i16 (z_lo, z_hi) → z
X86ISD::CMP(z, 0) → EFLAGS
X86ISD::SETCC(COND_E/NE, EFLAGS) → i8
```

For ordered comparisons (`slt`, `ult`, etc.):
```
X86ISD::CMP(a_hi, b_hi) → EFLAGS1
X86ISD::SETCC(HI_COND, EFLAGS1) → hi_result
X86ISD::CMP(a_lo, b_lo) → EFLAGS2
X86ISD::SETCC(LO_COND, EFLAGS2) → lo_result
X86ISD::CMP(a_hi, b_hi) → EFLAGS3
X86ISD::SETCC(COND_E, EFLAGS3) → hi_eq
SELECT(hi_eq, lo_result, hi_result) → final
```

This bypasses the generic type legalizer's SETCC expansion entirely for i32 in 16-bit mode.

### Files
- `llvm/lib/Target/X86/X86ISelLowering.cpp` — Custom SETCC lowering for i32 in 16-bit

### Tests
- `llvm/test/CodeGen/X86/ia16/i32-compare.ll` — eq, ne, slt, ult, sle, uge on i32

---

## 2. 8086 Instruction Compatibility

### Problem
The backend emits 80186+/80386+ instructions on 8086 targets:
- `shldw` / `shrdw` (80386+) — from SHL_PARTS expansion via FSHL/FSHR
- `sete` / SETcc (80386+) — from X86ISD::SETCC ISel
- `movzbl` / `movzxbw` (80386+) — from MOVZX patterns

### Solution

#### 2a. Feature Flags
Add CPU feature bits to gate instruction availability:

```tablegen
def Feature186 : SubtargetFeature<"186", "Has186", "true", "80186+ instructions">;
def Feature386 : SubtargetFeature<"386", "Has386", "true", "80386+ instructions">;
```

CPU definitions:
- `8086` / `v20` / `v30`: no features
- `80186`: `[Feature186]`
- `80286`: `[Feature186]`
- `80386`+: `[Feature186, Feature386]` (plus existing features)

Predicates:
```tablegen
def Has186 : Predicate<"Subtarget->has186()">;
def Has386 : Predicate<"Subtarget->has386()">;
def No386  : Predicate<"!Subtarget->has386()">;
```

#### 2b. SHLD/SHRD → shift+or sequence
On 8086, FSHL/FSHR for i16 must not produce SHLD/SHRD. Set `FSHL`/`FSHR` for `MVT::i16` to `Expand` when `!Has386`. The generic expansion produces shift+or+select, which uses only 8086-legal instructions.

#### 2c. SETcc → branch sequence
On 8086, expand `X86ISD::SETCC` in `X86ExpandPseudo.cpp`:
```asm
; sete %al  →
  movw $0, %ax    ; or xorw %ax, %ax
  jne .Lskip
  movw $1, %ax
.Lskip:
```

Add a pseudo `SETCC16_PSEUDO` that expands post-ISel. Gate: `Requires<[In16BitMode, No386]>`.

#### 2d. MOVZX/MOVSX → manual sequence
On 8086, expand MOVZX16rr8 and MOVSX16rr8 in `X86ExpandPseudo.cpp`:
```asm
; movzbw %cl, %ax  →  xorb %ah, %ah; movb %cl, %al
; movsbw %cl, %ax  →  movb %cl, %al; cbw
```

Use pseudos `MOVZX16rr8_PSEUDO` / `MOVSX16rr8_PSEUDO` with `Requires<[In16BitMode, No386]>`.

### Files
- `llvm/lib/Target/X86/X86.td` — Feature186, Feature386
- `llvm/lib/Target/X86/X86Subtarget.h` — has186(), has386() members
- `llvm/lib/Target/X86/X86InstrPredicates.td` — Has186, Has386, No386
- `llvm/lib/Target/X86/X86ISelLowering.cpp` — FSHL/FSHR Expand for !Has386
- `llvm/lib/Target/X86/X86InstrCompiler.td` — SETCC16_PSEUDO, MOVZX16rr8_PSEUDO, MOVSX16rr8_PSEUDO
- `llvm/lib/Target/X86/X86ExpandPseudo.cpp` — pseudo expansion

### Tests
- `llvm/test/CodeGen/X86/ia16/8086-compat.ll` — verify no 186+/386+ instructions for `-mcpu=8086`

---

## 3. Phase 2a Far Pointer Completion

### 3a. `__far` on Function Pointers → AS6

Currently `__far` always maps to AS3. For function pointer types, it should map to AS6 (32-bit code pointer).

**Implementation:** In `clang/lib/Sema/SemaType.cpp` or the attribute handling, when `__far` is applied to a function pointer type, use AS6 instead of AS3. Alternatively, handle this in `clang/lib/Basic/Targets/X86.cpp` by checking the pointee type.

Simpler approach: In Clang's `__far` macro expansion, always use AS3. Then in the backend, distinguish data vs code far pointers by context (call vs load/store). This avoids Sema changes and matches how Watcom/MSVC work (they don't have separate far-data vs far-code address spaces at the C level).

**Decision:** Use AS3 for all `__far` pointers. The backend distinguishes call vs data access by the operation, not the address space. AS6 is reserved for future explicit `__far __code` if needed.

### 3b. Far Call Segment Relocations

Currently `FARCALL16i` emits `segment=0` placeholder. Need proper relocation.

**Implementation:**
- Define `R_IA16_SEG16` relocation in `llvm/include/llvm/BinaryFormat/ELFRelocs/i386.def` (or a new ia16-specific file)
- In the MC layer (`X86MCCodeEmitter`), emit `R_IA16_SEG16` fixup for the segment field of `lcallw`
- In `X86AsmBackend`, handle the fixup kind

### 3c. LES/LDS for Far Pointer Loads

Loading a 32-bit far pointer into seg:offset pair. Currently uses `FAR_LOAD16` (MOV ES + ES:[off]). Add LES/LDS as an optimization.

**Implementation:**
- `LES16rm` / `LDS16rm` instruction patterns in `X86InstrSystem.td` (they already exist as encodings, just need ISel patterns)
- Pattern: `(set GR16:$dst, (load addr:$src))` for far pointer loads where both segment and offset are needed

**Note:** LES/LDS is an optimization over the current MOV+MOV approach. Defer to after the basics work.

### Files
- `clang/lib/Basic/Targets/X86.cpp` — AS3 for all __far (no change needed if already AS3)
- `llvm/include/llvm/BinaryFormat/ELFRelocs/` — R_IA16_SEG16, R_IA16_OFF16
- `llvm/lib/Target/X86/MCTargetDesc/X86MCCodeEmitter.cpp` — segment fixup emission
- `llvm/lib/Target/X86/MCTargetDesc/X86AsmBackend.cpp` — fixup handling

### Tests
- `llvm/test/CodeGen/X86/ia16/far-call.ll` — far function calls with segment relocation
- `llvm/test/MC/X86/ia16-relocs.s` — MC-level relocation emission

---

## 4. Phase 2b Memory Models & LLD

### 4a. `-mmemory-model=` Driver Flag

Clang driver option that controls default pointer sizes:

| Model    | Code Ptr | Data Ptr | Description |
|----------|----------|----------|-------------|
| tiny     | near     | near     | Single 64K segment, .COM |
| small    | near     | near     | Separate code/data, both <64K |
| medium   | far      | near     | Code >64K, data <64K |
| compact  | near     | far      | Code <64K, data >64K |
| large    | far      | far      | Both >64K |

**Implementation:**
- Add `-mmemory-model=` to `clang/include/clang/Driver/Options.td`
- In `IA16TargetInfo`, use the memory model to set default address spaces for pointers
- Default function pointers: near (AS0) for tiny/small/compact, far (AS3) for medium/large
- Default data pointers: near (AS0) for tiny/small/medium, far (AS3) for compact/large

### 4b. SegELF Relocations

Define IA-16 specific ELF relocations:

```
R_IA16_NONE    = 0
R_IA16_16      = 1   // 16-bit absolute offset
R_IA16_SEG16   = 2   // 16-bit segment
R_IA16_OFF16   = 3   // 16-bit offset within segment
R_IA16_PC16    = 4   // 16-bit PC-relative
```

### 4c. LLD IA-16 Target

Minimal LLD support for linking IA-16 ELF objects:

- Register IA-16 as a target in `lld/ELF/Target.cpp`
- Support flat binary output (.COM format — just raw code, no header)
- Support MZ EXE output (DOS header + relocations)
- Handle `R_IA16_*` relocations
- Segment layout: place .text and .data in appropriate segments based on memory model

### Files
- `clang/include/clang/Driver/Options.td` — -mmemory-model=
- `clang/lib/Basic/Targets/X86.h` — memory model enum
- `clang/lib/Basic/Targets/X86.cpp` — default address spaces per model
- `llvm/include/llvm/BinaryFormat/ELFRelocs/IA16.def` — relocation definitions
- `llvm/include/llvm/BinaryFormat/ELF.h` — EM_IA16 machine type
- `lld/ELF/Target.cpp` — IA-16 target registration
- `lld/ELF/Arch/IA16.cpp` — IA-16 specific linking logic

### Tests
- `clang/test/Driver/ia16-memory-model.c` — driver flag parsing
- `lld/test/ELF/ia16-basic.s` — basic linking test
- `lld/test/ELF/ia16-com.s` — .COM flat binary output

---

## Execution Order

1. **i32 SETCC fix** — unblocks all real C code
2. **8086 feature flags** — foundation for instruction compat
3. **8086 instruction compat** (SHLD, SETcc, MOVZX) — correct 8086 output
4. **Far pointer completion** (relocations, LES/LDS)
5. **Memory model driver flag**
6. **SegELF relocations**
7. **LLD IA-16 target**

Steps 1-3 are critical path. Steps 4-7 can be parallelized.
