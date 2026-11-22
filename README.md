# Metachicken LLVM

**Metachicken LLVM** is the maintained integration fork of upstream LLVM `main`
for ChickenParts (`metachicken` is the canonical integration and default
branch). It combines a first-class **IA-16 (16-bit x86)** backend,
GCC-compatible **`scalar_storage_order`** support, **M68k Classic Macintosh and
NeXTSTEP** toolchains, **Windows CE ARM**, an experimental **VAX** backend, and
targeted language/runtime extensions on top of current upstream LLVM.

## At a Glance

| Area | Highlights | Documentation |
| --- | --- | --- |
| **IA-16 Backend** | True 16-bit x86 ABI (`8086`–`i486`+), segmented memory (`__near`/`__far`/`__huge`), all 5 memory models, MZ/NE/ELKS/ROM/OMF/ELF linking, Full & Thin LTO, DOS runtime | [IA16CurrentStatus.md](llvm/docs/IA16CurrentStatus.md), [IA16DOSRuntime.md](llvm/docs/IA16DOSRuntime.md), [IA16MZ.md](llvm/docs/IA16MZ.md) |
| **`scalar_storage_order`** | GCC-compatible big/little-endian storage order for C/ObjC `struct`/`union` & `typedef` views, pragmas, `-fsso-struct`, atomics, and DWARF endianity | [`ScalarStorageOrderDocs`](clang/include/clang/Basic/AttrDocs.td) |
| **M68k: Classic Mac & NeXTSTEP** | Turnkey `m68k-apple-classic` `CODE`-resource toolchain, native big-endian M68k Mach-O for `m68k-next-nextstep`, opt-in native M68k FPU (`+native-fpu` / Linux `-mhard-float`), ELF M68k dynamic/MultiGOT/IFUNC | [mac68k/README.md](llvm/utils/mac68k/README.md), [NeXTSTEPBringup.md](llvm/docs/NeXTSTEPBringup.md), [M68kNativeFPU.md](llvm/docs/M68kNativeFPU.md), [M68kDynamic.md](lld/docs/ELF/M68kDynamic.md) |
| **Windows CE ARM** | Legacy ARMv4/ARMv4T COFF (`IMAGE_FILE_MACHINE_ARM`), `llvm-dlltool -m arm-wince`, and `lld-link /subsystem:windowsce,3.00` | [WindowsCEARM.md](llvm/docs/WindowsCEARM.md) |
| **VAX Backend** | Experimental `vax` backend & `elf32vax` LLD emulation validated on a bounded bare-metal boot subset under SIMH | [VAXBackendStatus.md](llvm/docs/VAXBackendStatus.md) |
| **Language & ABI Extensions** | Teratoma Objective-C runtime (`-fobjc-runtime=teratoma-1.0`), opt-in historical GNU C / NeXT flags, VC++ 2.x x86 C++ exception ABI | [LanguageExtensions.md](clang/docs/LanguageExtensions.md), [VC2ExceptionABI](llvm/docs/plans/VC2ExceptionABI-2026-10-23.md) |

---

## Building

### Minimal IA-16 / `scalar_storage_order` Build

```bash
cmake -G Ninja -S llvm -B build \
  -DCMAKE_BUILD_TYPE=Release \
  -DLLVM_TARGETS_TO_BUILD="X86" \
  -DLLVM_ENABLE_PROJECTS="clang;lld"
ninja -C build clang lld llc llvm-mc llvm-objdump
```

### Multi-Target Build (with M68k, ARM, PowerPC, etc.)

```bash
cmake -G Ninja -S llvm -B build \
  -DCMAKE_BUILD_TYPE=Release \
  -DLLVM_TARGETS_TO_BUILD="X86;ARM;AArch64;PowerPC;Mips;RISCV;LoongArch" \
  -DLLVM_EXPERIMENTAL_TARGETS_TO_BUILD="M68k" \
  -DLLVM_ENABLE_PROJECTS="clang;lld"
ninja -C build clang lld llc llvm-mc llvm-ar llvm-objcopy llvm-objdump llvm-readobj
```

Maintained CMake cache profiles for building `compiler-rt` builtins alongside
the toolchain live in [`clang/cmake/caches/IA16Builtins.cmake`](clang/cmake/caches/IA16Builtins.cmake)
and [`clang/cmake/caches/RoosterBuiltins.cmake`](clang/cmake/caches/RoosterBuiltins.cmake).
See [llvm/docs/SharedBuild.md](llvm/docs/SharedBuild.md) for full build,
`compiler-rt` builtins, and IA-16 DOS sysroot instructions.

---

## `scalar_storage_order` (Byte-Order Control)

Clang in this fork implements GCC-compatible `scalar_storage_order` for C and
Objective-C, allowing records to map directly onto network protocols, firmware
structures, hardware descriptors, and on-disk formats with an explicit byte
order. Byte-swapping is inserted automatically only when the effective order
differs from the target's native endianness.

### Attribute, Typedef Views, Pragma, and Driver Flag

```c
// Explicit per-record storage order
struct __attribute__((scalar_storage_order("big-endian"))) ipv4_hdr {
    unsigned char  ver_ihl;
    unsigned char  tos;
    unsigned short total_len;
    unsigned short id;
    unsigned short flags_frag;
    unsigned char  ttl;
    unsigned char  proto;
    unsigned short checksum;
    unsigned int   src_addr;
    unsigned int   dst_addr;
};

// Independent storage-order view via typedef (without altering the underlying record)
struct raw_desc {
    unsigned short tag;
    unsigned int   length;
};
typedef struct raw_desc __attribute__((scalar_storage_order("big-endian"))) be_desc_t;
typedef struct raw_desc __attribute__((scalar_storage_order("little-endian"))) le_desc_t;
```

You can also set the default order for subsequent record definitions via pragma
or for an entire translation unit via the driver:

```c
#pragma scalar_storage_order big-endian     // or little-endian / default
#pragma GCC scalar_storage_order big-endian // compatibility alias
```

```bash
clang -fsso-struct=big-endian -O2 packet.c -c   # big-endian | little-endian | native
```

### Key Semantics

- **Affected types**: Arithmetic scalar fields, bit-fields, complex components
  (each component converted independently), and arrays whose ultimate element
  type is arithmetic. Atomic loads, stores, and read-modify-write operations
  execute in the logical value domain while preserving ABI padding.
- **Unaffected types**: Pointers, member pointers, vectors, and nested
  `struct`/`union` objects retain their native representation (nested records
  may declare their own `scalar_storage_order`).
- **Type safety & diagnostics**:
  - Taking the address of an affected scalar leaf is a hard error.
  - Incompatible aggregate views, pointer conversions crossing native/reverse
    views, escaping scalar-array decays, and incompatible union members
    diagnose `-Wscalar-storage-order`.
  - Non-null relocatable pointers in static initializers of reverse-order
    aggregates are rejected (matching GCC).
- **Debug info**: Affected scalar leaves, typedef views, and enumerations emit
  the corresponding DWARF endianity attributes.
- **Language scope**: C and Objective-C only; ignored with a diagnostic in C++
  modes, matching GCC.

Full specification: [`ScalarStorageOrderDocs` in `clang/include/clang/Basic/AttrDocs.td`](clang/include/clang/Basic/AttrDocs.td).

---

## IA-16 Backend (16-bit x86)

A first-class 16-bit x86 (IA-16) backend for LLVM, Clang, and LLD targeting the
8086 family and later real-mode x86 CPUs with a true 16-bit C ABI, segmented
memory, and DOS/firmware-oriented output formats. This is **not** `.code16gcc`
compatibility mode.

### Quick Start

```bash
# Compile a DOS program
cat > hello.c << 'EOF'
void main(void) {
    static const char msg[] = "Hello, DOS!$";
    __asm__ volatile(
        "movw %0, %%dx\n\tmovb $0x09, %%ah\n\tint $0x21"
        : : "r"(msg) : "ax", "dx"
    );
}
EOF

# Single-command compile (via MSDOS toolchain)
build/bin/clang --target=ia16-pc-msdos -march=8086 -O1 hello.c -o hello.exe

# Or manual pipeline
build/bin/clang --target=ia16 -march=8086 -ffreestanding -emit-llvm -S -O1 hello.c -o hello.ll
build/bin/llc -mtriple=ia16 -mcpu=8086 -O1 hello.ll -o hello.s
build/bin/llvm-mc -triple=ia16 -filetype=obj hello.s -o hello.o
build/bin/llvm-mc -triple=ia16 -filetype=obj crt0.S -o crt0.o
build/bin/ld.lld -m elf_ia16 crt0.o hello.o -o hello.exe --oformat mz
```

### Supported Targets

#### CPU Targets

| CPU | Flag | Status |
| --- | --- | --- |
| Intel 8086 | `-mcpu=8086` | Baseline; no 186+ instructions |
| Intel 80186 | `-mcpu=80186` | 186 instruction floor |
| Intel 80286 | `-mcpu=80286` | 286 instruction floor |
| NEC V20 | `-mcpu=v20` | NEC/186-compatible floor |
| NEC V30 | `-mcpu=v30` | NEC/186-compatible floor |
| Intel 80386 | `-mcpu=i386` | 386 instruction floor in 16-bit mode |
| Intel 80486 | `-mcpu=i486` | Highest CPU in the canonical release matrix |
| Intel Pentium | `-mcpu=pentium` | Recognized diagnostic/frontend boundary |
| Intel Pentium MMX | `-mcpu=pentium-mmx` | Recognized diagnostic/frontend boundary |

The canonical release matrix currently ends at 80486. Recognition of a later
CPU name is not by itself a claim that every later feature has completed release
acceptance.

#### Output Triples

| Triple | Description |
| --- | --- |
| `ia16` | Bare metal / freestanding |
| `ia16-pc-msdos` | DOS hosted (MZ EXE default) |
| `ia16-unknown-elks` | ELKS Linux hosted (a.out default) |

#### Output Formats (LLD `--oformat`)

| Format | Flag | Description |
| --- | --- | --- |
| MZ EXE | `--oformat mz` | DOS executable with relocation table |
| NE | `--oformat ne` | Windows 3.x / OS/2 1.x New Executable |
| ELKS a.out | `--oformat elks` | ELKS Linux executable |
| BIOS ROM | `--oformat rom` | Option ROM with `55AA` header + checksum |
| Flat binary | `--oformat binary` | Raw binary (`.COM` at base `0x100`) |
| OMF `.obj` | `--oformat omf` | Watcom/Microsoft/Borland object file |
| ELF | (default) | GNU-compatible ELF32 identity (`EM_386`) with IA-16 segmented `R_386_*` extensions |

`llvm-objdump` and `llvm-readobj` can read all of these formats for disassembly
and inspection: ELF, OMF `.obj`, OMF `.lib` archives, MZ EXE, NE, and ELKS
a.out.

### Memory Models & Segmented Memory

```bash
clang --target=ia16-pc-msdos -mmemory-model=small    # default: near code, near data
clang --target=ia16-pc-msdos -mmemory-model=tiny     # single 64K segment (.COM)
clang --target=ia16-pc-msdos -mmemory-model=medium   # far code, near data
clang --target=ia16-pc-msdos -mmemory-model=compact  # near code, far data
clang --target=ia16-pc-msdos -mmemory-model=large    # far code, far data
```

Each model defines the corresponding preprocessor macro (`__SMALL__`,
`__TINY__`, etc.) and selects the matching DataLayout. All five models support
native linking, Full LTO, and Thin LTO with matching `compiler-rt` builtins and
Newlib/libgloss DOS runtimes (see [IA16DOSRuntime.md](llvm/docs/IA16DOSRuntime.md)
and [IA16LTO.md](llvm/docs/IA16LTO.md)).

```c
// Pointer qualifiers
int __near *np;     // 16-bit offset, DS-relative (address space 2)
int __far  *fp;     // 32-bit seg:off pair (address space 3)
int __huge *hp;     // 32-bit seg:off, normalized (address space 4)

// Far pointer builtins
__far void *p = __builtin_ia16_mkfp(0xB800, 0x0000);  // construct seg:off
unsigned short seg = __builtin_ia16_segment(p);       // extract segment
unsigned short off = __builtin_ia16_offset(p);        // extract offset

// Segment override qualifiers
__seg_es unsigned char *vga = (__seg_es unsigned char *)0;  // ES: override
__seg_cs const char *rom;                                   // CS: override
__seg_ss int *stack_var;                                    // SS: override
```

### Calling Conventions

| Convention | Keyword | Args | Cleanup | Registers |
| --- | --- | --- | --- | --- |
| C (cdecl) | (default) | R→L stack | Caller | — |
| Far cdecl | `__far` function | R→L stack | Caller | `LRETW` |
| Pascal | `__pascal` | L→R stack | Callee (`RET n`) | — |
| Stdcall | `__stdcall` | R→L stack | Callee (`RET n`) | — |
| Watcall | `__watcall` | `AX,DX,BX,CX` then stack | Callee | Watcom compat |

Return values: `i8` → `AL` (promoted to `AX`), `i16` → `AX`, `i32` → `DX:AX`.
See [IA16CallingConventions.md](llvm/docs/IA16CallingConventions.md).

### System Programming

```c
// Hardware / BIOS builtins
__builtin_ia16_int(0x21);                       // INT n
__builtin_ia16_cli();                           // CLI
__builtin_ia16_sti();                           // STI
__builtin_ia16_hlt();                           // HLT
unsigned char b = __builtin_ia16_inb(0x3F8);    // IN byte
unsigned short w = __builtin_ia16_inw(0x3F8);   // IN word
__builtin_ia16_outb(0x3F8, 'A');                // OUT byte
__builtin_ia16_outw(0x3F8, 0x1234);             // OUT word

// Interrupt handler (full register save/restore + IRET)
__attribute__((interrupt))
void timer_isr(void) {
    // ...
}

// Function attributes
__attribute__((ia16_near))   // Force near calling
__attribute__((ia16_far))    // Force far calling
__attribute__((ia16_huge))   // Huge pointer model
__attribute__((loadds))      // Push DS, load DGROUP on entry
__attribute__((saveregs))    // Save all registers on entry
```

See [IA16Interrupts.md](llvm/docs/IA16Interrupts.md) for interrupt context,
stack switching, and flags details.

### 8086 Compatibility, DOS Segment Model, and `compiler-rt`

- **Strict 8086 codegen (`-mcpu=8086`)**: No 80186+ (`PUSH imm`, `ENTER`/`LEAVE`)
  or 80386+ (`SHLD`, `SETcc`, `MOVZX`) instructions; 8086-only addressing modes
  (`[BX]`, `[BP]`, `[SI]`, `[DI]`, `[BX|BP+SI|DI]`) and forced frame pointer.
- **DOS segment model**: `.rodata` merged into `.data`, linker-defined
  `__DGROUP__`, contiguous layout without page-alignment gaps, sensible defaults
  without a custom linker script. Native MZ output uses separate near code and
  DGROUP offsets and a configurable 4 KB stack (see [IA16MZ.md](llvm/docs/IA16MZ.md)).
- **Pure 8086 `compiler-rt` builtins**: 32-bit (`__mulsi3`, `__divsi3`,
  `__udivsi3`, `__modsi3`, `__umodsi3`, `__ashlsi3`, `__ashrsi3`, `__lshrsi3`),
  64-bit (`__muldi3`, `__divdi3`, `__udivdi3`, `__moddi3`, `__umoddi3`,
  `__ashldi3`, `__ashrdi3`, `__lshrdi3`), and `__far_memcpy`.

### IA-16 Testing & Acceptance Status

```bash
# Run lit CodeGen tests
for t in llvm/test/CodeGen/X86/ia16/*.ll; do
  build/bin/llc -mtriple=ia16 -mcpu=8086 -O1 "$t" -o /dev/null && echo "OK: $t"
done

# Boot sector test (QEMU, headless)
build/bin/ld.lld -m elf_ia16 -T boot.ld crt0-boot.o main.o -o boot.bin --oformat binary
qemu-system-i386 -drive file=boot.bin,format=raw,if=floppy -display none -nographic -serial mon:stdio

# DOS test (DOSBox-X)
build/bin/ld.lld -m elf_ia16 crt0-dos.o main.o -o hello.exe --oformat mz
dosbox-x -c "hello.exe" -c exit
```

Acceptance checkpoints (including the 1,800-cell compiler matrix, foreign-tool
consumers such as WLINK/JWlink/Microsoft LINK/GNU binutils, and all-model DOS
runtime qualification under 86Box) are tracked per immutable commit in
[llvm/docs/IA16CurrentStatus.md](llvm/docs/IA16CurrentStatus.md) and
[llvm/docs/IA16ReleaseAcceptance.md](llvm/docs/IA16ReleaseAcceptance.md).
86Box is the required full-system release gate; passing 86Box runs are
full-system emulation results rather than physical-hardware claims.

---

## M68k: Classic Macintosh & NeXTSTEP

### Classic 68k Macintosh (`m68k-apple-classic`)

An in-tree end-to-end toolchain for Classic Mac OS that keeps standard
big-endian ELF32/M68k objects through compilation, LTO, and static linking,
then packages resident and multi-segment images into Classic Segment Manager
`CODE` resources:

- Tools installed alongside Clang when `M68k` is enabled: `clang --target=m68k-apple-classic`,
  `mac68k-link`, `llvm-mac68k-pack`, `llvm-mac68k-rez`, `llvm-mac68k-verify`,
  `llvm-mac68k-segment`, and `llvm-mac68k-libc`.
- Full documentation: [llvm/utils/mac68k/README.md](llvm/utils/mac68k/README.md).

### NeXTSTEP & M68k Platform Enhancements

- **Native M68k Mach-O (`m68k-next-nextstep`)**: Native 32-bit big-endian
  Mach-O object emission in MC and static executable linking in LLD targeting
  NeXT black hardware (see [llvm/docs/NeXTSTEPBringup.md](llvm/docs/NeXTSTEPBringup.md)).
- **Opt-in Native M68k FPU**: Preserves soft-float by default while enabling
  68881/68882/68040/68060 FPU inline assembly via `+native-fpu` and the Linux
  `-mhard-float` FP0-return ABI with dedicated `compiler-rt` builtins (see
  [llvm/docs/M68kNativeFPU.md](llvm/docs/M68kNativeFPU.md)).
- **M68k ELF Dynamic Linking**: Dynamic linking, MultiGOT, and IFUNC support in
  LLD (see [lld/docs/ELF/M68kDynamic.md](lld/docs/ELF/M68kDynamic.md),
  [lld/docs/M68kMultiGOT.md](lld/docs/M68kMultiGOT.md), and
  [llvm/docs/M68kChickenOSIFunc.rst](llvm/docs/M68kChickenOSIFunc.rst)).

---

## Additional Targets & Extensions

- **Windows CE ARM (`armv4-unknown-windowsce`, `armv4t-unknown-windowsce`)**:
  Bounded legacy ARMv4/ARMv4T A32 COFF path using `IMAGE_FILE_MACHINE_ARM`
  (`0x1c0`), `llvm-dlltool -m arm-wince`, and `lld-link /machine:arm /subsystem:windowsce,3.00`
  with fixed-image CE loader defaults. See [llvm/docs/WindowsCEARM.md](llvm/docs/WindowsCEARM.md).
- **Experimental VAX Backend**: Bounded integer/boot subset (`elf32vax` LLD
  emulation, GNU-calibrated PC-relative fixups) validated on the pinned Rooster
  boot path under SIMH. See [llvm/docs/VAXBackendStatus.md](llvm/docs/VAXBackendStatus.md).
- **Teratoma Objective-C Runtime**: Project-owned `-fobjc-runtime=teratoma-1.0`
  runtime selection in Clang.
- **Opt-in Historical GNU C / NeXT Compatibility Flags**: Bounded, default-off
  C/Objective-C compatibility options for compiling historical system sources
  without rewriting them (`-fgnu-lvalue-casts`, `-fgnu-conditional-lvalues`,
  `-fgnu-zero-ifdef`, `-fgnu-prototype-pointer-conversion`,
  `-fgnu-implicit-function-redeclarations`, `-fgnu-static-redecl`,
  `-fgnu-block-scope-static-function-decl`, `-fgnu-object-redecl-qualifiers`,
  `-fnext-argument-evaluation-order`). See [clang/docs/LanguageExtensions.md](clang/docs/LanguageExtensions.md).
- **VC++ 2.x x86 C++ Exception ABI**: Opt-in legacy MSVC 2.x exception metadata
  (`__CxxFrameHandler` / `0x19930520`) for 32-bit Windows targets while keeping
  the modern MSVC ABI unchanged. See [llvm/docs/plans/VC2ExceptionABI-2026-10-23.md](llvm/docs/plans/VC2ExceptionABI-2026-10-23.md).

---

## Project Structure

```text
llvm/lib/Target/X86/                 # IA-16 backend (ISel, frame lowering, pseudo expansion)
llvm/lib/Target/M68k/                # M68k backend (Mach-O writer, native FPU, ELF/NeXT/Mac)
llvm/lib/Target/VAX/                 # Experimental VAX backend
llvm/lib/Object/                     # OMF/MZ/NE/ELKS readers + OMF writer, CE ARM COFF
llvm/include/llvm/Object/            # Format headers (OMF.h, MZObjectFile.h, etc.)
llvm/utils/mac68k/                   # Turnkey Classic 68k Macintosh packager, rez, libc & docs
clang/include/clang/AST/ScalarStorageOrder.h  # scalar_storage_order AST/Sema/CodeGen support
clang/lib/Basic/Targets/X86.h        # IA16TargetInfo (address spaces, memory models)
clang/lib/Driver/ToolChains/         # MSDOS.cpp, ELKS.cpp, and target toolchains
clang/cmake/caches/                  # IA16Builtins.cmake, RoosterBuiltins.cmake
lld/ELF/Arch/IA16.cpp                # IA-16 linker target (relocations, segment layout)
lld/ELF/Writer.cpp                   # MZ/NE/ELKS/ROM/OMF output writers
compiler-rt/lib/builtins/ia16/       # Pure 8086 32-bit, 64-bit, and far memory builtins
ia16-tests/                          # IA-16 CRT0 files, end-to-end tests, examples
```

## Workflow & Upstream Tracking

This fork follows a **branch-first, rebase-first** workflow anchored on
`metachicken` against `upstream/main`. See [AGENTS.md](AGENTS.md) for
contributor workflow rules and
[docs/superpowers/plans/2026-09-09-metachicken-integration.md](docs/superpowers/plans/2026-09-09-metachicken-integration.md)
for the integration history.
