# M68k ELF dynamic linking

LLD emits ELF32 big-endian shared objects and PIEs with RELA dynamic
relocations. Local addresses use `R_68K_RELATIVE`; preemptible GOT slots use
`R_68K_GLOB_DAT`, and symbol references in writable data use `R_68K_32` (or the
supported PC-relative relocation). The loader must implement these
relocations and the M68k TLS and PLT relocations used by its inputs.

The GNU `GOT32O`/`GOT16O`/`GOT8O` relocations (named `GOTOFF32`/`GOTOFF16`/
`GOTOFF8` in LLVM) refer to a symbol's GOT slot relative to the GOT base;
their addends are ignored, as in GNU ld. GOTPCREL relocations address the slot
relative to the relocation site and retain the addend. In particular, an
assembler that replaces a local symbol with a section symbol plus an addend
cannot use GOT32O to distinguish that symbol from the section base. Producers
must preserve the symbol for that use.

The PLT requires a 68020 or later compatible CPU and uses its full-extension
PC-relative sequence: PLT0 pushes
GOTPLT[1] and jumps through GOTPLT[2]; each entry initially jumps through its
slot, then pushes its byte offset in `.rela.plt` and branches to PLT0. GOTPLT
slots initially contain the link-time address of their entry's resolver stub.
The dynamic loader adds the load bias for lazy binding, fills the two reserved
slots, and resolves `R_68K_JMP_SLOT`. Immediate binding resolves those slots
before calls; the emitted stubs remain valid in both modes.

TLS uses the existing unrelaxed local-exec, initial-exec, general-dynamic, and
local-dynamic sequences. Local-exec is invalid in shared objects. TP offsets
use the M68k 0x7000 bias and DTP offsets use 0x8000. The dynamic loader must
apply the matching TLS relocation semantics. This support does not implement
multiple GOTs or GOT-size partitioning; narrow references are range checked.
Narrow absolute dynamic relocations against local symbols are rejected because
they cannot be represented by the generic symbol-free relative relocation.
Runtime loader and operating-system integration require separate validation.

GNU IFUNC relocations are not supported and references to IFUNC symbols are
rejected. RELA addends are also written into their relocation targets by
default, so the dynamic loader can use local GOT entries before relocating
itself. `--no-apply-dynamic-relocs` disables these initial values and is unsafe
for a loader that needs them during bootstrap.
