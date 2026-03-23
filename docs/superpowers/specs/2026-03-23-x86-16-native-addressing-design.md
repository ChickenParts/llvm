# Native 16-bit Addressing Modes for X86 Backend

## Problem

The X86 backend uses GR32 register classes for all addressing modes in 32-bit mode. When the IA-16 target sets `StackPtr=SP` (GR16) and `FramePtr=BP` (GR16), the register allocator produces cross-width copies (SP→EAX, CX→EAX) that `copyPhysReg` cannot handle. This is an architectural mismatch — the ISel addressing modes expect GR32 base registers, but the 16-bit target uses GR16 stack/frame pointers.

Three fix attempts failed:
1. Sub-register extraction in copyPhysReg — downstream MCInst assertion failures
2. Removing i32 from legal types — X86 backend assumes GR32 always available, crashes in legalizer
3. Using ESP/EBP with SlotSize=4 — register class lookup fails for MVT::i16 in EmitCopyFromReg

Root cause: the X86 backend was not designed for true 16-bit register allocation and addressing.

## Solution

Add native 16-bit addressing mode support to the X86 backend. This means new register classes, a new ComplexPattern matcher, new ISel patterns in a dedicated TableGen file, and targeted C++ changes.

## Naming Convention

Internal naming follows the existing `X86_32`/`X86_64` pattern:
- `X86_16` for backend internals
- `In16BitMode` predicate (already exists)
- `is16Bit()` subtarget query (already exists)
- `X86Instr16.td` for new TableGen file

User-facing triple strings unchanged: `ia16`, `i8086`, `i80186`, `i80286`, `v20`, `v30`.

## Register Classes

New register classes in `X86RegisterInfo.td`:

| Class | Registers | Purpose |
|---|---|---|
| `GR16_ADDR_BASE` | BX, BP | Valid base registers in 8086 ModR/M |
| `GR16_ADDR_IDX` | SI, DI | Valid index registers in 8086 ModR/M |
| `GR16_ADDR` | BX, BP, SI, DI | Any register usable in an address operand |
| `GR16_NOSP` | AX, BX, CX, DX, SI, DI, BP | All GR16 except SP |

Frame/stack registers for X86_16:
- `StackPtr = X86::SP` — in GR16 but NOT in any ADDR class (SP cannot appear in ModR/M)
- `FramePtr = X86::BP` — in GR16_ADDR_BASE
- `BasePtr = X86::BX` — in GR16_ADDR_BASE
- `SlotSize = 2`

Callee-saved: SI, DI, BX, BP via `CSR_16` (already defined).

## 16-bit Addressing Mode

### Valid 8086 addressing modes

| Base | Index | Encoding |
|---|---|---|
| BX | SI | `[BX+SI+disp16]` |
| BX | DI | `[BX+DI+disp16]` |
| BP | SI | `[BP+SI+disp16]` |
| BP | DI | `[BP+DI+disp16]` |
| BX | none | `[BX+disp16]` |
| BP | none | `[BP+disp16]` |
| SI | none | `[SI+disp16]` |
| DI | none | `[DI+disp16]` |
| none | none | `[disp16]` (direct) |

AX, CX, DX, SP are never valid as base or index registers.

No scaled index — 8086 has no SIB byte.

### New addr16 operand

Define `addr16` as a ComplexPattern in `X86Instr16.td`:
- Components: `(Base:GR16_ADDR, Index:GR16_ADDR_IDX, Disp:i16imm, Segment:SEGMENT_REG)`
- Segment unused in Phase 1 (near-only model)
- Base must be in `GR16_ADDR_BASE` when Index is present
- Base can be any `GR16_ADDR` when no Index

### selectAddr16() ComplexPattern matcher

New function in `X86ISelDAGToDAG.cpp`:
- Match `FrameIndex` → BP + offset
- Match `GlobalAddress` / `ExternalSymbol` → direct `[disp16]`
- Match `(add GR16_ADDR_BASE, GR16_ADDR_IDX)` → base + index
- Match `(add GR16_ADDR, imm)` → reg + disp
- Match plain `GR16_ADDR` → `[reg + 0]`
- Reject any base/index register not in the allowed classes

## ISel Patterns (X86Instr16.td)

All patterns gated with `Requires<[In16BitMode]>`.

No new instruction definitions needed — existing X86 instructions (MOV16rm, MOV8rm, ADD16rm, etc.) already encode correctly in 16-bit mode. We add new `Pat<>` entries that match `addr16` operands:

**Pattern categories:**

| Category | Examples |
|---|---|
| Integer load/store | MOV8/16 rm/mr/mi with addr16 |
| ALU with memory | ADD/SUB/AND/OR/XOR/CMP 8/16 rm/mr with addr16 |
| LEA | LEA16r with addr16 |
| PUSH/POP memory | PUSH16/POP16 with addr16 |
| Frame slot access | FrameIndex → BP+disp via addr16 |

**Not pattern-matched (expanded by type legalizer):**
- i32 operations → expanded to i16 pairs
- i64 operations → expanded to i16 quads / libcalls
- Float operations → libcalls

## Type Legalization

### Strict 8086 mode (`-mcpu=8086/80186/80286/v20/v30`)

Do NOT register `GR32` as a legal register class. The type legalizer automatically expands `i32`:
- `i32 add/sub` → `i16 add` + `i16 adc/sbb` (carry chains)
- `i32 shift/mul/div` → libcalls
- `i32 load/store` → two `i16` load/stores
- `i32 compare` → compare high word, then low word
- `i32 zext/sext` → pair construction

Guard `addRegisterClass(MVT::i32, &X86::GR32RegClass)` and all i32-specific setup code behind `!is16Bit()`.

### 386-in-16bit-mode (`-mcpu=80386/80486`)

Register GR32 as legal. i32 arithmetic uses 32-bit instructions with `66h` prefix. Addressing still uses `addr16` (GR16). This is the hybrid approach.

## Frame Lowering

StackPtr=SP, FramePtr=BP, SlotSize=2.

**Prologue:** `PUSH16r BP` / `MOV16rr BP,SP` / `SUB16ri SP,N`

**Epilogue:** `MOV16rr SP,BP` / `POP16r BP` / `RET16`

Return address is 2 bytes (near CALL pushes 16-bit IP).

`eliminateFrameIndex()` converts FrameIndex nodes to `BP + offset` using addr16 operands.

Stack growth: -2 for the `TargetFrameLowering` base class.

## C++ Changes Summary

| File | Change |
|---|---|
| `X86RegisterInfo.td` | Add GR16_ADDR_BASE, GR16_ADDR_IDX, GR16_ADDR, GR16_NOSP |
| `X86RegisterInfo.cpp` | StackPtr=SP, FramePtr=BP, SlotSize=2 for X86_16. Fix eliminateFrameIndex for addr16. |
| `X86ISelDAGToDAG.cpp` | Add selectAddr16() ComplexPattern matcher |
| `X86ISelLowering.cpp` | Guard GR32 and i32 setup behind !is16Bit(). FastISel disabled (already done). |
| `X86FrameLowering.cpp` | 16-bit prologue/epilogue ops (partially done). Stack growth -2. |
| `X86ExpandPseudo.cpp` | RET16 expansion (already done) |

**New file:**

| File | Purpose |
|---|---|
| `X86Instr16.td` | addr16 operand, selectAddr16 ComplexPattern decl, all 16-bit ISel Pat entries |

## Implementation Order

Steps 1-3 must land atomically. Step 4 is incremental.

**Step 1:** Register classes + addr16 infrastructure + X86Instr16.td with basic load/store patterns

**Step 2:** Type legalization — guard GR32 behind !is16Bit() for 8086 targets

**Step 3:** Frame lowering — StackPtr=SP, FramePtr=BP, SlotSize=2, eliminateFrameIndex with addr16

**Step 4:** Expand patterns — ALU, LEA, PUSH/POP memory

**Step 5:** Integration testing — boot at -O0, calc-test, QEMU

## Success Criteria

1. `int foo(void) { return 42; }` compiles at -O0 and -O1 with pure 16-bit instructions
2. Inline asm with register constraints (`"a"`, `"Nd"`) compiles without crashes
3. boot-hello (serial output) compiles at -O0 AND -O1, boots in QEMU
4. calc-test (function calls, loops, recursion) compiles and runs correctly
5. No `copyPhysReg` crashes — all registers stay within GR16
6. No 32-bit instruction leakage for `-mcpu=8086`

## Risks

1. **Type legalizer expansion coverage**: LLVM's automatic i32→i16 expansion may not handle all X86-specific patterns. Some custom lowering may be needed.
2. **Pattern completeness**: Missing addr16 patterns will cause "Cannot select" errors. Must be comprehensive.
3. **Existing backend assumptions**: Some X86 backend code may unconditionally reference GR32 registers in ways not guarded by is16Bit(). These will manifest as assertions.
4. **Performance of register allocator**: With only 4 address-capable registers (BX, BP, SI, DI), register pressure is high. Spilling will be frequent.
