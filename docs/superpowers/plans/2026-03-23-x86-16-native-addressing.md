# Native 16-bit Addressing Modes Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add native 16-bit register allocation and addressing modes to the X86 backend, eliminating physreg copy crashes and enabling true 8086-compatible code generation.

**Architecture:** Add GR16-based register classes for 8086 addressing (GR16_ADDR_BASE, GR16_ADDR_IDX), a new `addr16` ComplexPattern with `selectAddr16()` matcher, and ISel Pat entries in a new `X86Instr16.td` file. Guard GR32 registration behind `!is16Bit()` for 8086 targets. Steps 1-3 must land atomically.

**Tech Stack:** LLVM TableGen, X86 backend C++, SelectionDAG ISel.

**Spec:** `docs/superpowers/specs/2026-03-23-x86-16-native-addressing-design.md`

---

## File Map

### New files

| File | Responsibility |
|---|---|
| `llvm/lib/Target/X86/X86Instr16.td` | addr16 operand, ComplexPattern declaration, all 16-bit ISel Pat entries |
| `llvm/test/CodeGen/X86/ia16/addr16-basic.ll` | Test addr16 load/store patterns |
| `llvm/test/CodeGen/X86/ia16/addr16-frame.ll` | Test frame slot access via BP+disp |
| `llvm/test/CodeGen/X86/ia16/i32-expand.ll` | Test i32 expansion to i16 pairs |
| `llvm/test/CodeGen/X86/ia16/inline-asm.ll` | Test inline asm with register constraints |

### Modified files

| File | Change |
|---|---|
| `llvm/lib/Target/X86/X86RegisterInfo.td` | Add GR16_ADDR_BASE, GR16_ADDR_IDX, GR16_ADDR, GR16_NOSP register classes |
| `llvm/lib/Target/X86/X86InstrInfo.td` | Include X86Instr16.td |
| `llvm/lib/Target/X86/X86InstrOperands.td` | Add addr16 memory operand type (or define in X86Instr16.td) |
| `llvm/lib/Target/X86/X86InstrFragments.td` | Add addr16 ComplexPattern declaration |
| `llvm/lib/Target/X86/X86ISelDAGToDAG.cpp` | Add selectAddr16() ComplexPattern matcher |
| `llvm/lib/Target/X86/X86ISelLowering.cpp` | Guard GR32 and i32 setup behind !is16Bit() |
| `llvm/lib/Target/X86/X86RegisterInfo.cpp` | Revert to StackPtr=SP, FramePtr=BP, SlotSize=2. Fix eliminateFrameIndex for 16-bit. |
| `llvm/lib/Target/X86/X86FrameLowering.cpp` | Restore stack growth -2 for IA-16 |

---

## Task 1: Add 16-bit address register classes (ATOMIC with Tasks 2-3)

**Files:**
- Modify: `llvm/lib/Target/X86/X86RegisterInfo.td:562-578`

- [ ] **Step 1: Add register classes after GR16 definition**

Find GR16 definition (~line 562). After the existing GR16-related classes, add:

```tablegen
// 16-bit address register classes for 8086 addressing modes.
// 8086 ModR/M only allows BX,BP as base and SI,DI as index.
def GR16_ADDR_BASE : RegisterClass<"X86", [i16], 16, (add BX, BP)>;
def GR16_ADDR_IDX  : RegisterClass<"X86", [i16], 16, (add SI, DI)>;
def GR16_ADDR      : RegisterClass<"X86", [i16], 16, (add BX, BP, SI, DI)>;
def GR16_NOSP      : RegisterClass<"X86", [i16], 16,
                                   (add AX, CX, DX, SI, DI, BX, BP)>;
```

- [ ] **Step 2: Build TableGen to verify**

```bash
ninja -C build_gemini X86CommonTableGen
```
Expected: builds successfully.

- [ ] **Step 3: Commit (part of atomic commit with Tasks 2-3)**

Hold for atomic commit.

---

## Task 2: Add addr16 ComplexPattern and operand (ATOMIC with Tasks 1,3)

**Files:**
- Modify: `llvm/lib/Target/X86/X86InstrFragments.td:498-518`
- Create: `llvm/lib/Target/X86/X86Instr16.td`
- Modify: `llvm/lib/Target/X86/X86InstrInfo.td:95`

- [ ] **Step 1: Add addr16 ComplexPattern declaration**

In `X86InstrFragments.td`, after the existing `addr` ComplexPattern (~line 498), add:

```tablegen
// 16-bit addressing mode for 8086. Same 5-operand format as addr
// (Base, Scale, Index, Disp, Segment) but uses selectAddr16 matcher
// which constrains base to GR16_ADDR and index to GR16_ADDR_IDX.
let WantsParent = true in
def addr16    : ComplexPattern<i16, 5, "selectAddr16">;
```

- [ ] **Step 2: Create X86Instr16.td with memory operand and basic patterns**

Create `llvm/lib/Target/X86/X86Instr16.td`:

```tablegen
//===-- X86Instr16.td - 16-bit x86 instruction patterns ---*- tablegen -*-===//
//
// ISel patterns for 16-bit (IA-16/8086) mode.
// All patterns require In16BitMode predicate.
//
// Uses addr16 ComplexPattern which constrains base registers to
// GR16_ADDR (BX, BP, SI, DI) and index registers to GR16_ADDR_IDX
// (SI, DI), matching 8086 ModR/M encoding rules.
//
//===----------------------------------------------------------------------===//

// 16-bit memory operand using addr16 addressing.
// Same 5-operand format as standard X86MemOperand but matched by
// selectAddr16 instead of selectAddr.
def i16mem16 : Operand<i16> {
  let PrintMethod = "printwordmem";
  let MIOperandInfo = (ops GR16_ADDR, i8imm, GR16_ADDR_IDX, i16imm,
                        SEGMENT_REG);
  let ParserMatchClass = X86Mem16AsmOperand;
  let OperandType = "OPERAND_MEMORY";
  int Size = 16;
}

def i8mem16 : Operand<i16> {
  let PrintMethod = "printbytemem";
  let MIOperandInfo = (ops GR16_ADDR, i8imm, GR16_ADDR_IDX, i16imm,
                        SEGMENT_REG);
  let ParserMatchClass = X86Mem8AsmOperand;
  let OperandType = "OPERAND_MEMORY";
  int Size = 8;
}

//===----------------------------------------------------------------------===//
// Load/Store patterns with 16-bit addressing
//===----------------------------------------------------------------------===//

let Predicates = [In16BitMode] in {

// i16 loads
def : Pat<(i16 (load addr16:$src)),
          (MOV16rm addr16:$src)>;

// i8 loads
def : Pat<(i8 (load addr16:$src)),
          (MOV8rm addr16:$src)>;

// i16 stores
def : Pat<(store (i16 GR16:$src), addr16:$dst),
          (MOV16mr addr16:$dst, GR16:$src)>;

// i8 stores
def : Pat<(store (i8 GR8:$src), addr16:$dst),
          (MOV8mr addr16:$dst, GR8:$src)>;

// i16 store immediate
def : Pat<(store (i16 imm:$src), addr16:$dst),
          (MOV16mi addr16:$dst, imm:$src)>;

// i8 store immediate
def : Pat<(store (i8 imm:$src), addr16:$dst),
          (MOV8mi addr16:$dst, imm:$src)>;

} // Predicates = [In16BitMode]
```

Note: The exact operand definitions may need adjustment based on how the existing X86MemOperand class hierarchy works. The MIOperandInfo must match what selectAddr16() returns.

- [ ] **Step 3: Include X86Instr16.td**

In `X86InstrInfo.td`, after the last include (~line 95, after X86InstrCompiler.td), add:

```tablegen
include "X86Instr16.td"
```

- [ ] **Step 4: Build TableGen**

```bash
ninja -C build_gemini X86CommonTableGen
```

Fix any TableGen errors. The most likely issues are operand type mismatches between addr16 and the existing instruction definitions.

- [ ] **Step 5: Hold for atomic commit**

---

## Task 3: Add selectAddr16() C++ matcher (ATOMIC with Tasks 1-2)

**Files:**
- Modify: `llvm/lib/Target/X86/X86ISelDAGToDAG.cpp:217-219,3020-3054`

- [ ] **Step 1: Declare selectAddr16 in the class**

Find the `selectAddr` declaration (~line 217). Add after it:

```cpp
bool selectAddr16(SDNode *Parent, SDValue N, SDValue &Base,
                  SDValue &Scale, SDValue &Index, SDValue &Disp,
                  SDValue &Segment);
```

- [ ] **Step 2: Implement selectAddr16**

After the existing `selectAddr` implementation (~line 3054), add:

```cpp
bool X86DAGToDAGISel::selectAddr16(SDNode *Parent, SDValue N, SDValue &Base,
                                    SDValue &Scale, SDValue &Index,
                                    SDValue &Disp, SDValue &Segment) {
  // For 16-bit mode, use the standard address matching but then
  // validate the results are compatible with 8086 ModR/M encoding.
  X86ISelAddressMode AM;
  AM.Segment = CurDAG->getRegister(0, MVT::i16);

  SDLoc DL(N);
  MVT VT = N.getSimpleValueType();

  if (matchAddress(N, AM))
    return false;

  // 8086 addressing: no scaled index (Scale must be 1)
  if (AM.Scale > 1)
    return false;

  // Validate base register is in GR16_ADDR
  if (AM.BaseType == X86ISelAddressMode::RegBase &&
      AM.Base_Reg.getNode()) {
    Register BaseReg = cast<RegisterSDNode>(AM.Base_Reg)->getReg();
    if (BaseReg != 0 &&
        BaseReg != X86::BX && BaseReg != X86::BP &&
        BaseReg != X86::SI && BaseReg != X86::DI) {
      // Base register not valid for 8086 addressing
      return false;
    }
  }

  // Validate index register is in GR16_ADDR_IDX
  if (AM.IndexReg.getNode()) {
    Register IdxReg = cast<RegisterSDNode>(AM.IndexReg)->getReg();
    if (IdxReg != 0 && IdxReg != X86::SI && IdxReg != X86::DI) {
      return false;
    }
  }

  getAddressOperands(AM, DL, VT, Base, Scale, Index, Disp, Segment);
  return true;
}
```

Note: This is an approximation. The actual implementation may need to handle FrameIndex nodes differently (converting them to BP+offset), and may need to force the register allocator to place address values in GR16_ADDR registers. The `matchAddress` function works with the X86ISelAddressMode which uses virtual registers — the physical register validation may need to happen at a different stage. Adjust during implementation based on actual behavior.

- [ ] **Step 3: Build and run basic test**

```bash
ninja -C build_gemini llc
echo 'define i16 @load(ptr %p) { %v = load i16, ptr %p ret i16 %v }' | \
  build_gemini/bin/llc -mtriple=ia16-none-elf -mcpu=8086 -o -
```

Expected: either produces 16-bit load instruction or fails with a specific "cannot select" error (which we fix in subsequent steps).

- [ ] **Step 4: Atomic commit of Tasks 1-3**

```bash
git add llvm/lib/Target/X86/X86RegisterInfo.td \
        llvm/lib/Target/X86/X86InstrFragments.td \
        llvm/lib/Target/X86/X86Instr16.td \
        llvm/lib/Target/X86/X86InstrInfo.td \
        llvm/lib/Target/X86/X86ISelDAGToDAG.cpp
git commit -m "feat(x86-16): add native 16-bit addressing mode infrastructure

Add register classes for 8086 addressing (GR16_ADDR_BASE: BX/BP,
GR16_ADDR_IDX: SI/DI, GR16_ADDR: BX/BP/SI/DI).

Add addr16 ComplexPattern with selectAddr16() matcher that validates
base/index registers against 8086 ModR/M encoding rules.

Create X86Instr16.td with basic load/store patterns using addr16.

This is the foundation for true 8086-compatible code generation
without cross-width register copy crashes."
```

---

## Task 4: Type legalization — make i32 illegal for 8086

**Files:**
- Modify: `llvm/lib/Target/X86/X86ISelLowering.cpp:180-211`

- [ ] **Step 1: Guard GR32 registration**

At line 183, change:

```cpp
addRegisterClass(MVT::i32, &X86::GR32RegClass);
```

to:

```cpp
if (!Subtarget.is16Bit()) {
  addRegisterClass(MVT::i32, &X86::GR32RegClass);
}
```

- [ ] **Step 2: Guard i32-specific setup code**

Lines 191-196 have truncstore actions for i32. Lines 207-211 have i32 absolute value actions. Search the constructor for ALL operations that reference `MVT::i32` and are NOT inside an `is64Bit()` guard. Each one needs a `!is16Bit()` guard. This is the ~50 lines of code mentioned in the spec.

Key areas to guard (search for `MVT::i32` in the constructor):
- Truncstore actions (line 191)
- setCondCodeAction for i32
- Abs/min/max for i32
- Any setOperationAction for i32 types

Wrap each in `if (!Subtarget.is16Bit()) { ... }`.

**IMPORTANT:** Some i32 setup is needed even in 16-bit mode if the operation can be expanded. Only guard the ones that assume GR32 is a legal register class. Operations marked as `Expand` or `LibCall` are fine.

- [ ] **Step 3: Build and test**

```bash
ninja -C build_gemini clang
echo 'int foo(void) { return 42; }' | build_gemini/bin/clang --target=ia16-none-elf -O0 -S -o - -xc -
```

Expected: either compiles or fails with a specific "Cannot select" error (not a physreg copy crash or register class assertion).

- [ ] **Step 4: Commit**

```bash
git commit -m "feat(x86-16): make i32 illegal for 8086 targets

Guard GR32 registration and i32-specific operation setup behind
!is16Bit() for 8086 targets. The type legalizer will automatically
expand i32 operations to i16 pairs (add-with-carry, shift loops,
libcalls for multiply/divide)."
```

---

## Task 5: Frame lowering with native 16-bit registers

**Files:**
- Modify: `llvm/lib/Target/X86/X86RegisterInfo.cpp:82-86`
- Modify: `llvm/lib/Target/X86/X86RegisterInfo.cpp:874-982` (eliminateFrameIndex)
- Modify: `llvm/lib/Target/X86/X86FrameLowering.cpp:52`

- [ ] **Step 1: Set StackPtr=SP, FramePtr=BP, SlotSize=2**

In X86RegisterInfo.cpp, the IsIA16 block (~line 82) should be:

```cpp
} else if (IsIA16) {
  SlotSize = 2;
  StackPtr = X86::SP;
  FramePtr = X86::BP;
  BasePtr = X86::BX;
}
```

- [ ] **Step 2: Fix eliminateFrameIndex for 16-bit**

In `eliminateFrameIndex` (~line 874), when replacing frame index operands, emit 16-bit addressing:

Find where the base register is set (around line 917-923). Add an is16Bit path:

```cpp
if (MI.getOperand(FIOperandNum).isFI()) {
  // For 16-bit mode, use BP as the frame base in addr16 format
  if (IsIA16) {
    MI.getOperand(FIOperandNum).ChangeToRegister(X86::BP, false);
  } else {
    // existing 32/64-bit logic
  }
}
```

The displacement operand (FIOperandNum+3) needs to be set as an i16 immediate rather than i32. Check if this requires changes or if the existing code handles it.

- [ ] **Step 3: Fix stack growth in FrameLowering**

In X86FrameLowering.cpp constructor (~line 52):

```cpp
STI.is64Bit() ? -8 : (STI.isIA16() ? -2 : -4)
```

- [ ] **Step 4: Build and test the critical case**

```bash
ninja -C build_gemini clang
# The case that previously crashed with physreg copy:
cat << 'EOF' | build_gemini/bin/clang --target=ia16-none-elf -ffreestanding -nostdlib -O0 -S -o - -xc -
static void outb(unsigned short port, unsigned char val) {
    __asm__ volatile("outb %0, %1" : : "a"(val), "Nd"(port));
}
void _start(void) { outb(0x3F8, 65); for(;;) __asm__ volatile("hlt"); }
EOF
```

Expected: compiles to 16-bit assembly without physreg copy crash.

- [ ] **Step 5: Commit**

```bash
git commit -m "feat(x86-16): native 16-bit frame lowering with addr16

Set StackPtr=SP, FramePtr=BP, SlotSize=2 for X86_16.
Fix eliminateFrameIndex to produce 16-bit frame references.
Stack growth -2 for near 16-bit return addresses.

With addr16 patterns and GR16 register classes, frame slot
accesses go through BP+offset in the 16-bit address space.
No cross-width register copies needed."
```

---

## Task 6: Expand ISel patterns for ALU operations

**Files:**
- Modify: `llvm/lib/Target/X86/X86Instr16.td`

- [ ] **Step 1: Add ALU patterns**

Append to X86Instr16.td inside the `Predicates = [In16BitMode]` block:

```tablegen
//===----------------------------------------------------------------------===//
// ALU patterns with 16-bit addressing
//===----------------------------------------------------------------------===//

// ADD
def : Pat<(add GR16:$src1, (i16 (load addr16:$src2))),
          (ADD16rm GR16:$src1, addr16:$src2)>;
def : Pat<(store (add (i16 (load addr16:$dst)), GR16:$src), addr16:$dst),
          (ADD16mr addr16:$dst, GR16:$src)>;

// SUB
def : Pat<(sub GR16:$src1, (i16 (load addr16:$src2))),
          (SUB16rm GR16:$src1, addr16:$src2)>;

// AND
def : Pat<(and GR16:$src1, (i16 (load addr16:$src2))),
          (AND16rm GR16:$src1, addr16:$src2)>;

// OR
def : Pat<(or GR16:$src1, (i16 (load addr16:$src2))),
          (OR16rm GR16:$src1, addr16:$src2)>;

// XOR
def : Pat<(xor GR16:$src1, (i16 (load addr16:$src2))),
          (XOR16rm GR16:$src1, addr16:$src2)>;

// CMP
def : Pat<(X86cmp GR16:$src1, (i16 (load addr16:$src2))),
          (CMP16rm GR16:$src1, addr16:$src2)>;

// 8-bit variants
def : Pat<(add GR8:$src1, (i8 (load addr16:$src2))),
          (ADD8rm GR8:$src1, addr16:$src2)>;
def : Pat<(sub GR8:$src1, (i8 (load addr16:$src2))),
          (SUB8rm GR8:$src1, addr16:$src2)>;
def : Pat<(and GR8:$src1, (i8 (load addr16:$src2))),
          (AND8rm GR8:$src1, addr16:$src2)>;
def : Pat<(or GR8:$src1, (i8 (load addr16:$src2))),
          (OR8rm GR8:$src1, addr16:$src2)>;
def : Pat<(xor GR8:$src1, (i8 (load addr16:$src2))),
          (XOR8rm GR8:$src1, addr16:$src2)>;

// LEA16r with addr16
def : Pat<(i16 addr16:$src),
          (LEA16r addr16:$src)>;
```

Note: These patterns may need adjustment based on the exact operand format. The existing ALU instruction definitions (ADD16rm, SUB16rm, etc.) already handle the encoding — we're just providing new Pat entries that match addr16 instead of addr.

- [ ] **Step 2: Build and test**

```bash
ninja -C build_gemini clang
echo 'int add(int a, int b) { return a + b; }' | \
  build_gemini/bin/clang --target=ia16-none-elf -O0 -S -o - -xc -
```

Expected: compiles with 16-bit load/add/store instructions.

- [ ] **Step 3: Commit**

```bash
git commit -m "feat(x86-16): add ALU and LEA patterns for addr16"
```

---

## Task 7: Integration testing

**Files:**
- Create: test files as listed in file map

- [ ] **Step 1: Test boot-hello at O0**

```bash
build_gemini/bin/clang --target=ia16-none-elf -ffreestanding -nostdlib -O0 \
  -c ia16-tests/boot-hello/main.c -o /tmp/boot-o0.o && \
build_gemini/bin/ld.lld /tmp/boot-o0.o -o /tmp/boot-o0.bin \
  -T ia16-tests/boot-hello/boot.ld --oformat=binary --image-base=0 && \
ia16-tests/run-qemu-test.sh /tmp/boot-o0.bin "PASS" 5
```

Expected: PASS

- [ ] **Step 2: Test calc-test at O1**

```bash
build_gemini/bin/clang --target=ia16-none-elf -ffreestanding -nostdlib -O1 \
  -c ia16-tests/calc-test/main.c -o /tmp/calc.o && \
build_gemini/bin/ld.lld /tmp/calc.o -o /tmp/calc.bin \
  -T ia16-tests/boot-hello/boot.ld --oformat=binary --image-base=0 && \
ia16-tests/run-qemu-test.sh /tmp/calc.bin "DONE" 10
```

Expected: PASS with T1:OK, T2:OK, T3:OK, DONE

- [ ] **Step 3: Verify no 32-bit instructions for -mcpu=8086**

```bash
echo 'int foo(void) { return 42; }' | \
  build_gemini/bin/clang --target=ia16-none-elf -O0 -S -o - -xc - | \
  grep -E 'l\b|eax|ebx|ecx|edx|esi|edi|ebp|esp'
```

Expected: no output (no 32-bit instructions or register names)

- [ ] **Step 4: Commit test results**

```bash
git commit -m "test(x86-16): verify native 16-bit addressing works end-to-end"
```

---

## Notes for Implementor

1. **Tasks 1-3 are ATOMIC.** Do not commit any of them separately. Build all three together, test, then commit as one change. If any part fails, fix it before committing.

2. **The selectAddr16() implementation is approximate.** The actual X86ISelAddressMode uses virtual registers during ISel, not physical registers. The register class constraints come from the Pat operand types (GR16_ADDR, GR16_ADDR_IDX), not from runtime checks in selectAddr16(). The C++ function may only need to handle FrameIndex and GlobalAddress cases, with the Pat matching handling register class constraints.

3. **The addr16 operand MIOperandInfo is critical.** It must produce operands compatible with the existing instruction definitions (MOV16rm, ADD16rm, etc.). The existing instructions expect `(ops ptr_rc, i8imm, ptr_rc_nosp, i32imm, SEGMENT_REG)`. The addr16 operand uses `(ops GR16_ADDR, i8imm, GR16_ADDR_IDX, i16imm, SEGMENT_REG)`. These MUST be layout-compatible or the instruction emission will crash.

4. **Type legalization (Task 4) may require iterative fixes.** The X86 backend has many places that assume i32 is legal. Each assertion or crash needs to be traced and guarded. Expect 3-5 additional guard sites beyond the obvious ones.

5. **Build with assertions ON** (`-DLLVM_ENABLE_ASSERTIONS=ON`) for all testing. The assertion build catches register class mismatches and illegal operations early.

6. **Use `ninja -C build_gemini` for all builds.** Don't delete the build directory. The remote is `github`, the main branch is `metachicken`.
