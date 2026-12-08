# ChickenParts LLVM

**ChickenParts LLVM** is a fork of upstream LLVM `main` (`metachicken` is the integration and default branch). It adds a 16-bit x86 (IA-16) backend, GCC-compatible `scalar_storage_order` support, 32-bit x86 protected-mode and Linear Executable (LE) extensions, Classic Macintosh and NeXTSTEP M68k toolchains, Windows CE ARM, an experimental VAX backend, and targeted C/Objective-C/ABI compatibility options.

## Additions over Upstream LLVM

| Area | What Is Added | Documentation |
| --- | --- | --- |
| **IA-16 Backend (16-bit x86)** | 16-bit x86 ABI (`8086`–`i486`+), segmented memory (`__near`/`__far`/`__huge`), all 5 memory models, MZ/NE/ELKS/ROM/OMF/ELF linking, Full & Thin LTO, pure-8086 `compiler-rt` builtins, DOS runtime | [IA16CurrentStatus.md](llvm/docs/IA16CurrentStatus.md), [IA16DOSRuntime.md](llvm/docs/IA16DOSRuntime.md), [IA16MZ.md](llvm/docs/IA16MZ.md), [Win16NE.md](lld/docs/ELF/Win16NE.md) |
| **x86 Protected-Mode & LE/VxD** | `i386` C far-return handler ABI, CPL3 IRQ/exception gates, far-jump entries, port I/O, real/protected-mode context transfers; `lld-link /VXD` Windows 9x LE driver linking and fixed-address LE images | [X86ProtectedInterrupts.md](llvm/docs/X86ProtectedInterrupts.md), [X86FarHandler32.md](llvm/docs/X86FarHandler32.md), [DOS32Parity.md](llvm/docs/DOS32Parity.md), [vxd.md](lld/docs/vxd.md) |
| **`scalar_storage_order`** | GCC-compatible big/little-endian storage order for C/ObjC `struct`/`union` and `typedef` views, pragmas, `-fsso-struct`, atomics, and DWARF endianity | [`ScalarStorageOrderDocs`](clang/include/clang/Basic/AttrDocs.td) |
| **M68k: Classic Mac** | End-to-end `m68k-apple-classic` toolchain (`mac68k-link`, `llvm-mac68k-pack`, `llvm-mac68k-rez`, `llvm-mac68k-verify`, `llvm-mac68k-segment`, `llvm-mac68k-libc`) | [mac68k/README.md](llvm/utils/mac68k/README.md) |
| **M68k: NeXTSTEP, FPU & ELF** | Native big-endian Mach-O (`m68k-next-nextstep`), opt-in native M68k FPU (`+native-fpu` / Linux `-mhard-float` with `compiler-rt` builtins), ELF dynamic linking, MultiGOT, and IFUNC | [NeXTSTEPBringup.md](llvm/docs/NeXTSTEPBringup.md), [M68kNativeFPU.md](llvm/docs/M68kNativeFPU.md), [M68kDynamic.md](lld/docs/ELF/M68kDynamic.md), [M68kMultiGOT.md](lld/docs/M68kMultiGOT.md) |
| **Windows CE ARM** | Legacy ARMv4/ARMv4T COFF (`IMAGE_FILE_MACHINE_ARM`), `llvm-dlltool -m arm-wince`, and `lld-link /subsystem:windowsce,3.00` | [WindowsCEARM.md](llvm/docs/WindowsCEARM.md) |
| **VAX Backend** | Experimental `vax` backend and `elf32vax` LLD emulation validated on a bare-metal boot subset under SIMH | [VAXBackendStatus.md](llvm/docs/VAXBackendStatus.md) |
| **Language & ABI Extensions** | Opt-in historical GNU C / NeXT compatibility flags; opt-in VC++ 2.x x86 C++ exception ABI (`__CxxFrameHandler` / `0x19930520`) | [LanguageExtensions.md](clang/docs/LanguageExtensions.md), [VC2ExceptionABI](llvm/docs/plans/VC2ExceptionABI-2026-10-23.md) |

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

CMake cache profiles for building `compiler-rt` builtins live in
[`clang/cmake/caches/IA16Builtins.cmake`](clang/cmake/caches/IA16Builtins.cmake)
and [`clang/cmake/caches/RoosterBuiltins.cmake`](clang/cmake/caches/RoosterBuiltins.cmake).
See [llvm/docs/SharedBuild.md](llvm/docs/SharedBuild.md) for full build,
`compiler-rt` builtins, and IA-16 DOS sysroot instructions.

---

## `scalar_storage_order`

Clang implements GCC-compatible `scalar_storage_order` for C and Objective-C,
allowing records to map directly onto network protocols, firmware structures,
hardware descriptors, and on-disk formats with an explicit byte order.
Byte-swapping is emitted only when the effective order differs from the target's
native endianness.

```c
// Per-record storage order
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

// Separate storage-order view via typedef (leaves the underlying record intact)
struct raw_desc {
    unsigned short tag;
    unsigned int   length;
};
typedef struct raw_desc __attribute__((scalar_storage_order("big-endian"))) be_desc_t;
typedef struct raw_desc __attribute__((scalar_storage_order("little-endian"))) le_desc_t;
```

You can also set the default order via pragma or driver flag:

```c
#pragma scalar_storage_order big-endian     // or little-endian / default
#pragma GCC scalar_storage_order big-endian // compatibility alias
```

```bash
clang -fsso-struct=big-endian -O2 packet.c -c   # big-endian | little-endian | native
```

### Semantics

- **Affected types**: Arithmetic scalar fields, bit-fields, complex components
  (converted independently), and arrays whose ultimate element type is arithmetic.
  Atomic loads, stores, and RMW operations execute in the logical value domain
  while preserving ABI padding.
- **Unaffected types**: Pointers, member pointers, vectors, and nested
  `struct`/`union` objects retain native representation (nested records may
  declare their own `scalar_storage_order`).
- **Diagnostics**: Taking the address of an affected scalar leaf is an error;
  incompatible aggregate views, native/reverse pointer conversions, escaping
  scalar-array decays, and incompatible union members warn under
  `-Wscalar-storage-order`; non-null relocatable pointers in static initializers
  of reverse-order aggregates are rejected (matching GCC).
- **Debug info & scope**: Affected scalar leaves, typedef views, and enums emit
  DWARF endianity attributes. Supported in C and Objective-C only; ignored with
  a diagnostic in C++.

Full specification: [`ScalarStorageOrderDocs` in `clang/include/clang/Basic/AttrDocs.td`](clang/include/clang/Basic/AttrDocs.td).

---

## IA-16 Backend (16-bit x86)

16-bit x86 backend for LLVM, Clang, and LLD targeting the 8086 family and later
real-mode x86 CPUs with a 16-bit C ABI, segmented memory, and DOS/firmware
output formats (not `.code16gcc`).

### Quick Start

```bash
cat > hello.c << 'EOF'
void main(void) {
    static const char msg[] = "Hello, DOS!$";
    __asm__ volatile(
        "movw %0, %%dx\n\tmovb $0x09, %%ah\n\tint $0x21"
        : : "r"(msg) : "ax", "dx"
    );
}
EOF

# Direct compile via MSDOS toolchain
build/bin/clang --target=ia16-pc-msdos -march=8086 -O1 hello.c -o hello.exe

# Manual pipeline
build/bin/clang --target=ia16 -march=8086 -ffreestanding -emit-llvm -S -O1 hello.c -o hello.ll
build/bin/llc -mtriple=ia16 -mcpu=8086 -O1 hello.ll -o hello.s
build/bin/llvm-mc -triple=ia16 -filetype=obj hello.s -o hello.o
build/bin/llvm-mc -triple=ia16 -filetype=obj crt0.S -o crt0.o
build/bin/ld.lld -m elf_ia16 crt0.o hello.o -o hello.exe --oformat mz
```

### Supported Targets and Formats

| CPU | Flag | Notes |
| --- | --- | --- |
| Intel 8086 | `-mcpu=8086` | Baseline; no 186+ instructions |
| Intel 80186 | `-mcpu=80186` | 186 instruction floor |
| Intel 80286 | `-mcpu=80286` | 286 instruction floor |
| NEC V20 / V30 | `-mcpu=v20` / `-mcpu=v30` | NEC/186-compatible floor |
| Intel 80386 | `-mcpu=i386` | 386 instruction floor in 16-bit mode |
| Intel 80486 | `-mcpu=i486` | Highest CPU in the release matrix |
| Pentium / MMX | `-mcpu=pentium` / `-mcpu=pentium-mmx` | Recognized frontend/diagnostic boundary |

- **Triples**: `ia16` (bare metal), `ia16-pc-msdos` (MZ EXE default), `ia16-unknown-elks` (a.out default).
- **LLD `--oformat`**: `mz` (DOS MZ EXE), `ne` (16-bit Windows/OS2 NE), `elks` (ELKS a.out), `rom` (`55AA` option ROM), `binary` (flat/`.COM` at `0x100`), `omf` (Watcom/MS/Borland `.obj`), and default ELF32 (`EM_386` with IA-16 `R_386_*` relocations).
- `llvm-objdump` and `llvm-readobj` support ELF, OMF `.obj`/`.lib`, MZ, NE, and ELKS a.out.

### Memory Models & Segmented Pointers

```bash
clang --target=ia16-pc-msdos -mmemory-model=small    # default: near code, near data
clang --target=ia16-pc-msdos -mmemory-model=tiny     # single 64K segment (.COM)
clang --target=ia16-pc-msdos -mmemory-model=medium   # far code, near data
clang --target=ia16-pc-msdos -mmemory-model=compact  # near code, far data
clang --target=ia16-pc-msdos -mmemory-model=large    # far code, far data
```

All five models define `__SMALL__`, `__TINY__`, etc., and support native linking,
Full LTO, and Thin LTO with matching `compiler-rt` builtins and Newlib/libgloss
DOS runtimes ([IA16DOSRuntime.md](llvm/docs/IA16DOSRuntime.md), [IA16LTO.md](llvm/docs/IA16LTO.md)).

```c
int __near *np;     // 16-bit offset, DS-relative (address space 2)
int __far  *fp;     // 32-bit seg:off pair (address space 3)
int __huge *hp;     // 32-bit seg:off, normalized (address space 4)

__far void *p = __builtin_ia16_mkfp(0xB800, 0x0000);
unsigned short seg = __builtin_ia16_segment(p);
unsigned short off = __builtin_ia16_offset(p);

__seg_es unsigned char *vga = (__seg_es unsigned char *)0;
__seg_cs const char *rom;
__seg_ss int *stack_var;
```

### Calling Conventions & System Programming

| Convention | Keyword | Args | Cleanup | Notes |
| --- | --- | --- | --- | --- |
| C (cdecl) | (default) | R→L stack | Caller | — |
| Far cdecl | `__far` function | R→L stack | Caller | `LRETW` |
| Pascal | `__pascal` | L→R stack | Callee (`RET n`) | — |
| Stdcall | `__stdcall` | R→L stack | Callee (`RET n`) | — |
| Watcall | `__watcall` | `AX,DX,BX,CX` + stack | Callee | Watcom compatible |

Return values: `i8` in `AL` (promoted to `AX`), `i16` in `AX`, `i32` in `DX:AX`.
See [IA16CallingConventions.md](llvm/docs/IA16CallingConventions.md) and
[IA16Interrupts.md](llvm/docs/IA16Interrupts.md).

```c
__builtin_ia16_int(0x21);
__builtin_ia16_cli();
__builtin_ia16_sti();
__builtin_ia16_hlt();
unsigned char b = __builtin_ia16_inb(0x3F8);
unsigned short w = __builtin_ia16_inw(0x3F8);
__builtin_ia16_outb(0x3F8, 'A');
__builtin_ia16_outw(0x3F8, 0x1234);

__attribute__((interrupt)) void timer_isr(void) { }
__attribute__((ia16_near)) void f_near(void);
__attribute__((ia16_far))  void f_far(void);
__attribute__((ia16_huge)) void f_huge(void);
__attribute__((loadds))    void f_loadds(void);
__attribute__((saveregs))  void f_saveregs(void);
```

### 8086 Codegen, DOS Segments & Testing

- **Strict `-mcpu=8086`**: Avoids 80186+ (`PUSH imm`, `ENTER`/`LEAVE`) and
  80386+ (`SHLD`, `SETcc`, `MOVZX`) instructions; uses 8086 addressing modes and
  forced frame pointer.
- **DOS segments**: `.rodata` merged into `.data`, linker-defined `__DGROUP__`,
  contiguous layout, native MZ separate near code and DGROUP offsets, and a
  configurable 4 KB stack ([IA16MZ.md](llvm/docs/IA16MZ.md)).
- **`compiler-rt` builtins**: Pure-8086 32-bit and 64-bit integer arithmetic/shift
  helpers plus `__far_memcpy`.

```bash
# CodeGen lit tests
for t in llvm/test/CodeGen/X86/ia16/*.ll; do
  build/bin/llc -mtriple=ia16 -mcpu=8086 -O1 "$t" -o /dev/null && echo "OK: $t"
done

# Boot sector (QEMU, headless)
build/bin/ld.lld -m elf_ia16 -T boot.ld crt0-boot.o main.o -o boot.bin --oformat binary
qemu-system-i386 -drive file=boot.bin,format=raw,if=floppy -display none -nographic -serial mon:stdio

# DOS test (DOSBox-X)
build/bin/ld.lld -m elf_ia16 crt0-dos.o main.o -o hello.exe --oformat mz
dosbox-x -c "hello.exe" -c exit
```

Release acceptance status and emulator qualification (including 86Box and foreign
linker checks against WLINK/JWlink/Microsoft LINK/GNU binutils) are tracked in
[IA16CurrentStatus.md](llvm/docs/IA16CurrentStatus.md) and
[IA16ReleaseAcceptance.md](llvm/docs/IA16ReleaseAcceptance.md).

---

## M68k: Classic Macintosh & NeXTSTEP

- **Classic 68k Macintosh (`m68k-apple-classic`)**: Keeps ELF32/M68k objects
  through compilation, LTO, and static linking, then packages resident and
  multi-segment images into Classic Segment Manager `CODE` resources via
  `mac68k-link`, `llvm-mac68k-pack`, `llvm-mac68k-rez`, `llvm-mac68k-verify`,
  `llvm-mac68k-segment`, and `llvm-mac68k-libc`. See
  [llvm/utils/mac68k/README.md](llvm/utils/mac68k/README.md).
- **NeXTSTEP (`m68k-next-nextstep`)**: Native 32-bit big-endian Mach-O object
  emission in MC and static executable linking in LLD targeting NeXT black
  hardware ([NeXTSTEPBringup.md](llvm/docs/NeXTSTEPBringup.md)).
- **Opt-in Native M68k FPU**: Preserves soft-float by default while enabling
  68881/68882/68040/68060 FPU inline assembly via `+native-fpu` and the Linux
  `-mhard-float` FP0-return ABI with `compiler-rt` builtins
  ([M68kNativeFPU.md](llvm/docs/M68kNativeFPU.md)).
- **M68k ELF Dynamic Linking**: Dynamic linking, MultiGOT, and IFUNC support in
  LLD ([M68kDynamic.md](lld/docs/ELF/M68kDynamic.md),
  [M68kMultiGOT.md](lld/docs/M68kMultiGOT.md)).

---

## Additional Targets & Extensions

- **Windows CE ARM (`armv4-unknown-windowsce`, `armv4t-unknown-windowsce`)**:
  Legacy ARMv4/ARMv4T A32 COFF path using `IMAGE_FILE_MACHINE_ARM` (`0x1c0`),
  `llvm-dlltool -m arm-wince`, and `lld-link /machine:arm /subsystem:windowsce,3.00`
  ([WindowsCEARM.md](llvm/docs/WindowsCEARM.md)).
- **Experimental VAX Backend**: Bounded integer/boot subset (`elf32vax` LLD
  emulation, GNU-calibrated PC-relative fixups) validated under SIMH
  ([VAXBackendStatus.md](llvm/docs/VAXBackendStatus.md)).
- **Historical GNU C / NeXT Compatibility Flags**: Opt-in, default-off
  compatibility options (`-fgnu-lvalue-casts`, `-fgnu-conditional-lvalues`,
  `-fgnu-zero-ifdef`, `-fgnu-prototype-pointer-conversion`,
  `-fgnu-implicit-function-redeclarations`, `-fgnu-static-redecl`,
  `-fgnu-block-scope-static-function-decl`, `-fgnu-object-redecl-qualifiers`,
  `-fnext-argument-evaluation-order`). See
  [clang/docs/LanguageExtensions.md](clang/docs/LanguageExtensions.md).
- **VC++ 2.x x86 C++ Exception ABI**: Opt-in legacy MSVC 2.x exception metadata
  (`__CxxFrameHandler` / `0x19930520`) for 32-bit Windows targets
  ([VC2ExceptionABI](llvm/docs/plans/VC2ExceptionABI-2026-10-23.md)).

---

## Project Structure

```text
llvm/lib/Target/X86/                 # IA-16 backend and i386 protected-mode/far extensions
llvm/lib/Target/M68k/                # M68k backend (Mach-O writer, native FPU, ELF/NeXT/Mac)
llvm/lib/Target/VAX/                 # Experimental VAX backend
llvm/lib/Object/                     # OMF/MZ/NE/ELKS readers + OMF writer, CE ARM COFF
llvm/include/llvm/Object/            # Format headers (OMF.h, MZObjectFile.h, etc.)
llvm/utils/mac68k/                   # Classic 68k Macintosh packager, rez, libc & docs
clang/include/clang/AST/ScalarStorageOrder.h  # scalar_storage_order AST/Sema/CodeGen support
clang/lib/Basic/Targets/X86.h        # IA16TargetInfo (address spaces, memory models)
clang/lib/Driver/ToolChains/         # MSDOS.cpp, ELKS.cpp, NextStep.cpp, and target toolchains
clang/cmake/caches/                  # IA16Builtins.cmake, RoosterBuiltins.cmake
lld/ELF/Arch/IA16.cpp                # IA-16 linker target (relocations, segment layout)
lld/ELF/Writer.cpp                   # MZ/NE/ELKS/ROM/OMF/LE output writers
lld/COFF/                            # WinCE ARM COFF and VxD LE driver linking
compiler-rt/lib/builtins/ia16/       # Pure-8086 32-bit, 64-bit, and far memory builtins
compiler-rt/lib/builtins/m68k/       # M68k hard-float builtins
ia16-tests/                          # IA-16 CRT0 files, end-to-end tests, examples
docs/chickenparts/                   # Historical bringup reports and design specs
```

## Workflow & Upstream Tracking

This fork follows a **branch-first, rebase-first** workflow anchored on
`metachicken` against `upstream/main`. See [AGENTS.md](AGENTS.md) for
contributor workflow rules and [README-upstream.md](README-upstream.md) for the
upstream LLVM README.
