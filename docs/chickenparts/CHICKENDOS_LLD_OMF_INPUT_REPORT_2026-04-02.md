# ChickenDOS LLD OMF Input Report (2026-04-02)

## Scope

This report covers the current blocker to making ChickenDOS use the LLVM IA-16 toolchain for the raw-kernel build.

ChickenDOS currently has:
- NASM assembly objects emitted as OMF via `nasm -f obj`
- Clang kernel C objects emitted as `elf32-ia16`

The intended link path is:
- `ld.lld -m elf_ia16 ...`
- with either mixed ELF+OMF input support, or at minimum usable OMF object input handling

## Toolchain under test

- `clang version 23.0.0git (/home/blanham/projects/llvm-scalar_storage_order/clang 5a85fd96f7ed87a9221a0332ceb9103ce7c81407)`
- `ld.lld` from the same `build_gemini`

## Source-level finding

Current `lld` source still explicitly treats OMF object input support as incomplete.

Relevant file:
- `/home/blanham/projects/llvm-scalar_storage_order/lld/ELF/Driver.cpp`

Relevant code path:
- OMF library detection around lines 261-287
- OMF object detection around lines 292-304

Observed behavior in source:
- `omf::isOMFLibrary(mbref)` and `omf::isOMF(mbref)` are recognized
- `OMFObjectFile::create(...)` is called successfully
- but the driver then only emits a warning and `return`s
- it does **not** create normal input files / sections / symbols for the link graph

The current warning text in-tree is:
- `OMF linking support is not yet complete`

So OMF input is currently parsed/detected, but not actually linked.

## Reproducer 1: pure OMF input silently produces an empty binary

### Input assembly

```asm
BITS 16
section _TEXT class=CODE use16
global start
start:
    ret
```

### Commands

```sh
cat >/tmp/chickendos-omf-min.asm <<'EOF2'
BITS 16
section _TEXT class=CODE use16
global start
start:
    ret
EOF2

nasm -f obj -o /tmp/chickendos-omf-min.obj /tmp/chickendos-omf-min.asm

/home/blanham/projects/llvm-scalar_storage_order/build_gemini/bin/ld.lld \
  -m elf_ia16 --oformat binary \
  /tmp/chickendos-omf-min.obj \
  -o /tmp/chickendos-omf-min.bin
```

### Actual result

`ld.lld` exits `0` and prints:

```text
ld.lld: warning: /tmp/chickendos-omf-min.obj: OMF object file detected (module '/tmp/chickendos-omf-min.asm', 1 public symbols, 0 fixups) — OMF linking support is not yet complete
```

But the output artifact is wrong:

```sh
ls -l /tmp/chickendos-omf-min.bin
```

Result:
- zero-byte file (`size = 0`)

This is especially problematic because the command superficially looks successful.

## Reproducer 2: mixed ELF + OMF input ignores the OMF object and breaks symbol resolution

### Input assembly

```asm
BITS 16
section _TEXT class=CODE use16
global asm_helper
asm_helper:
    ret
```

### Input C

```c
void asm_helper(void);
void start(void) { asm_helper(); }
```

### Commands

```sh
cat >/tmp/chickendos-mixed-min.asm <<'EOF2'
BITS 16
section _TEXT class=CODE use16
global asm_helper
asm_helper:
    ret
EOF2

cat >/tmp/chickendos-mixed-min.c <<'EOF2'
void asm_helper(void);
void start(void) { asm_helper(); }
EOF2

nasm -f obj -o /tmp/chickendos-mixed-min-asm.obj /tmp/chickendos-mixed-min.asm

/home/blanham/projects/llvm-scalar_storage_order/build_gemini/bin/clang \
  --target=ia16-pc-msdos -mmemory-model=small -ffreestanding -fno-builtin -march=8086 -Oz \
  -c -o /tmp/chickendos-mixed-min-c.obj /tmp/chickendos-mixed-min.c

/home/blanham/projects/llvm-scalar_storage_order/build_gemini/bin/ld.lld \
  -m elf_ia16 --oformat binary \
  /tmp/chickendos-mixed-min-c.obj /tmp/chickendos-mixed-min-asm.obj \
  -o /tmp/chickendos-mixed-min.bin
```

### Actual result

`ld.lld` prints:

```text
ld.lld: warning: /tmp/chickendos-mixed-min-asm.obj: OMF object file detected (module '/tmp/chickendos-mixed-min.asm', 1 public symbols, 0 fixups) — OMF linking support is not yet complete
ld.lld: error: undefined symbol: asm_helper
>>> referenced by chickendos-mixed-min.c
>>>               /tmp/chickendos-mixed-min-c.obj:(start)
```

This shows the OMF object is detected but not contributing public symbols to the link.

## Control case

Pure LLVM ELF IA-16 input does work for the same linker path.

### Commands

```sh
cat >/tmp/chickendos-elf-min.c <<'EOF2'
void start(void) {}
EOF2

/home/blanham/projects/llvm-scalar_storage_order/build_gemini/bin/clang \
  --target=ia16-pc-msdos -mmemory-model=small -ffreestanding -fno-builtin -march=8086 -Oz \
  -c -o /tmp/chickendos-elf-min.obj /tmp/chickendos-elf-min.c

/home/blanham/projects/llvm-scalar_storage_order/build_gemini/bin/ld.lld \
  -m elf_ia16 --oformat binary \
  /tmp/chickendos-elf-min.obj \
  -o /tmp/chickendos-elf-min.bin
```

### Result

- link succeeds
- output binary is non-empty (`5` bytes in this probe)

So the current blocker is specifically OMF input handling, not the IA-16 raw-binary linker path in general.

## ChickenDOS impact

ChickenDOS cannot yet complete the intended LLVM-primary raw-kernel build while the assembly side still emits OMF objects.

Current blocked pattern:
- NASM `-f obj` assembly objects
- Clang `elf32-ia16` C objects
- `ld.lld -m elf_ia16 ...`

This affects at least:
- `src/kernel/msdos_sys.asm`
- `src/kernel/memory/xms_entry.asm`
- and any other NASM objects kept in OMF during the migration

## What needs to be fixed in LLVM/LDD

At minimum, `lld/ELF` needs to move beyond OMF detection/parsing and actually integrate OMF object input into the link graph:
- create input sections from LEDATA
- map PUBDEF to defined symbols
- map EXTDEF to undefined symbols
- apply FIXUPP relocations
- include OMF-defined sections/symbols in ordinary ELF IA-16 linking

The in-source TODOs in `Driver.cpp` already describe this accurately.

## Short-term workaround

If ChickenDOS must keep moving before this lands, the practical workaround is to stop feeding OMF objects to `ld.lld` and switch the kernel-side NASM objects used in the LLVM path to an ELF format that `ld.lld -m elf_ia16` already consumes.

That is a workaround, not a fix for the missing OMF input support.
