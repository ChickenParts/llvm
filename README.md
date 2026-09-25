# Metachicken LLVM

`metachicken` is the maintained integration branch for ChickenParts LLVM. It
combines IA-16, M68k and classic Macintosh support, scalar storage order, and
Teratoma Objective-C runtime selection with upstream LLVM `main`.

See `docs/superpowers/plans/2026-09-09-metachicken-integration.md` for the
integration inputs and validation record.

## IA-16 backend

An in-progress, first-class 16-bit x86 (IA-16) backend for LLVM, Clang,
and LLD. It targets the 8086 family and later real-mode x86 CPU floors with a
true 16-bit C ABI, segmented memory, and DOS/firmware-oriented output formats.
This is **not** `.code16gcc` compatibility mode.

The implementation is substantial but is not yet represented here as a
release-certified toolchain. See `llvm/docs/IA16CurrentStatus.md` and
`llvm/docs/IA16ReleaseAcceptance.md` for the exact-candidate evidence required
before release.

## Quick Start

```bash
# Build
cmake -G Ninja -S llvm -B build -DCMAKE_BUILD_TYPE=Release \
  -DLLVM_TARGETS_TO_BUILD="X86" -DLLVM_ENABLE_PROJECTS="clang;lld"
ninja -C build clang lld llc llvm-mc llvm-objdump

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

## Supported Targets

### CPU Targets
| CPU | Flag | Status |
|-----|------|--------|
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

### Output Triples
| Triple | Description |
|--------|-------------|
| `ia16` | Bare metal / freestanding |
| `ia16-pc-msdos` | DOS hosted (MZ EXE default) |
| `ia16-unknown-elks` | ELKS Linux hosted (a.out default) |

### Output Formats (LLD `--oformat`)
| Format | Flag | Description |
|--------|------|-------------|
| MZ EXE | `--oformat mz` | DOS executable with relocation table |
| NE | `--oformat ne` | Windows 3.x / OS/2 1.x New Executable |
| ELKS a.out | `--oformat elks` | ELKS Linux executable |
| BIOS ROM | `--oformat rom` | Option ROM with 55AA header + checksum |
| Flat binary | `--oformat binary` | Raw binary (.COM at base 0x100) |
| OMF .obj | `--oformat omf` | Watcom/Microsoft/Borland object file |
| ELF | (default) | GNU-compatible ELF32 identity (`EM_386`) with IA-16 segmented `R_386_*` extensions |

### Object Format Support (llvm-objdump / llvm-readobj)
All formats can be read for disassembly and inspection: ELF, OMF .obj, OMF .lib archives, MZ EXE, NE, ELKS a.out.

## Memory Models

```bash
clang --target=ia16-pc-msdos -mmemory-model=small   # default: near code, near data
clang --target=ia16-pc-msdos -mmemory-model=tiny     # single 64K segment (.COM)
clang --target=ia16-pc-msdos -mmemory-model=medium   # far code, near data
clang --target=ia16-pc-msdos -mmemory-model=compact  # near code, far data
clang --target=ia16-pc-msdos -mmemory-model=large    # far code, far data
```

Each model defines preprocessor macros (`__SMALL__`, `__TINY__`, etc.) and sets the correct DataLayout (pointer sizes for default code/data address spaces).

## Segmented Memory

### Pointer Qualifiers
```c
int __near *np;     // 16-bit offset, DS-relative (address space 2)
int __far  *fp;     // 32-bit seg:off pair (address space 3)
int __huge *hp;     // 32-bit seg:off, normalized (address space 4)
```

### Far Pointer Builtins
```c
__far void *p = __builtin_ia16_mkfp(0xB800, 0x0000);  // construct seg:off
unsigned short seg = __builtin_ia16_segment(p);         // extract segment
unsigned short off = __builtin_ia16_offset(p);          // extract offset
```

### Segment Override Qualifiers
```c
__seg_es unsigned char *vga = (__seg_es unsigned char *)0;  // ES: override
__seg_cs const char *rom;   // CS: override
__seg_ss int *stack_var;    // SS: override
```

## Calling Conventions

| Convention | Keyword | Args | Cleanup | Registers |
|-----------|---------|------|---------|-----------|
| C (cdecl) | (default) | R→L stack | Caller | — |
| Far cdecl | `__far` function | R→L stack | Caller | LRETW |
| Pascal | `__pascal` | L→R stack | Callee (RET n) | — |
| Stdcall | `__stdcall` | R→L stack | Callee (RET n) | — |
| Watcall | `__watcall` | AX,DX,BX,CX then stack | Callee | Watcom compat |

### Return Values
- `i8` → AL (promoted to AX)
- `i16` → AX
- `i32` → DX:AX

## System Programming

### Builtins
```c
__builtin_ia16_int(0x21);           // INT n (software interrupt)
__builtin_ia16_cli();               // CLI (disable interrupts)
__builtin_ia16_sti();               // STI (enable interrupts)
__builtin_ia16_hlt();               // HLT (halt CPU)

unsigned char b = __builtin_ia16_inb(0x3F8);   // IN from port
unsigned short w = __builtin_ia16_inw(0x3F8);
__builtin_ia16_outb(0x3F8, 'A');               // OUT to port
__builtin_ia16_outw(0x3F8, 0x1234);
```

### Interrupt Handlers
```c
__attribute__((interrupt))
void timer_isr(void) {
    // Full register save (AX,CX,DX,BX,SI,DI,DS,ES)
    // ... handler code ...
    // Auto IRET, full register restore
}
```

### Function Attributes
```c
__attribute__((ia16_near))      // Force near calling
__attribute__((ia16_far))       // Force far calling
__attribute__((ia16_huge))      // Huge pointer model
__attribute__((loadds))         // Push DS, load DGROUP on entry
__attribute__((saveregs))       // Save all registers on entry
```

## 8086 Compatibility

When targeting 8086 (`-mcpu=8086`), the backend guarantees:
- **No 80186+ instructions**: PUSH imm → MOV+PUSH, ENTER/LEAVE → manual frame
- **No 80386+ instructions**: SHLD → shift+or sequence, SETcc → branch sequence, MOVZX → manual zero-extend
- **8086 addressing modes only**: [BX], [BP], [SI], [DI], [BX+SI], [BX+DI], [BP+SI], [BP+DI]
- **Forced frame pointer**: SP can't be used in 8086 memory addressing

## DOS Segment Model

The toolchain implements the standard DOS segment model:
- **`.rodata` merged into `.data`** — no separate read-only section (matches Watcom/Borland)
- **DGROUP** — linker defines `__DGROUP__` symbol at data segment base
- **Contiguous layout** — no page-alignment gaps (DOS has no virtual memory)
- **No linker script needed** — sensible defaults for small model

Native MZ output uses separate near code and DGROUP offsets, a configurable
4 KB stack, and allocation based on the resident image. Custom segmented
scripts retain overlap checks. See [native MZ linking](llvm/docs/IA16MZ.md)
for the layout, startup responsibilities, and stack controls.

## compiler-rt Builtins

32-bit: `__mulsi3`, `__divsi3`, `__udivsi3`, `__modsi3`, `__umodsi3`, `__ashlsi3`, `__ashrsi3`, `__lshrsi3`

64-bit: `__muldi3`, `__divdi3`, `__udivdi3`, `__moddi3`, `__umoddi3`, `__ashldi3`, `__ashrdi3`, `__lshrdi3`

Far memory: `__far_memcpy`

All implementations are pure 8086 assembly — no 186+ instructions.

## Testing

```bash
# Run lit tests
for t in llvm/test/CodeGen/X86/ia16/*.ll; do
  build/bin/llc -mtriple=ia16 -mcpu=8086 -O1 $t -o /dev/null && echo "OK: $t"
done

# Boot sector test (QEMU)
build/bin/ld.lld -m elf_ia16 -T boot.ld crt0-boot.o main.o -o boot.bin --oformat binary
qemu-system-i386 -drive file=boot.bin,format=raw,if=floppy -nographic -serial mon:stdio

# DOS test (DOSBox-X)
build/bin/ld.lld -m elf_ia16 crt0-dos.o main.o -o hello.exe --oformat mz
dosbox-x -c "hello.exe" -c exit
```

## Project Structure

```
llvm/lib/Target/X86/          # Backend (ISel, frame lowering, pseudo expansion)
clang/lib/Basic/Targets/X86.h # IA16TargetInfo (address spaces, memory models)
clang/lib/Driver/ToolChains/  # MSDOS.cpp, ELKS.cpp toolchains
lld/ELF/Arch/IA16.cpp         # Linker target (relocations, segment layout)
lld/ELF/Writer.cpp            # MZ/NE/ELKS/ROM/OMF output writers
llvm/lib/Object/              # OMF/MZ/NE/ELKS readers + OMF writer
llvm/include/llvm/Object/     # Format headers (OMF.h, MZObjectFile.h, etc.)
compiler-rt/lib/builtins/ia16/ # Assembly builtins (32-bit and 64-bit)
ia16-tests/                   # CRT0 files, end-to-end tests, hello world
```

## Acceptance status

The repository contains end-to-end Clang, MC, LLD, boot, DOS, object-format,
and emulator probes. Those probes are engineering evidence, not a standing
release certificate: acceptance is tied to one immutable commit and a retained
archive containing the assertions build, focused and broad suites, complete
1,800-cell matrix, independent foreign-tool consumers, and DOSBox-X, QEMU, and
86Box runtime captures.

86Box is the required full-system release gate. Physical hardware is optional
supplemental evidence; a passing 86Box run must be described as full-system
emulation, not as a physical-hardware pass.
