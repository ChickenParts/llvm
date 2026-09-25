# Native IA-16 DOS MZ linking

`ld.lld -m elf_ia16 --oformat=mz` supplies a small-model layout when no
linker script is supplied. Code uses near offsets in CS; initialized data,
read-only data, BSS and the stack use near offsets in DGROUP. DGROUP follows
the code at a paragraph boundary, without ELF headers or page-alignment gaps.

```sh
clang --target=ia16-pc-msdos -march=8086 -mmemory-model=small \
  -ffreestanding -c program.c -o program.o
ld.lld -m elf_ia16 --oformat=mz -e _start crt0.o program.o -o PROGRAM.EXE
```

The startup object remains responsible for initializing DS and ES, clearing
BSS and terminating through DOS. DOS supplies the PSP segment in DS and ES;
the MZ header initializes only CS:IP and SS:SP. Linking an ordinary C function
as the entry point does not replace a CRT.

The synthetic `__DGROUP__` symbol supplies the physical data-segment origin.
Startup can load `__DGROUP__@SEG16` into a general register and then DS/ES;
the MZ relocation lets DOS add the actual load segment. The default script
also defines the GNU-style `__dgroup!` anchor.

## Stack and allocation

The default stack is 4 KB. An absolute `__stack_size` symbol changes its size,
for example `--defsym=__stack_size=8192`. The default layout exposes
`__bss_start`, `__bss_end` and `__stack_end` for startup code.

An explicit linker script can reserve its own stack and define
`__stack_end` at its upper bound. LLD uses that bound instead of adding
another stack. Minimum allocation covers the initialized image, resident
NOBITS sections and stack, rounded to DOS paragraphs. It does not add an
unconditional 64 KB stack. DOS may allocate more than this minimum.

## Explicit segmented layouts

For a section whose VMA is a near offset, its segment's physical origin is
`LOADADDR(section) - ADDR(section)`. This origin must be paragraph aligned.
Code and DGROUP can both start at VMA zero with different physical LMAs;
ordinary section checking remains enabled. LLD checks VMAs within each
segment and physical overlaps across segments, including NOBITS sections.

LMAs are offsets from the start of the DOS load module. Initial physical gaps
are preserved. The entry IP remains its linked near offset, and CS identifies
the containing code segment; LLD does not normalize a nonzero entry to a
different CS. Numeric entry offsets must identify executable code as well.

See the [FreeDOS runtime fixture](../utils/ia16/mz-runtime/) for an executable
example and memory-constrained DOS EXEC validation.
