==================================
Linking the Chicago kernel as LE
==================================

The ELF driver can link Chicago's fixed-address i386 kernel directly into the
Linear Executable that its boot loader reads::

  ld.lld -m elf_i386 --oformat=le -T kernel/kernel.ld \
    -Map=kernel.map -o VMM32.VXD @objects.rsp

The inputs are the normal kernel ELF relocatable objects and archives.
The script establishes the usual virtual and physical symbols, section
layout, and entry point. Relocations are applied while linking. The LE
module has no imports or loader fixups. A separate ELF link can still be used
to produce a debugger image with symbols and DWARF.

The entry and start of the executable `.text` object must both be at virtual
address `0xc0110000`, loaded at physical address `0x00110000`. A nonempty
`.rodata`, `.data`, or `.bss` must follow in that order. Each begins on a
4 KB boundary, and the script must set each load address to its virtual
address minus `0xc0000000`. The file contains the initialized bytes of
`.text`, `.rodata`, and `.data`. The `.bss` object has zero-fill pages
and no file payload. Nonempty allocatable sections outside these four
objects are rejected so that a script cannot silently lose loadable bytes.

For separately loadable Win9x drivers with COFF inputs, use the COFF driver's
`lld-link /VXD` mode.
