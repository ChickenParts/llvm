# Phase 2a: Far Pointers and Far Call/Return

## Overview

Add `__far` pointer support to the IA-16 backend. Far pointers are 32-bit segment:offset values that can address memory beyond a single 64K segment. This enables the medium, compact, and large memory models (Phase 2b) and is required for DOS, BIOS, and any code that accesses memory outside the default segment.

Phase 2a covers the compiler-side changes: address space wiring, Clang qualifiers, backend codegen for far access and far calls. Phase 2b (separate spec) covers memory models, segelf relocations, and LLD changes.

## Address Spaces

Phase 2a activates two address spaces already defined in the data layout:

| AS | Pointer size | Purpose |
|---|---|---|
| 3 | 32-bit | Explicit `__far` data pointer (segment:offset) |
| 6 | 32-bit | Explicit `__far` code pointer (segment:offset) |

AS0/AS1 remain 16-bit (small model) until Phase 2b.

## Far Pointer Representation

**In memory:** 4 bytes, little-endian: `[offset_lo, offset_hi, segment_lo, segment_hi]`. Matches `LES`/`LDS` instruction format.

**In registers:** DX:AX — DX holds segment, AX holds offset. For the register allocator, a far pointer is an i32 value that splits into two i16 registers.

**In LLVM IR:** `ptr addrspace(3)` for far data, `ptr addrspace(6)` for far code. Pointer operations use i32 arithmetic.

## Far Data Access

### Memory-based far pointers (common case)

When the far pointer is in a memory location (local variable, struct field), use `LES`/`LDS` to atomically load both segment and offset:

```asm
les  di, [p]       ; LES: offset→DI, segment→ES
mov  ax, es:[di]   ; load through ES:DI
```

`LES` loads the offset into a GR16_ADDR register (BX, BP, SI, DI) and the segment into ES. `LDS` loads into DS instead of ES.

### Register-based far pointers

When the far pointer is already in registers (DX:AX, e.g., returned from a function), use pseudo-instructions that expand late:

```asm
mov  es, dx        ; load segment
mov  di, ax        ; offset into addressable register
mov  ax, es:[di]   ; load through ES:DI
```

Pseudo-instructions `FAR_LOAD16`, `FAR_LOAD8`, `FAR_STORE16`, `FAR_STORE8` handle this expansion.

### Segment override encoding

The X86 MC layer already handles segment override prefixes. The 5th operand of the X86 memory addressing mode (SEGMENT_REG) is set to `X86::ES` for far data accesses. The encoder emits the `26h` (ES:) prefix automatically.

### Register constraints

- `LES`/`LDS` destination must be in GR16_ADDR (BX, BP, SI, DI)
- ES is caller-saved (already in our ABI)
- Far data access clobbers ES

## Far Function Calls and Returns

### Calling a far function

```asm
pushw $42          ; push args (same as near)
call far func      ; CALL FAR — pushes CS:IP (4 bytes)
addw  $2, %sp      ; caller cleans args (same as near cdecl)
```

### Far function prologue

```asm
pushw %bp
movw  %sp, %bp
; args at BP+6 (2 bytes saved BP + 4 bytes CS:IP return address)
```

### Far function epilogue

```asm
popw  %bp
retfw              ; RETF — pops IP then CS
```

### Near vs far determination

The callee's function pointer address space determines near/far:
- `ptr addrspace(0)` or `ptr addrspace(5)` → near: `CALL` / `RET`
- `ptr addrspace(6)` → far: `CALL FAR` / `RETF`

The `__far` attribute on a function sets its address space to 6 in Clang.

### Calling convention

`CC_IA16_Far` — identical to `CC_IA16` for argument layout (all args on stack, 2-byte slots, right-to-left). The only difference is the return address size (4 bytes vs 2 bytes), which affects the first argument's offset from BP (+6 vs +4).

`RetCC_IA16` is shared between near and far (returns in AX/DX:AX regardless).

## New Pseudo-Instructions

| Pseudo | Expands to | Purpose |
|---|---|---|
| `FARCALL16i` | `CALL FAR seg:off` (9Ah) | Direct far call |
| `FARCALL16m` | `CALL FAR m32` (FFh /3) | Indirect far call through memory |
| `FAR_LOAD16` | `MOV ES, seg` + `ES: MOV r16, [off]` | Far load from register pair |
| `FAR_LOAD8` | `MOV ES, seg` + `ES: MOV r8, [off]` | Far byte load from register pair |
| `FAR_STORE16` | `MOV ES, seg` + `ES: MOV [off], r16` | Far store from register pair |
| `FAR_STORE8` | `MOV ES, seg` + `ES: MOV [off], r8` | Far byte store from register pair |

Existing instructions reused:
- `LRET16` (RETF, opcode CBh) — already in X86InstrControl.td
- `LRETI16` (RETF imm16, opcode CAh) — already in X86InstrControl.td
- `LES16rm` — LES instruction, already defined in X86 backend
- `LDS16rm` — LDS instruction, already defined in X86 backend

## addrspacecast Lowering

### near → far (AS2 → AS3)

Synthesize segment from DS:
```asm
mov  ax, near_ptr   ; offset
mov  dx, ds          ; segment = current DS
; result: DX:AX is the far pointer
```

### far → near (AS3 → AS2)

Drop segment, keep offset:
```asm
mov  ax, far_ptr_lo  ; offset only
; emit warning: losing segment information
```

### code near → far (AS5 → AS6)

```asm
mov  ax, near_fptr   ; offset
mov  dx, cs           ; segment = current CS
```

## Clang Frontend Changes

### Type qualifiers

`__far` and `__near` are compiler keywords. For compatibility with existing 16-bit code:

| Keyword | Aliases (predefined macros) | C23 syntax | Effect |
|---|---|---|---|
| `__near` | `near`, `_near`, `NEAR` | `[[clang::near]]` | Force pointer to AS2 (data) or AS5 (code) |
| `__far` | `far`, `_far`, `FAR` | `[[clang::far]]` | Force pointer to AS3 (data) or AS6 (code) |
| `__huge` | `huge`, `_huge`, `HUGE` | `[[clang::huge]]` | Phase 4 — normalized far pointer |

### Application rules

- `int __far *p` — `p` is a 32-bit far pointer (AS3). `*p` accessed via segment:offset.
- `void __far func()` — `func` is a far function (AS6). Called via `CALL FAR`, returns via `RETF`.
- `void (__far *fp)()` — `fp` is a 32-bit far function pointer (AS6). The `__far` goes INSIDE the parentheses with `*`, matching Watcom/MSVC syntax.
- `int *p` — `p` is default pointer (AS0), size depends on memory model. In small model (Phase 2a default), this is 16-bit near.

### Multi-declarator behavior

`char __far *a, *b;` — following Watcom/MSVC convention, only `a` is far; `b` uses the default pointer type. To make both far: `char __far *a, __far *b;`. This differs from gcc-ia16's named-address-space approach where both would be far.

### Function pointer near/far matching

The near/far-ness of a function pointer MUST match the function's calling convention. A near pointer to a far function or a far pointer to a near function is diagnosed as an error. This matches Watcom/MSVC/Digital Mars behavior.

### Far pointer arithmetic

Far pointer arithmetic only modifies the OFFSET. The segment is never changed. If offset wraps past 0xFFFF, it wraps to 0x0000 within the same segment. This means a single far pointer can address at most 64K within its segment. Normalized (huge) pointer arithmetic is Phase 4.

### Far pointer comparison

`==` and `!=` compare the raw 32-bit value (segment:offset). Two far pointers with different segment:offset values may point to the same physical address (e.g., 1000:0100 and 1010:0000 both = physical 0x10100). Relational operators (`<`, `>`) compare raw values. This matches Watcom/MSVC.

### Builtins and compatibility macros

Low-level builtins (always available):

| Builtin | Signature | Purpose |
|---|---|---|
| `__builtin_ia16_mkfp(seg, off)` | `(unsigned short, unsigned short) → void __far *` | Construct far pointer |
| `__builtin_ia16_segment(ptr)` | `(void __far *) → unsigned short` | Extract segment |
| `__builtin_ia16_offset(ptr)` | `(void __far *) → unsigned short` | Extract offset |

These map to simple bit manipulation on the i32 far pointer value:
- `mkfp(seg, off)` = `(seg << 16) | off`
- `segment(ptr)` = `ptr >> 16`
- `offset(ptr)` = `ptr & 0xFFFF`

Compatibility macros (provided in `<dos.h>` header, matching Watcom/MSVC/Borland):

```c
#define MK_FP(seg, off) __builtin_ia16_mkfp((seg), (off))
#define FP_SEG(p)       __builtin_ia16_segment((p))
#define FP_OFF(p)       __builtin_ia16_offset((p))
```

### Attribute implementation

Define `near` and `far` in `Attr.td` with GNU `__attribute__((near/far))` and C23 `[[clang::near/far]]` spellings. Sema maps them to the correct address space. Predefine `far`, `_far`, `near`, `_near` as macros expanding to `__far`/`__near`.

## Testing

### Lit tests
- `far-pointer-load.ll` — far data load via LES + ES: override
- `far-pointer-store.ll` — far data store
- `far-call.ll` — CALL FAR / RETF
- `addrspacecast.ll` — near↔far conversion
- `far-builtins.c` — mkfp, segment, offset

### QEMU test
- Program that uses `__far` pointer to write to VGA memory at `B800:0000`
- Verifiable via QEMU serial output (write char to VGA, read back via far pointer, confirm match)

## Implementation Order

1. Wire up AS3/AS6 in IA16AddrSpaceMap
2. Add `__near`/`__far` qualifiers to Clang Sema
3. Add builtins (mkfp, segment, offset)
4. Add far data access patterns (LES + ES: override, FAR_LOAD pseudos)
5. Add far call/return patterns (FARCALL16, RETF16)
6. Add CC_IA16_Far calling convention (BP+6 arg offset)
7. Add addrspacecast lowering
8. Lit tests and QEMU VGA test
