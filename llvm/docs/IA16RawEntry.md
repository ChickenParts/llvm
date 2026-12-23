# IA16 raw entry with optional register capture

`clang::ia16_raw_entry` supplies a foreign entry point with no incoming C
return address. The initial contract supports the effective 8086 CPU with
the tiny or small memory model. Every entry must be declared `noreturn`. Its
snapshot policy selects one of two signatures: policy zero accepts no C
parameters and captures no incoming registers; policy one accepts one
`ia16_entry_snapshot_t` value with the complete incoming register snapshot.

```c
#include <ia16intrin.h>

extern unsigned char __stack_end[] __attribute__((aligned(2)));
extern unsigned char __entry_scratch[28] __attribute__((aligned(2)));

[[noreturn]]
[[clang::ia16_raw_entry(__stack_end, IA16_ENTRY_SEGMENT_CS,
                       IA16_ENTRY_SEGMENT_CS, IA16_ENTRY_CLEAR_DF,
                       IA16_ENTRY_ENABLE_IF_AFTER_SETUP,
                       IA16_ENTRY_CAPTURE_INCOMING, __entry_scratch)]]
void entry(ia16_entry_snapshot_t incoming) {
  /* Consume the captured loader state and enter the program. */
  for (;;) {}
}
```

The no-capture form omits the seventh operand and has no C parameter:

```c
[[noreturn]]
[[clang::ia16_raw_entry(__stack_end, IA16_ENTRY_SEGMENT_ZERO,
                       IA16_ENTRY_SEGMENT_ZERO, IA16_ENTRY_CLEAR_DF,
                       IA16_ENTRY_ENABLE_IF_AFTER_SETUP,
                       IA16_ENTRY_NO_CAPTURE)]]
void compact_entry(void) {
  for (;;) __builtin_ia16_hlt();
}
```

The first six operands are stack end, stack segment, data segment, direction
policy, interrupt policy, and snapshot policy. Snapshot scratch is the
optional seventh operand and is required only for
`IA16_ENTRY_CAPTURE_INCOMING`. Stack end is an external linker declaration
with at least two-byte alignment. Stack end and scratch symbols supply near
16-bit offsets within the separately declared segments; they do not use
far-pointer segment-auxiliary subtraction. Segment operands accept
`IA16_ENTRY_SEGMENT_CS`, `IA16_ENTRY_SEGMENT_ZERO`, or an external linker
declaration whose segment relocation names the segment. They are not ordinary
C pointer values. Capture scratch is a separate external byte array of at
least 28 bytes, aligned to two bytes and not const-qualified. The linker
supplies it in writable storage within the declared data segment.

For an ELF named segment operand, LLVM emits an `R_386_SEG16` relocation for
the GNU SEGELF `name!` companion. In ordinary ELF links the companion is a
static, link-time linear segment base; a linker script defines that anchor
(and may alias the ordinary declaration symbol), and `R_386_SEG16` shifts it
right by four to produce the paragraph value. For MZ output,
section-associated or undefined companions resolve through the ordinary target
section's physical origin as described in
[Native IA-16 DOS MZ linking](IA16MZ.md); absolute segment anchors remain
literal values and must be defined explicitly. A relocated COM image should
use `IA16_ENTRY_SEGMENT_CS` for a segment that follows the load-time CS; a
named segment base remains tied to its link-time address.

Direction policy `1` clears DF; `0` preserves it. A C body using operations
that require clear DF must select the clearing policy or establish that DF
was already clear on entry. Interrupt policy `1` enables IF after setup;
`0` leaves it disabled. Snapshot policy `0` is
`IA16_ENTRY_NO_CAPTURE`; policy `1` is `IA16_ENTRY_CAPTURE_INCOMING`.

The snapshot has the same fourteen-word layout as `ia16_context_t`: AX, BX,
CX, DX, SI, DI, BP, DS, ES, SS, SP, CS, IP, and FLAGS. SP is the original
16-bit stack offset, not the word stored there. IP identifies this entry
symbol. FLAGS captures the incoming architectural value before setup changes
it. The C parameter is a private by-value copy on the new stack.

Capture mode requires 22 writable bytes immediately below the incoming SP,
with 16-bit offset wrap. This is only the compiler's temporary save area;
interrupts recognized during capture require additional stack capacity. The
compiler captures state before disabling maskable interrupts. The caller
owns interrupt availability, handler preservation, and any NMI headroom.
Scratch must not overlap the temporary save area or the destination stack,
and must not be shared by a reentrant invocation. No-capture mode does not
read or write the incoming SS:SP; it begins with `CLI` before changing any
segments or installing the linker-supplied stack.

The new stack must accommodate the ordinary compiler frame, locals, calls,
and interrupts. Capture mode also needs the 28-byte parameter and a synthetic
two-byte return slot for normal parameter addressing; that slot is never a
valid return destination. No-capture mode has no parameter and needs no
synthetic slot. Both modes switch SS and SP with adjacent instructions and
establish DS and ES from the data-segment operand before executing the C body.
Capture mode copies the incoming image to the new stack with REP MOVSW when DF
is cleared, or with a non-string sequence when DF is preserved.

Direct and indirect ordinary calls, casts to an ordinary function calling
convention, returning bodies, incompatible calling conventions, and
unsupported CPU or memory models are diagnosed. Enter through the loader or
a foreign control transfer. Use `ia16_context_transfer` for a nonreturning
handoff from C; it is a separate interface.

Compiler tests cover diagnostics, IR, machine code, and prologue metadata.
`llvm/utils/ia16/raw-entry-runtime` checks snapshots, scratch placement, stack
bounds, and entry policy in QEMU real mode, including negative controls. The
`no-capture.rb` lane also checks both BIOS CS:IP representations, old-stack
canaries, local variables, and calls. `llvm-ia16-boot` builds a minimal FAT12
entry and checks its 448-byte code budget. These checks do not establish
physical 8086 or full-system release acceptance.

## Small-model DOS MZ programs with no CRT

The installed DOS small-model linker script `dos-clang-small.ld` also works
with a standalone raw entry named `_start`. Declare `__stack_end` and
`__sdata` as external, two-byte-aligned linker symbols. Select `__sdata`
for both the stack and data segment operands, so the compiler emits the
load-relocated segment references and uses the linked DGROUP. For example:

```c
#include <ia16intrin.h>
extern unsigned char __stack_end[] __attribute__((aligned(2)));
extern unsigned char __sdata[] __attribute__((aligned(2)));

[[noreturn]]
[[clang::ia16_raw_entry(__stack_end, __sdata, __sdata,
                       IA16_ENTRY_CLEAR_DF, IA16_ENTRY_ENABLE_IF_AFTER_SETUP,
                       IA16_ENTRY_NO_CAPTURE)]]
void _start(void) {
  ia16_regs_t regs = {0};
  regs.ax = 0x4c00;
  __ia16_intcall(0x21, &regs);
  __builtin_unreachable();
}
```

With the installed resource headers and DOS sysroot, link using:

```sh
clang --target=ia16-pc-msdos -march=8086 -mmemory-model=small \
  -Oz -ffreestanding -fno-builtin -nostdlib -fuse-ld=lld \
  -Wl,-m,elf_ia16,--oformat=mz,--gc-sections,--defsym=__stack_size=0x200 \
  -Wl,-T,/path/to/ia16-pc-msdos/small/lib/dos-clang-small.ld \
  raw.c -o RAW.EXE
```

`-nostdlib` omits startup files and standard libraries. The script places
code and DGROUP separately, emits MZ relocations, and reserves the explicit
512-byte stack. A program using raw entry owns initialization of BSS,
arguments, environment, heap, and C-library state. Use the ordinary DOS
startup for applications that need these services. The maintained IA16
Newlib `tests/exit-hooks/raw.c` fixture additionally writes a string using
DOS handle 1 and verifies the returned count and exit status.
