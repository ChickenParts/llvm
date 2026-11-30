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

An executable `R_386_PC16` near reference must target code with the same
physical segment origin as its source. Matching VMAs do not make a near
reference valid across distinct origins. By default, small-model compiler
runtime helpers use near calls, so keep those helpers with their callers in
one segment origin. Near-code small and compact programs can opt into far
calls for compiler-rt builtins with
[`-mia16-far-runtime`](IA16FarRuntime.md); libc, libm, and explicitly declared
C calls retain their declared ABI. For a function in another segment, use
Clang's `ia16_far` calling convention ([IA-16 calling conventions](IA16CallingConventions.md))
instead of a near reference.

MZ far pointers keep a section-backed target's VMA as its near offset. A GNU
`foo!` companion that is undefined or defined in a section identifies the
segment containing `foo`: `R_386_SUB16` does not subtract a VMA base, and
`R_386_SEG16` uses that target section's physical origin divided by 16. For
example, a target at VMA `0x20` and LMA `0x120` is encoded as `0010:0020`.
This keeps near calls using the target's linked VMA valid while the far
selector addresses the bytes at their load location. An absolute `foo!`
symbol remains a literal GNU relocation value; it cannot describe an
independent VMA/LMA mapping and should not be used as a segment companion for
such a layout. Non-MZ ELF links retain the ordinary GNU companion arithmetic.

Clang can emit a segment-word relocation against an anonymous ELF `STT_SECTION`
symbol for a `!` input section, independently of the named companion used by the
near-word relocation pair. That section reference identifies the marker section
directly; its output section supplies the physical segment origin. Place these
zero-sized marker sections with the corresponding code or DGROUP output section.
Resolution preserves the input section's identity and does not search the global
symbol table for a same-named local symbol.

LMAs are offsets from the start of the DOS load module. Initial physical gaps
are preserved. The entry IP remains its linked near offset, and CS identifies
the containing code segment; LLD does not normalize a nonzero entry to a
different CS. Numeric entry offsets must identify executable code as well.

See the [FreeDOS runtime fixture](../utils/ia16/mz-runtime/) for an executable
example and memory-constrained DOS EXEC validation.
