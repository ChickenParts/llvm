# IA-16 Windows NE output

`ld.lld -m elf_ia16 --oformat=ne` links GNU-compatible IA-16 ELF objects into a
16-bit Windows executable. A Windows loader resolves imports using the NE module
reference, imported-name and per-segment relocation tables.

Declare each imported ELF symbol explicitly with a repeatable option:

```
ld.lld -m elf_ia16 --oformat=ne \
  --ne-import=get_version=KERNEL.3 \
  --ne-import=message_box=USER.MESSAGEBOX input.o -o program.exe
```

The portion after the final dot is a decimal ordinal or a case-sensitive
procedure name. Module and procedure names are limited to 255 bytes; ordinal
values must be in the range 1 through 65535. A mapping does not define other
unresolved symbols, which retain the usual linker diagnostics. The resulting
program still needs startup and termination code appropriate for Windows.
The imported-name table starts with a zero byte so that module names use
nonzero offsets; this is required for imports to resolve on Windows 95.

Allocated non-code sections share the automatic data segment. Its initialized
contents, uninitialized data, default 4 KB heap and default 4 KB stack must fit
within a single 64 KB segment. The first 16 bytes are zero-filled and reserved
for the Windows instance data written by InitTask; user data and its near and
far offsets follow that area. The output declares the Windows API application
type, multiple automatic data, and expected Windows version 3.1.

NE segment offsets are formed when relocations are written; the linker's
internal section VMAs remain in the ELF layout. Section-relative symbols,
including data aliases and `ADDR(.data)`, are converted to NE offsets when
referenced; `SIZEOF(.data)` is the input section size and excludes the instance
area. `ABSOLUTE(object)` and other absolute script expressions instead retain
their ELF numeric values and must not be used as NE segment offsets. A script
that needs an offset should retain the symbol's section association rather
than applying `ABSOLUTE`.

Compile Windows C with `clang -target ia16-pc-windows-elf` and select the
appropriate `-mmemory-model`. This target produces ELF objects for the NE
linker while selecting Microsoft-compatible C register preservation: BX is
caller-saved, and SI, DI, BP and DS are preserved. The compiler reserves DS;
ordinary far-data loads and stores use ES, and stack-source string copies
restore DS after temporarily changing it. Inline assembly that changes DS must
restore it before returning to compiler-generated code; a DS clobber alone does
not request an ABI save and restore. C calls on
`ia16-none-elf` retain the GNU convention, including callee-saved BX; Watcall
and Pascal keep their own conventions. Objects that use different conventions
must not call each other as ordinary C functions without an ABI adapter.
