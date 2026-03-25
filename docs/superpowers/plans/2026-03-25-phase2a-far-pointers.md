# Phase 2a: Far Pointers Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add `__far` pointer support (32-bit segment:offset) with far data access via LES/LDS and far function calls via CALL FAR/RETF.

**Architecture:** Far pointers use LLVM address spaces (AS3 for data, AS6 for code). Clang maps `__far` qualifier to address spaces. Backend uses LES/LDS for memory-based far access, pseudo-instructions for register-based far access, and CALL FAR/RETF for far functions.

**Tech Stack:** LLVM IR address spaces, X86 backend (TableGen + C++), Clang Sema/CodeGen, X86 MC layer.

**Spec:** `docs/superpowers/specs/2026-03-25-phase2a-far-pointers-design.md`

---

## File Map

### New files

| File | Responsibility |
|---|---|
| `llvm/test/CodeGen/X86/ia16/far-pointer-load.ll` | Test far data load via LES + ES: override |
| `llvm/test/CodeGen/X86/ia16/far-pointer-store.ll` | Test far data store |
| `llvm/test/CodeGen/X86/ia16/far-call.ll` | Test CALL FAR / RETF |
| `llvm/test/CodeGen/X86/ia16/addrspacecast.ll` | Test near↔far conversion |
| `clang/test/CodeGen/ia16/far-pointer.c` | Test __far qualifier codegen |
| `clang/test/Sema/ia16/far-pointer.c` | Test __far Sema diagnostics |
| `ia16-tests/far-vga/main.c` | QEMU test: write to VGA via far pointer |

### Modified files

| File | Change |
|---|---|
| `clang/lib/Basic/Targets/X86.h` | Update IA16AddrSpaceMap for AS3/AS6, add __far/__near keyword handling |
| `clang/lib/Basic/Targets/X86.cpp` | Predefine `far`/`near` macros, add builtins |
| `clang/lib/Sema/SemaType.cpp` | Handle __far/__near type qualifiers → address space |
| `clang/include/clang/Basic/Attr.td` | Define near/far attributes |
| `clang/include/clang/Basic/BuiltinsIA16.def` | Define mkfp/segment/offset builtins (new file) |
| `clang/lib/CodeGen/CGBuiltin.cpp` | Lower mkfp/segment/offset builtins |
| `llvm/lib/Target/X86/X86ISelLowering.cpp` | addrspacecast lowering, far call detection |
| `llvm/lib/Target/X86/X86ISelLoweringCall.cpp` | Far call/return: CALL FAR, RETF, BP+6 arg offset |
| `llvm/lib/Target/X86/X86InstrCompiler.td` | Far call/return ISel patterns |
| `llvm/lib/Target/X86/X86Instr16.td` | Far data access patterns (LES + ES: load/store) |
| `llvm/lib/Target/X86/X86FrameLowering.cpp` | Far function frame: 4-byte return address |
| `llvm/lib/Target/X86/X86CallingConv.td` | CC_IA16_Far calling convention |
| `llvm/lib/Target/X86/X86ExpandPseudo.cpp` | Expand FAR_LOAD/FAR_STORE pseudos |

---

## Task 1: Wire up address spaces AS3/AS6

**Files:**
- Modify: `clang/lib/Basic/Targets/X86.h` (IA16AddrSpaceMap)
- Create: `clang/test/CodeGen/ia16/far-pointer.c`

- [ ] **Step 1: Update IA16AddrSpaceMap**

In `X86.h`, find `IA16AddrSpaceMap`. Currently all entries are 0. Set the entries for the `__far` address spaces:

The array is indexed by `LangAS` enum values. Find which index corresponds to our custom address spaces. Since we're using target-specific address spaces (not OpenCL/CUDA), we need to map the Clang-side qualifier to LLVM AS numbers.

For Phase 2a, the mapping:
- Default (0) → LLVM AS0 (near data, unchanged)
- `__far` data qualifier → LLVM AS3
- `__far` code qualifier → LLVM AS6

This requires Clang to map the `__far` qualifier to an address space. The simplest approach: define `__far` as an address space attribute that maps to AS3 for data pointers and AS6 for function pointers.

- [ ] **Step 2: Write test**

Create `clang/test/CodeGen/ia16/far-pointer.c`:
```c
// RUN: %clang_cc1 -triple ia16-none-elf -emit-llvm -o - %s | FileCheck %s

// CHECK: @gp = {{.*}}addrspace(3)
int __attribute__((address_space(3))) *gp;

// Verify sizeof far pointer is 4
_Static_assert(sizeof(int __attribute__((address_space(3))) *) == 4, "");
```

Note: Initially use `__attribute__((address_space(3)))` directly since the `__far` keyword requires Sema work (Task 2). This test validates the data layout.

- [ ] **Step 3: Verify test**

```bash
build_gemini/bin/llvm-lit clang/test/CodeGen/ia16/far-pointer.c -v
```

- [ ] **Step 4: Commit**

```bash
git commit -m "feat(x86-16): wire up AS3/AS6 for far pointer support"
```

---

## Task 2: Add __far/__near qualifiers to Clang

**Files:**
- Modify: `clang/include/clang/Basic/Attr.td`
- Modify: `clang/lib/Sema/SemaType.cpp`
- Modify: `clang/lib/Basic/Targets/X86.cpp` (predefine macros)
- Create: `clang/test/Sema/ia16/far-pointer.c`

- [ ] **Step 1: Define __far/__near as address space qualifiers**

The cleanest approach for IA-16: treat `__far` as a named address space (like `__opencl_global`). In Clang, this maps to a `LangAS` enum value. Add `ia16_near` and `ia16_far` to the `LangAS` enum, then map them in `IA16AddrSpaceMap`.

Alternatively, use the existing `AttributedType` mechanism with a custom attribute that adds an address space. Research which approach Clang uses for similar qualifiers (e.g., `__ptr32`/`__ptr64` on Windows).

- [ ] **Step 2: Predefine compatibility macros**

In `X86.cpp`, in `IA16TargetInfo::getTargetDefines()`, add:
```cpp
Builder.defineMacro("far", "__far");
Builder.defineMacro("_far", "__far");
Builder.defineMacro("near", "__near");
Builder.defineMacro("_near", "__near");
```

- [ ] **Step 3: Write Sema test**

```c
// RUN: %clang_cc1 -triple ia16-none-elf -fsyntax-only -verify %s

int __far *fp;               // OK
int __near *np;              // OK
_Static_assert(sizeof(fp) == 4, "far pointer is 32 bits");
_Static_assert(sizeof(np) == 2, "near pointer is 16 bits");
```

- [ ] **Step 4: Commit**

```bash
git commit -m "feat(x86-16): add __far/__near type qualifiers"
```

---

## Task 3: Add far pointer builtins

**Files:**
- Create: `clang/include/clang/Basic/BuiltinsIA16.def` (or add to existing X86 builtins)
- Modify: `clang/lib/CodeGen/CGBuiltin.cpp`
- Create: test file

- [ ] **Step 1: Define builtins**

Add to the X86 builtins (or create IA16-specific file):
```
BUILTIN(__builtin_ia16_mkfp, "v*UsUs", "nc")   // (seg, off) → void __far *
BUILTIN(__builtin_ia16_segment, "Usv*", "nc")    // (void __far *) → unsigned short
BUILTIN(__builtin_ia16_offset, "Usv*", "nc")     // (void __far *) → unsigned short
```

- [ ] **Step 2: Lower builtins in CGBuiltin.cpp**

```cpp
case X86::BI__builtin_ia16_mkfp: {
  Value *Seg = EmitScalarExpr(E->getArg(0));
  Value *Off = EmitScalarExpr(E->getArg(1));
  // result = (seg << 16) | off
  Value *SegW = Builder.CreateZExt(Seg, Int32Ty);
  Value *OffW = Builder.CreateZExt(Off, Int32Ty);
  Value *Shifted = Builder.CreateShl(SegW, 16);
  Value *Combined = Builder.CreateOr(Shifted, OffW);
  return RValue::get(Builder.CreateIntToPtr(Combined, ResultTy));
}
case X86::BI__builtin_ia16_segment: {
  Value *Ptr = EmitScalarExpr(E->getArg(0));
  Value *IntVal = Builder.CreatePtrToInt(Ptr, Int32Ty);
  Value *Seg = Builder.CreateLShr(IntVal, 16);
  return RValue::get(Builder.CreateTrunc(Seg, Int16Ty));
}
case X86::BI__builtin_ia16_offset: {
  Value *Ptr = EmitScalarExpr(E->getArg(0));
  Value *IntVal = Builder.CreatePtrToInt(Ptr, Int32Ty);
  return RValue::get(Builder.CreateTrunc(IntVal, Int16Ty));
}
```

- [ ] **Step 3: Test**

```c
// RUN: %clang_cc1 -triple ia16-none-elf -emit-llvm -o - %s | FileCheck %s

void __far *test_mkfp(void) {
  // CHECK: shl {{.*}} 16
  // CHECK: or
  return __builtin_ia16_mkfp(0xB800, 0x0000);
}

unsigned short test_seg(void __far *p) {
  // CHECK: lshr {{.*}} 16
  return __builtin_ia16_segment(p);
}
```

- [ ] **Step 4: Commit**

```bash
git commit -m "feat(x86-16): add mkfp/segment/offset builtins"
```

---

## Task 4: Far data access — LES/LDS patterns

**Files:**
- Modify: `llvm/lib/Target/X86/X86Instr16.td` (or X86InstrCompiler.td)
- Modify: `llvm/lib/Target/X86/X86ISelLowering.cpp`
- Create: `llvm/test/CodeGen/X86/ia16/far-pointer-load.ll`

- [ ] **Step 1: Add ISel pattern for far data load from memory**

When loading through a `ptr addrspace(3)` that's itself in memory (the common case), emit LES + ES: memory access.

The ISel needs to recognize:
```llvm
%ptr = load ptr addrspace(3), ptr %addr    ; load the far pointer
%val = load i16, ptr addrspace(3) %ptr      ; dereference it
```

This should become:
```asm
les  di, [addr]       ; LES: load offset→DI, segment→ES
mov  ax, es:[di]      ; load through ES:DI
```

This requires custom ISel lowering for `ISD::LOAD` with `addrspace(3)` result type.

- [ ] **Step 2: Add segment override to memory operands**

When a memory access has address space 3, set the segment register operand (5th operand) to `X86::ES` in the generated instruction.

- [ ] **Step 3: Write test**

```llvm
; RUN: llc -mtriple=ia16-none-elf -mcpu=8086 < %s | FileCheck %s

define i16 @far_load(ptr %addr) #0 {
; CHECK-LABEL: far_load:
; CHECK: les
; CHECK: es:
  %fptr = load ptr addrspace(3), ptr %addr
  %val = load i16, ptr addrspace(3) %fptr
  ret i16 %val
}

attributes #0 = { "target-cpu"="8086" "target-features"="+16bit-mode,-32bit-mode,-64bit-mode" }
```

- [ ] **Step 4: Commit**

---

## Task 5: Far call/return

**Files:**
- Modify: `llvm/lib/Target/X86/X86ISelLoweringCall.cpp`
- Modify: `llvm/lib/Target/X86/X86InstrCompiler.td`
- Modify: `llvm/lib/Target/X86/X86CallingConv.td`
- Modify: `llvm/lib/Target/X86/X86FrameLowering.cpp`
- Modify: `llvm/lib/Target/X86/X86ExpandPseudo.cpp`
- Create: `llvm/test/CodeGen/X86/ia16/far-call.ll`

- [ ] **Step 1: Add CC_IA16_Far calling convention**

In `X86CallingConv.td`, add:
```tablegen
// IA-16 far cdecl: same arg layout as CC_IA16 but return address is 4 bytes.
// First arg at BP+6 instead of BP+4.
def CC_IA16_Far : CallingConv<[
  CCIfType<[i1, i8], CCPromoteToType<i16>>,
  CCIfType<[i16], CCAssignToStack<2, 2>>,
  CCIfType<[i32], CCAssignToStack<4, 2>>,
  CCIfType<[i64], CCAssignToStack<8, 2>>
]>;
```

Note: The arg layout is identical to CC_IA16. The difference (BP+6 vs BP+4) is handled by the frame lowering knowing the return address is 4 bytes, not the CC itself.

- [ ] **Step 2: Detect far calls in call lowering**

In `X86ISelLoweringCall.cpp`, when lowering a call:
- Check if the callee's pointer type is `addrspace(6)`
- If so, emit `X86ISD::FARCALL` instead of `X86ISD::CALL`
- The frame lowering uses 4-byte return address for far functions

- [ ] **Step 3: Add FARCALL16 and FARRET16 patterns**

In `X86InstrCompiler.td` or `X86InstrControl.td`:
```tablegen
// Far call patterns for 16-bit mode
def : Pat<(X86farcall (i32 tglobaladdr:$dst)),
          (FARCALL16i tglobaladdr:$dst)>, Requires<[In16BitMode]>;
```

Use existing `LRET16` for far return (RETF).

- [ ] **Step 4: Handle far function frame layout**

In `X86FrameLowering.cpp`, when a function is "far" (determined by its address space):
- Return address size = 4 bytes (CS:IP)
- First arg offset from BP = +6
- Emit `LRET16` instead of `RET16` in the epilogue

- [ ] **Step 5: Write test**

```llvm
; RUN: llc -mtriple=ia16-none-elf -mcpu=8086 < %s | FileCheck %s

; Far function definition — should use RETF
define void @far_func() addrspace(6) #0 {
; CHECK-LABEL: far_func:
; CHECK: lretw
  ret void
}

attributes #0 = { "target-cpu"="8086" "target-features"="+16bit-mode,-32bit-mode,-64bit-mode" }
```

- [ ] **Step 6: Commit**

---

## Task 6: addrspacecast lowering

**Files:**
- Modify: `llvm/lib/Target/X86/X86ISelLowering.cpp`
- Create: `llvm/test/CodeGen/X86/ia16/addrspacecast.ll`

- [ ] **Step 1: Lower near→far cast**

In `X86ISelLowering.cpp`, handle `ISD::ADDRSPACECAST`:
- AS2→AS3 (near data → far data): `MOV DX, DS; result = DX:AX`
- AS5→AS6 (near code → far code): `MOV DX, CS; result = DX:AX`

- [ ] **Step 2: Lower far→near cast**

- AS3→AS2: extract offset (low 16 bits), emit diagnostic note
- AS6→AS5: extract offset (low 16 bits)

- [ ] **Step 3: Write test**

```llvm
; RUN: llc -mtriple=ia16-none-elf -mcpu=8086 < %s | FileCheck %s

define ptr addrspace(3) @near_to_far(ptr addrspace(2) %p) #0 {
; CHECK-LABEL: near_to_far:
; CHECK: movw %ds, %dx
  %r = addrspacecast ptr addrspace(2) %p to ptr addrspace(3)
  ret ptr addrspace(3) %r
}
```

- [ ] **Step 4: Commit**

---

## Task 7: QEMU integration test — VGA far pointer

**Files:**
- Create: `ia16-tests/far-vga/main.c`

- [ ] **Step 1: Write VGA test program**

```c
// Write 'H' to VGA text buffer at B800:0000 via far pointer,
// then read it back and output result to serial.

void _start(void) {
    // Init serial...

    // Write 'H' to VGA via far pointer
    unsigned short __far *vga = __builtin_ia16_mkfp(0xB800, 0x0000);
    *vga = 0x0748;  // 'H' with gray-on-black attribute

    // Read back via far pointer and verify
    unsigned short val = *vga;
    if (val == 0x0748)
        serial_putc('Y');  // success
    else
        serial_putc('N');  // failure
    serial_putc('\n');

    for (;;) __asm__ volatile("cli\nhlt");
}
```

- [ ] **Step 2: Build and test**

```bash
build_gemini/bin/clang --target=ia16-none-elf -ffreestanding -nostdlib -O1 \
  -c ia16-tests/far-vga/main.c -o /tmp/far-vga.o
build_gemini/bin/ld.lld /tmp/far-vga.o -o /tmp/far-vga.bin \
  -T ia16-tests/boot-hello/boot.ld --oformat=binary --image-base=0
ia16-tests/run-qemu-test.sh /tmp/far-vga.bin "Y" 5
```

- [ ] **Step 3: Commit**

---

## Notes for Implementor

1. **Address space implementation approach**: Research how Clang handles `__ptr32`/`__ptr64` on Windows (in `clang/lib/Sema/SemaType.cpp`) — this is the closest analog to `__far`/`__near`. Both are pointer width qualifiers mapped to address spaces.

2. **LES/LDS instructions**: Already defined in the X86 backend as `LES16rm`/`LDS16rm`. The ISel just needs patterns to match loads from AS3 pointers.

3. **Far pointer as i32**: In the LLVM IR, a `ptr addrspace(3)` has size 32 bits (from the data layout `p3:32:32`). At the machine level, it's an i32 value that splits into DX:AX. The existing i32 expansion infrastructure handles the splitting.

4. **ES register**: ES is already defined in the X86 register info. Memory operands already have a segment register field (5th operand). Setting it to `X86::ES` adds the `26h` prefix automatically.

5. **Testing at O1**: The far pointer test should work at O1 where the optimizer inlines everything. At O0, far pointer function calls may need the CC_IA16_Far convention which is more complex.

6. **Build with**: `ninja -C build_gemini clang llc`. Build is RelWithDebInfo + assertions. Don't delete the build directory.

7. **Remote is `github`, main branch is `metachicken`**, feature branch is `ia16`.
