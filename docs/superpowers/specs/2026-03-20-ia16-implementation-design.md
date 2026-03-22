# Implementation Design: First-Class IA-16 (16-bit x86) Support in LLVM/Clang/LLD

## Overview

Full implementation of a first-class 16-bit x86 target in LLVM/Clang/LLD. This is not the existing `-m16` / `.code16gcc` compatibility mode — it is a real IA-16 ABI with true 16-bit pointers, segmented memory models, and turnkey output to native formats (DOS MZ, COM, ELKS, BIOS option ROM).

The implementation follows a depth-first approach: build a razor-thin end-to-end path first (C source to bootable flat binary), then iteratively widen.

---

## 1. Target Identity and Triple Plumbing

### New architecture enum

Add `ia16` to `llvm::Triple::ArchType`. This is the canonical internal architecture name.

### Triple string parsing

The following arch strings all map to the `ia16` enum, setting different default `-mcpu` values:

| Triple arch string | Default CPU |
|---|---|
| `ia16` | 8086 |
| `i8086` | 8086 |
| `i80186` | 80186 |
| `i80286` | 80286 |
| `v20` | NEC V20 |
| `v30` | NEC V30 |

### OS/environment combinations

- `ia16-none-elf` — freestanding
- `ia16-pc-msdos` — DOS target
- `ia16-unknown-elks` — ELKS
- `ia16-none-rom` — BIOS option ROM

### Data layout strings per memory model

Each memory model produces a distinct `DataLayout`. AS0 and AS1 vary per model; AS2-6 are fixed (AS2=16, AS3=32, AS4=32, AS5=16, AS6=32).

| Model | AS0 (p) | AS1 (p1) | Data layout string |
|---|---|---|---|
| tiny | 16 | 16 | `e-m:e-p:16:16-p1:16:16-p2:16:16-p3:32:32-p4:32:32-p5:16:16-p6:32:32-i1:8:8-i8:8:8-i16:16:16-i32:16:32-i64:16:64-f32:16:32-f64:16:64-a:0:16-n8:16-S16` |
| small | 16 | 16 | (same as tiny) |
| medium | 16 | 32 | `e-m:e-p:16:16-p1:32:32-p2:16:16-p3:32:32-p4:32:32-p5:16:16-p6:32:32-i1:8:8-i8:8:8-i16:16:16-i32:16:32-i64:16:64-f32:16:32-f64:16:64-a:0:16-n8:16-S16` |
| compact | 32 | 16 | `e-m:e-p:32:32-p1:16:16-p2:16:16-p3:32:32-p4:32:32-p5:16:16-p6:32:32-i1:8:8-i8:8:8-i16:16:16-i32:16:32-i64:16:64-f32:16:32-f64:16:64-a:0:16-n8:16-S16` |
| large | 32 | 32 | `e-m:e-p:32:32-p1:32:32-p2:16:16-p3:32:32-p4:32:32-p5:16:16-p6:32:32-i1:8:8-i8:8:8-i16:16:16-i32:16:32-i64:16:64-f32:16:32-f64:16:64-a:0:16-n8:16-S16` |
| huge | 32 | 32 | `e-m:e-p:32:32-p1:32:32-p2:16:16-p3:32:32-p4:32:32-p5:16:16-p6:32:32-i1:8:8-i8:8:8-i16:16:16-i32:16:32-i64:16:64-f32:16:32-f64:16:64-a:0:16-n8:16-S16` |

The MVP (Phase 1) uses the tiny/small layout. Little-endian, 16-bit stack alignment, 16-bit native integer width.

### Backend registration

Register `getTheIA16Target()` alongside existing x86/x86_64 targets, reusing `X86TargetMachine` internally with an IA-16 mode path.

### Relationship to existing `-m16`

`-m16` is retained exactly as it is today (`.code16gcc` compatibility mode). The new IA-16 target is a clean semantic boundary accessed via `--target=ia16-*`.

---

## 2. CPU Subtargets and ISA Feature Control

### CPU definitions

| `-mcpu=` | Base ISA | Notable features |
|---|---|---|
| `8086` | 8086 | Baseline. No PUSH imm, no shift-by-immediate, no ENTER/LEAVE |
| `80186` | 80186 | PUSH imm, PUSHA/POPA, ENTER/LEAVE, BOUND, IMUL reg,imm, INS/OUTS |
| `80286` | 80286 | 80186 + protected mode instructions (LGDT, LIDT, etc.) |
| `v20` | NEC V20 | 8086 pin-compatible + 80186 instructions + bit manipulation (TEST1, SET1, CLR1, NOT1) + 8080 emulation mode |
| `v30` | NEC V30 | Same ISA as V20 (V30 has 16-bit bus like 8086; V20 has 8-bit bus like 8088 — hardware distinction, identical from compiler's perspective) |
| `80386` | 80386-16 | All above + 32-bit registers via prefixes, 32-bit addressing modes |
| `80486` | 80486-16 | 386-16 + BSWAP, CMPXCHG, XADD |

### Feature flags (new X86.td predicates)

- `FeatureIA16Mode` — master flag for IA-16 targeting
- `Feature8086` — strictest baseline
- `Feature80186` — enables 186 instructions
- `Feature80286` — enables 286 protected mode ops
- `FeatureNECV20` — enables V20/V30 bit manipulation extensions
- `Feature386In16BitMode` — enables 32-bit prefix ops in 16-bit mode

Key constraint: on 8086/V20 baseline, the backend must never emit instructions that don't exist on that CPU. ISA predicate gating is enforced in instruction definitions.

---

## 3. Address Spaces and Pointer Model

### Address space mapping

| AS | Name | Pointer size | Purpose |
|---|---|---|---|
| 0 | default data | model-dependent (16 or 32) | Default data pointer |
| 1 | default code | model-dependent (16 or 32) | Default function pointer |
| 2 | explicit near data | 16 | `__near` data pointer |
| 3 | explicit far data | 32 | `__far` data pointer (segment:offset) |
| 4 | explicit huge data | 32 | `__huge` data pointer (phase 4) |
| 5 | explicit near code | 16 | `__near` function pointer |
| 6 | explicit far code | 32 | `__far` function pointer |

### Memory model configuration of AS0/AS1

| Model | AS0 (data) | AS1 (code) |
|---|---|---|
| tiny | 16-bit (near) | 16-bit (near) |
| small | 16-bit (near) | 16-bit (near) |
| medium | 16-bit (near) | 32-bit (far) |
| compact | 32-bit (far) | 16-bit (near) |
| large | 32-bit (far) | 32-bit (far) |
| huge | 32-bit (huge) | 32-bit (far) |

### Far pointer layout in memory

4 bytes, little-endian: `[offset_lo, offset_hi, segment_lo, segment_hi]`. Matches `LES`/`LDS` instruction expectations and all historical conventions.

### `addrspacecast` semantics

- near to far: synthesize segment from DS (data) or CS (code) + keep offset
- far to near: drop segment, keep offset (diagnosable with a warning)
- huge to far: direct bitcast (same representation, different arithmetic semantics)

### Segment overrides vs address spaces

Segment override qualifiers (`__seg_es`, `__seg_cs`, etc.) are **orthogonal** to the near/far address space system. A segment override does not change the pointer's address space — it annotates how the backend should emit the memory access. For example, `__seg_es int __near *p` is still a 16-bit near pointer in AS2, but memory accesses through it use an `ES:` prefix instead of the default `DS:`. The frontend emits this as metadata or a target-specific attribute on the load/store IR, not as a different address space.

### Tiny vs small model distinction

Both tiny and small models use 16-bit near pointers for code and data. The difference is linker layout: **tiny** places code and data in a single shared 64K segment (suitable for `.COM`), while **small** places code and data in separate segments, each up to 64K.

### `sizeof` for mixed-model pointers

`sizeof` respects the address space of the pointer type. In the medium model, `sizeof(void(*)(void))` is 4 (far function pointer), but `sizeof(void(__near *)(void))` is 2. This falls out naturally from the data layout string, which defines pointer sizes per address space.

### MVP scope

Only AS0, AS2, AS5 matter for Phase 1 (near-only, tiny/small models). AS1/3/4/6 come alive in Phase 2.

---

## 4. C ABI and Calling Conventions

### Type sizes

| Type | Size (bits) | Alignment (bits) |
|---|---|---|
| `char` | 8 | 8 |
| `short` | 16 | 16 |
| `int` | 16 | 16 |
| `long` | 32 | 16 |
| `long long` | 64 | 16 |
| `float` | 32 | 16 |
| `double` | 64 | 16 |
| `long double` | 64 | 16 |
| near pointer | 16 | 16 |
| far pointer | 32 | 16 |
| `size_t` | 16 (near models) or 32 (far data models) | 16 |
| `ptrdiff_t` | 16 (near) or 32 (far/huge) | 16 |

`long double` as 64-bit matches Watcom and practical 8086 usage. 80-bit `long double` deferred to FPU support phase.

### Calling conventions

| Convention | Args | Cleanup | Return instruction | Notes |
|---|---|---|---|---|
| `__cdecl` (near) | R-to-L on stack | caller | `RET` | Default for small/tiny/compact |
| `__cdecl` (far) | R-to-L on stack | caller | `RETF` | Default for medium/large |
| `__pascal` | L-to-R on stack | callee | `RET n` / `RETF n` | Windows 3.x API style |
| `__stdcall` | R-to-L on stack | callee | `RET n` / `RETF n` | |
| `__watcall` | AX,DX,BX,CX then stack | callee | `RET` / `RETF` | Watcom register convention |
| `__fastcall` | Context-dependent | callee | `RET` / `RETF` | Borland vs Microsoft per `-fborland-extensions`/`-fms-extensions` |
| `__interrupt` | all regs saved | n/a | `IRET` | ISR handler |

### Return value rules

| Return type | Location |
|---|---|
| 8-bit | `AL` |
| 16-bit | `AX` |
| 32-bit | `DX:AX` |
| 64-bit | `DX:CX:BX:AX` (DX=MSW, AX=LSW, extending DX:AX convention) |
| near pointer | `AX` |
| far pointer | `DX:AX` (DX=seg, AX=off) |
| small struct (1-2 bytes) | `AX` |
| small struct (3-4 bytes) | `DX:AX` |
| larger struct | hidden sret pointer |

### Register preservation (default cdecl)

- Callee-saved: `SI`, `DI`, `BP`, `DS`, `SS`
- Caller-saved: `AX`, `BX`, `CX`, `DX`, `ES`

These are the default `__cdecl` rules. Other calling conventions (`__watcall`, `__pascal`, `__stdcall`, `__fastcall`) define their own callee-saved sets, to be specified when those conventions are implemented in Phase 3.

### Varargs

Frame layout accounts for 2-byte (near) vs 4-byte (far) return address. `va_list` is a simple stack pointer. `__watcall` does not support varargs.

---

## 5. Backend Codegen

### Register classes for IA-16

- `GR8`: AL, AH, BL, BH, CL, CH, DL, DH
- `GR16`: AX, BX, CX, DX, SI, DI, BP, SP
- `GR32`: (only legal on 386+ in 16-bit mode, via prefix)
- `SEG16`: CS, DS, ES, SS (+ FS, GS on 386+)

No FP/SSE/AVX register classes for 8086/186/286.

### ISel legalization (8086 baseline)

- `i8`, `i16`: legal
- `i32`: expanded to pairs of i16 ops (add-with-carry chains, shift loops via CL, multiply/divide via libcalls)
- `i64`: expanded to quads of i16, mostly libcalls
- `f32`, `f64`: all libcalls (software float)

### Key 8086 ISA constraints

- Shifts: only `SHL reg, 1` and `SHL reg, CL`. Shift-by-immediate must expand to CL load + shift, or a loop.
- Multiply: `MUL`/`IMUL` only in AX-implicit forms. No three-operand `IMUL`.
- No `PUSH imm`. Must `MOV` to register first, then `PUSH`.
- Addressing modes limited to: `[BX+SI+disp]`, `[BX+DI+disp]`, `[BP+SI+disp]`, `[BP+DI+disp]`, `[SI+disp]`, `[DI+disp]`, `[BP+disp]`, `[BX+disp]`, `[disp]`. No `[AX+...]`, no `[CX+...]`, no `[DX+...]`, no scaled index.

### Frame lowering

- `SP` is the stack pointer, `BP` is the frame pointer (when needed)
- Prologue: `PUSH BP` / `MOV BP, SP` / `SUB SP, framesize`
- Epilogue: `MOV SP, BP` / `POP BP` / `RET` (or `RETF` for far)
- Return address: 2 bytes (near) or 4 bytes (far)
- All stack slots 2-byte aligned
- No `ENTER`/`LEAVE` on 8086 — only on 186+

### Call lowering

- Near direct: `CALL rel16`
- Near indirect: `CALL r/m16`
- Far direct: `CALL FAR ptr16:16`
- Far indirect: `CALL FAR m32` (loads IP+CS from memory)
- Selection based on callee's address space and function attributes
- Far calls/returns modeled as pseudo-instructions, expanded late

### 32-bit operation expansion (8086)

Carry-chain pairs for add/sub/compare:
```asm
; 32-bit add: DX:AX += CX:BX
ADD AX, BX
ADC DX, CX
```

Libcalls for multiply, divide, shift: `__mulsi3`, `__divsi3`, `__ashlsi3`, etc.

### Far data access lowering (Phase 2)

1. Load `offset(p)` to a GPR
2. Load `segment(p)` to ES
3. Emit memory op with `ES:` override

Encapsulated in target-specific pseudo instructions for tractable register allocation and scheduling.

### FPU support (deferred)

| FPU | Paired with | Notes |
|---|---|---|
| 8087 | 8086/8088 | Async exceptions, requires FWAIT insertion |
| 80287 | 80286 | Synchronous exceptions, protected mode aware |
| 80387 | 80386 | Full IEEE 754 |

Deferred to Phase 5. MVP uses software float via compiler-rt libcalls.

---

## 6. MC Layer — Encoding, Assembly, Relocations

### Assembler

- Default to 16-bit mode for `ia16` triples (not `.code16gcc`)
- Gate instruction availability by CPU subtarget
- Correct `RETF` emission for far returns
- Segment override prefix emission (`ES:`, `CS:`, `SS:`, `DS:`)

### ELF object format

`elf32-i386` with `EM_386` machine type. IA-16 objects distinguished by ELF flag or note section — not a new machine type.

### Phase 1 relocations (near-only)

Already supported:
- `R_386_16` — 16-bit absolute
- `R_386_PC16` — 16-bit PC-relative
- `R_386_8` / `R_386_PC8` — 8-bit variants

### Phase 2 relocations (segmented, segelf-style)

New relocations:
- `R_386_SEG16` — 16-bit segment base of a symbol
- `R_386_SUB16` — 16-bit subtraction relocation
- `R_386_SUB32` — 32-bit subtraction relocation
- `R_386_SEGRELATIVE` — offset relative to segment base

Each segment section gets a companion `__seg_` marker symbol for linker segment-base resolution.

### Disassembly

- Default to 16-bit disassembly for `ia16` ELF objects
- Correct far call/ret mnemonic display
- Segment override prefix display

---

## 7. Linker (LLD) — Turnkey Output

Note: The original RFC proposed a two-stage output model (linked ELF + separate image writer via `llvm-objcopy`). This design instead has LLD produce all formats natively. The rationale: a single `lld` invocation is a better user experience and avoids a multi-tool pipeline. If we are competing with OpenWatcom on frictionless workflow, `clang -o hello.exe hello.c` must just work.

### Native output format support

| `-mimage-format=` | Output | Description |
|---|---|---|
| `elf` | ELF32 | Default internal format, extended for segmented |
| `binary` | Flat binary | Raw image, base address from linker script |
| `com` | DOS `.COM` | Flat binary, origin 0x100, 64K limit enforced |
| `mz` | DOS `MZ` EXE | MZ header, relocation table, segment load image |
| `elks` | ELKS executable | ELKS a.out header format |
| `rom` | BIOS option ROM | Header (55 AA + size), content, checksum byte |
| `omf` | OMF object/library | Watcom/Microsoft-compatible .obj and .lib files |

### Smart defaults by triple

| Triple | Default output |
|---|---|
| `ia16-none-elf` | ELF |
| `ia16-pc-msdos` | `mz` |
| `ia16-unknown-elks` | `elks` |
| `ia16-none-rom` | `rom` |

### OMF — full read and write

- MC: OMF object writer (produce `.obj` directly)
- MC: OMF object reader (consume Watcom/Microsoft `.obj` and `.lib`)
- LLD: link mixed ELF + OMF inputs
- LLD: produce OMF output for interop with external linkers
- OMF library (`.lib`) reading for linking against existing Watcom libraries

### Phase 2 segmented support

- Parse `__seg_` companion symbols and segment metadata
- Resolve segelf relocations
- Segment-aware layout (enforce 64K per segment)
- Emit `DGROUP` symbol for the program's data segment base (required by `__loadds` codegen, see Section 9)
- Diagnose model violations (near call across segments, etc.)
- Linker script extensions for named segments

---

## 8. Clang Frontend

### Driver flags

```
--target=ia16-*
-mmemory-model=tiny|small|medium|compact|large|huge
-mcpu=8086|80186|80286|v20|v30|80386|80486
-mfar-data / -mnear-data
-mfar-code / -mnear-code
```

### IA16TargetInfo

New class in `clang/lib/Basic/Targets/X86.h`:
- `IntWidth = 16`, `LongWidth = 32`, `PointerWidth` per memory model
- Address space map for near/far/huge
- Correct `SizeType`, `PtrDiffType`, `IntPtrType` per model

### Predefined macros

```c
__ia16__
__8086__              // or __80186__, __80286__, __V20__, __V30__
__TINY__              // or __SMALL__, __MEDIUM__, __COMPACT__, __LARGE__, __HUGE__
__NEAR_DATA__         // or __FAR_DATA__
__NEAR_CODE__         // or __FAR_CODE__
```

Plus GCC IA-16 compatibility macros.

### Attributes — all with GNU and C23 `[[clang::...]]` spellings

#### Pointer qualifiers

| GNU syntax | C23 syntax | Purpose |
|---|---|---|
| `__attribute__((near))` | `[[clang::near]]` | Near pointer/function |
| `__attribute__((far))` | `[[clang::far]]` | Far pointer/function |
| `__attribute__((huge))` | `[[clang::huge]]` | Huge pointer (phase 4) |

#### Segment overrides

| GNU syntax | C23 syntax | Purpose |
|---|---|---|
| `__seg_es` | `[[clang::seg_es]]` | Force ES: segment |
| `__seg_cs` | `[[clang::seg_cs]]` | Force CS: segment |
| `__seg_ds` | `[[clang::seg_ds]]` | Force DS: segment |
| `__seg_ss` | `[[clang::seg_ss]]` | Force SS: segment |
| `__seg_fs` | `[[clang::seg_fs]]` | Force FS: (386+) |
| `__seg_gs` | `[[clang::seg_gs]]` | Force GS: (386+) |

#### Function attributes

| GNU syntax | C23 syntax | Purpose |
|---|---|---|
| `__attribute__((interrupt))` | `[[clang::interrupt]]` | ISR handler (no error code, IRET) |
| `__attribute__((exception))` | `[[clang::exception]]` | Exception handler (error code parameter, IRET) |
| `__attribute__((loadds))` | `[[clang::loadds]]` | Load DS from DGROUP on entry |
| `__attribute__((saveregs))` | `[[clang::saveregs]]` | Save all registers on entry |
| `__attribute__((naked))` | `[[clang::naked]]` | No prologue/epilogue (already exists) |

#### Calling conventions

| Keyword | C23 syntax |
|---|---|
| `__cdecl` | `[[clang::cdecl]]` |
| `__pascal` | `[[clang::pascal]]` |
| `__stdcall` | `[[clang::stdcall]]` |
| `__watcall` | `[[clang::watcall]]` |
| `__fastcall` | `[[clang::fastcall]]` |

`__fastcall` behavior is context-dependent: Borland register assignment under `-fborland-extensions`, Microsoft under `-fms-extensions`.

### Builtins

| Builtin | Purpose | Phase |
|---|---|---|
| `__builtin_ia16_int(imm8)` | Software interrupt (INT n) | 3 |
| `__builtin_ia16_cli()` | Disable interrupts | 3 |
| `__builtin_ia16_sti()` | Enable interrupts | 3 |
| `__builtin_ia16_hlt()` | Halt CPU | 3 |
| `__builtin_ia16_chain_intr(far_ptr)` | Chain to old ISR (restore regs + JMP FAR) | 3 |
| `__builtin_ia16_inb(port)` | Port input byte | 3 |
| `__builtin_ia16_inw(port)` | Port input word | 3 |
| `__builtin_ia16_outb(port, val)` | Port output byte | 3 |
| `__builtin_ia16_outw(port, val)` | Port output word | 3 |
| `__builtin_ia16_segment(ptr)` | Extract segment from far pointer | 2 |
| `__builtin_ia16_offset(ptr)` | Extract offset from far pointer | 2 |
| `__builtin_ia16_mkfp(seg, off)` | Construct far pointer from segment:offset | 2 |
| `__builtin_ia16_fmemcpy(dst, src, n)` | Far memory copy | 2 |

#### Bonus: i386+ port I/O builtins (new, small addition)

For consistency with the IA-16 port I/O builtins, add the missing 32-bit equivalents to the existing i386+ target. Clang currently only has MSVC-compatible port I/O in `intrin.h` (gated behind `-fms-extensions`); these builtins work unconditionally.

| Builtin | Purpose | Phase |
|---|---|---|
| `__builtin_ia32_inb(port)` | Port input byte | 3 |
| `__builtin_ia32_inw(port)` | Port input word | 3 |
| `__builtin_ia32_inl(port)` | Port input dword | 3 |
| `__builtin_ia32_outb(port, val)` | Port output byte | 3 |
| `__builtin_ia32_outw(port, val)` | Port output word | 3 |
| `__builtin_ia32_outl(port, val)` | Port output dword | 3 |

---

## 9. Interrupts and System Programming

### Calling software interrupts

Low-level builtin `__builtin_ia16_int(imm8)` emits a bare `INT n` instruction. Register setup is the caller's responsibility via register variables or inline asm:

```c
register unsigned short ax __asm__("ax") = 0x0E41;
__builtin_ia16_int(0x10);
```

Higher-level `int86()` / `int86x()` wrappers provided in the DOS libc overlay.

### ISR handlers — two forms

No error code (standard ISR):
```c
[[clang::interrupt]]
void timer_isr(void) {
    // saves ALL regs, emits IRET
}
```

With error code (exception handler):
```c
[[clang::exception]]
void gpf_handler(unsigned short error_code) {
    // compiler pops error_code, saves regs, emits IRET
}
```

Distinguished by function signature (parameter presence). `[[clang::exception]]` also adds a compile-time check that the error code parameter exists.

Note: Clang already has `__attribute__((interrupt))` for x86-32/64, ARM, and other targets, with target-specific lowering. The IA-16 target provides its own lowering of the same attribute, consistent with how ARM and RISC-V already have target-specific interrupt attribute behavior.

### ISR codegen requirements

- Push/pop all GPRs + DS + ES
- No assumption about DS on entry
- `IRET` instead of `RET`
- Stack frame accounts for FLAGS + CS + IP pushed by CPU (+ error code if exception)
- Diagnose if an interrupt/exception function is called directly

### Interrupt chaining

```c
[[clang::interrupt]]
void new_timer(void) {
    tick_count++;
    __builtin_ia16_chain_intr(old_timer); // restore regs + JMP FAR
}
```

### `__loadds` codegen

```asm
PUSH DS
MOV AX, DGROUP
MOV DS, AX
; ... body ...
POP DS
RET              ; or RETF, depending on near/far status of the function
```

The return instruction (`RET` or `RETF`) is determined by the function's calling convention and near/far status, not by the `loadds` attribute itself.

Requires linker-provided `DGROUP` symbol (see also Section 7 — LLD must emit this symbol during segment layout).

### IVT manipulation (library level)

`_dos_getvect()` / `_dos_setvect()` in DOS libc — simple far pointer reads/writes to `0000:0000 + intno*4`.

---

## 10. Compiler-RT and Runtime

### Phase 1 — freestanding MVP

| Category | Functions |
|---|---|
| 32-bit integer | `__mulsi3`, `__divsi3`, `__udivsi3`, `__modsi3`, `__umodsi3` |
| 32-bit shifts | `__ashlsi3`, `__ashrsi3`, `__lshrsi3` |
| 64-bit integer | `__muldi3`, `__divdi3`, `__udivdi3`, `__moddi3`, `__umoddi3`, `__ashldi3`, `__ashrdi3`, `__lshrdi3` |
| Memory | `memcpy`, `memset`, `memcmp`, `memmove` (near) |
| Software float | Full soft-float suite (deferred until needed) |

### CRT startup objects

One `crt0` variant per target:
- DOS `.COM`: `org 0x100`, PSP set up by DOS
- DOS `MZ`: set up DS/SS, far entry point
- ELKS: ELKS syscall conventions
- ROM: no OS, minimal setup
- Freestanding: user provides `_start`

### Phase 2 — far memory helpers

`__far_memcpy`, `__far_memset`, `__far_memcmp` via ES: segment overrides.

### Phase 3 — libc

- ELKS: integrate with `elks-libc`
- DOS: ISO C base + `libi86`-style overlay (conio.h, interrupt wrappers, etc.)
- Freestanding: builtins + freestanding headers only

---

## 11. Testing Strategy

### Lit/FileCheck tests (every phase)

- IR to assembly: verify instruction selection
- Assembly to object: verify encoding and relocations
- Clang to IR: verify data layout, address spaces, type sizes, calling conventions
- LLD: verify linking, relocation resolution, output formats
- Disassembly round-trip tests
- Test directories: `llvm/test/CodeGen/X86/ia16/`, `clang/test/CodeGen/ia16/`, `clang/test/Driver/ia16/`, `lld/test/ELF/ia16/`

### Emulator test harness (from Phase 1)

Scripts for emulator-based testing, built from day one and formalized into CI in Phase 5:

| Emulator | Validates | Method |
|---|---|---|
| QEMU (`qemu-system-i386`) | Boot sectors, flat binaries, DOS, ELKS | Boot image, check serial output |
| DOSBox/DOSBox-X | DOS `.COM` and `MZ` | Run program, check stdout |
| Bochs | Low-level correctness | Built-in debugger |
| 86box | CPU-model-specific behavior | Validate 8086-strict code |

### Binary comparison against OpenWatcom

Compile same C source with both compilers, compare instruction selection and ABI layout as sanity reference.

### Phased test milestones

| Phase | Key test |
|---|---|
| 0 | `clang --target=ia16-none-elf -S -emit-llvm` produces correct IR |
| 1 | C with calls, locals, loops to flat binary, boots and runs in QEMU |
| 1+ | Program writes "Hello" to VGA memory, visible in QEMU |
| 2 | Far pointer dereference works, medium/large model runs |
| 3 | `clang --target=ia16-pc-msdos -o hello.exe hello.c` runs in DOSBox |
| 4 | Mixed LLVM + Watcom linked program runs in DOSBox |

---

## 12. Implementation Phases

### Phase 0: Target Skeleton

- `ia16` arch enum in Triple
- Triple parsing for `ia16`, `i8086`, `i80186`, `i80286`, `v20`, `v30`
- Data layout string for small model
- `IA16TargetInfo` in Clang with correct type sizes
- Backend registration (`getTheIA16Target()`)
- Driver accepts `--target=ia16-none-elf`
- Predefined macros

**Exit criterion:** `clang --target=ia16-none-elf -S -emit-llvm` produces correct IR for an empty function.

### Phase 1: Near-Only MVP

- CPU subtarget definitions (8086, 80186, 80286, V20, V30)
- ISA feature gating (no 186+ instructions on 8086)
- 8086 addressing mode constraints in register allocator
- 16-bit frame lowering (BP/SP, near prologues/epilogues)
- Near cdecl calling convention
- ISel legalization: i8/i16 legal, i32/i64 expanded
- compiler-rt integer builtins for IA-16 (initially hand-written assembly stubs; C implementations replace them once the backend is self-sufficient)
- MC emission: correct 16-bit encoding, R_386_16/R_386_PC16 relocations (R_386_8/R_386_PC8 inherited from existing i386 MC layer)
- LLD: 16-bit address range enforcement, flat binary output
- Tiny/small memory models
- Minimal CRT (`crt0.o` for freestanding)
- Emulator test harness scripts (QEMU boot tests from day one)
- Lit tests

**Exit criterion:** compile C with function calls, locals, loops, 32-bit arithmetic to flat binary, boots and produces correct output in QEMU.

### Phase 2: Segmented ABI

- Address spaces 1/3/5/6 wired up
- `__near`/`__far` qualifiers and `[[clang::...]]` attributes
- Far pointer representation (segment:offset in DX:AX)
- Far call/return codegen (CALL FAR, RETF)
- Far data access lowering (ES: override, pseudo-instruction expansion)
- Medium/compact/large memory models
- `-mmemory-model=` flag
- Segelf relocations (R_386_SEG16, etc.)
- LLD segmented layout and segment-base resolution
- Far memory helpers in compiler-rt

**Exit criterion:** medium/large model code with far pointers compiles and runs correctly.

### Phase 3: Turnkey Output Formats + Hosted Targets

- LLD native output: `.COM`, `MZ`, ELKS, option ROM
- Smart defaults by triple
- DOS CRT variants
- ELKS CRT + `elks-libc` integration
- DOS libc base + `libi86`-style overlay
- `__interrupt`, `[[clang::exception]]`, `__loadds`, `__saveregs`
- `__builtin_ia16_int()`, `__builtin_ia16_chain_intr()`
- Port I/O builtins (IA-16 + ia32 bonus)
- `__builtin_ia16_cli/sti/hlt`
- `__builtin_ia16_segment/offset/mkfp`
- IVT helpers in DOS libc
- Calling conventions: `__pascal`, `__stdcall`, `__watcall`, `__fastcall`

**Exit criterion:** `clang --target=ia16-pc-msdos -o hello.exe hello.c` runs in DOSBox. ELKS binary runs under ELKS in QEMU.

### Phase 4: Interop and Advanced Features

- OMF object reader/writer in MC
- LLD reads OMF `.obj` and `.lib` files
- LLD writes OMF output
- Link Watcom objects with LLVM code
- Huge model (huge pointers, normalized arithmetic)
- 286 protected mode builtins (LGDT, LIDT, etc.)
- Segment override qualifiers (`__seg_es`, etc.)
- `__based` pointer support (stretch)

**Exit criterion:** link a mixed LLVM + Watcom program, run in DOSBox.

### Phase 5: Completeness and Polish

- 8087/80287/80387 FPU support
- 80-bit `long double`
- Comprehensive x86 builtin/intrinsic audit (close gaps across all of x86)
- DWARF debug info for IA-16
- C++ freestanding (`-fno-exceptions -fno-rtti`)
- Emulator-based CI pipeline (formalize Phase 1 scripts into proper CI)
- Documentation

---

## Key Design Decisions Summary

1. Do not redefine current `-m16`. Keep it as `.code16gcc` compatibility mode.
2. Create a real `ia16` architecture enum. Accept `i8086`, `i80186`, `i80286`, `v20`, `v30` as triple arch strings.
3. Use LLVM address spaces to model near/far/huge pointer semantics.
4. Use extended ELF32/i386 as the canonical internal object format.
5. LLD produces all output formats natively — no post-processing required.
6. Full OMF read/write support for Watcom/Microsoft interop.
7. Start depth-first: thin vertical slice to bootable binary, then widen.
8. Emulator test harness from day one.
9. All attributes available in both GNU `__attribute__` and C23 `[[clang::...]]` syntax.
10. Low-level interrupt builtin + library wrappers (not a rich compiler intrinsic).
11. Two ISR forms: `[[clang::interrupt]]` (no error code) and `[[clang::exception]]` (with error code).
