# IA16 raw entry with an incoming register snapshot

`clang::ia16_raw_entry` supplies a foreign entry point with no incoming C
return address. The initial contract supports the effective 8086 CPU with
the tiny or small memory model. The function returns `void`, accepts one
`ia16_entry_snapshot_t` value, and must be declared `noreturn`.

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

The seven operands are stack end, stack segment, data segment, direction
policy, interrupt policy, snapshot policy, and snapshot scratch. Stack end
is an external linker declaration with at least two-byte alignment. Stack end
and scratch symbols supply near 16-bit offsets within the separately declared
segments; they do not use far-pointer segment-auxiliary subtraction. Segment
operands accept `IA16_ENTRY_SEGMENT_CS`, `IA16_ENTRY_SEGMENT_ZERO`, or an
external linker declaration whose segment relocation names the segment.
They are not ordinary C pointer values. Scratch is a separate external byte
array of at least 28 bytes, aligned to two bytes and not const-qualified.
The linker supplies these objects and must place scratch in writable storage
within the declared data segment.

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
`0` leaves it disabled. Snapshot policy must be `1` in this implementation.

The snapshot has the same fourteen-word layout as `ia16_context_t`: AX, BX,
CX, DX, SI, DI, BP, DS, ES, SS, SP, CS, IP, and FLAGS. SP is the original
16-bit stack offset, not the word stored there. IP identifies this entry
symbol. FLAGS captures the incoming architectural value before setup changes
it. The C parameter is a private by-value copy on the new stack.

The incoming stack must provide 22 writable bytes immediately below SP,
with 16-bit offset wrap. This is only the compiler's temporary save area;
interrupts recognized during entry require additional stack capacity. The
compiler captures state before disabling maskable interrupts. The caller
owns interrupt availability, handler preservation, and any NMI headroom.
Scratch must not overlap the temporary save area or the destination stack,
and must not be shared by a reentrant invocation.

The new stack must accommodate the 28-byte parameter, a synthetic two-byte
return slot, the ordinary compiler frame, locals, calls, and interrupts.
The compiler switches SS and SP with adjacent instructions and establishes
DS and ES from the data-segment operand before executing the C body. With the
clear-DF policy, it copies the captured image to the new stack with REP MOVSW
after the full input state has been saved. With the preserve-DF policy, it
uses the non-string copy sequence and leaves DF unchanged. The synthetic slot
exists for normal parameter addressing; it is never a valid return
destination.

Direct and indirect ordinary calls, casts to an ordinary function calling
convention, returning bodies, incompatible calling conventions, and
unsupported CPU or memory models are diagnosed. Enter through the loader or
a foreign control transfer. Use `ia16_context_transfer` for a nonreturning
handoff from C; it is a separate interface.

Compiler tests cover diagnostics, IR, machine code, and prologue metadata.
`llvm/utils/ia16/raw-entry-runtime` checks snapshots, scratch placement, stack
bounds, and entry policy in QEMU real mode, including negative controls.
These checks do not establish physical 8086 or full-system release acceptance.
