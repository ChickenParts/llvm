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
within a single 64 KB segment. The output declares the Windows API application
type, multiple automatic data, and expected Windows version 3.1.
