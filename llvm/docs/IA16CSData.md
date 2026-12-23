# IA-16 CS-relative data

An object qualified with `__attribute__((address_space(7)))` is addressed by a
16-bit offset relative to the current CS. This applies to loads and stores in
every memory model. AS7 pointers remain 16 bits in compact and large models.
For example:

```c
extern volatile unsigned short __attribute__((address_space(7))) state;
unsigned short read_state(void) { return state; }
```

The linker and runtime must place the referenced object in the current code
bank, at the symbol's CS-relative offset. The compiler does not place objects
into that bank automatically, make code storage writable, enable A20, or prove
that an object is reachable through the current CS. Stores require writable
backing storage. A function entered from another code bank must not use AS7
until CS identifies the bank containing the object.

At the C source level, an explicit cast to AS7 reinterprets the low 16-bit
offset in CS. Casting AS7 to another near data space likewise reinterprets the
offset in that space. Such a cast changes which byte is addressed when the
segments differ. Clang emits integer conversions for these operations so that
LLVM optimizations do not treat them as aliases. Converting AS7 to a far data
pointer instead combines the offset with current CS and preserves the addressed
byte; null stays null. Huge-pointer conversion follows the existing huge
pointer normalization rules.

LLVM IR `addrspacecast` has a different contract: it preserves the addressed
object, and is valid only when the object is representable in the destination
address space. Its IA-16 lowering adjusts the near offset for the difference
between segment selectors. Ordinary data continues to use the memory model's
data segment and is not implicitly placed in CS.

The IA-16 LLVM data layout now declares `p7:16:16`. Regenerate older IR and
LTO bitcode with the current compiler before linking; do not retain an older
hardcoded module layout. Native object layouts and the ordinary calling ABI
are unchanged by the addition of AS7.

Atomic operations through AS7 are diagnosed: the current IA-16 atomic
runtime ABI has no CS-qualified pointer parameter. Non-atomic memory
intrinsics preserve the address space; transfers involving AS7 compare
physical addresses with A20 enabled when deciding `memmove` direction.

## Fixed selectors in ELF and flat-binary links

An ELF linker script may associate an allocated output section with a fixed
runtime selector and a logical offset origin. The same metadata applies to
flat-binary output. Supply both absolute symbols, formed by appending the
output section's name to the prefixes shown here:

```ld
__ia16_selector_.text = 0xffff;
__ia16_offset_origin_.text = 0;
SECTIONS { .text 0x10 : { *(.text .text.*) } }
```

For a far address in `.text`, the selector word is the specified 16-bit
literal and the offset word is the target's VMA minus the specified origin.
Thus a target at VMA `0x10` is `ffff:0010` in this example. The two symbols
must both be absolute and within 16 bits, and referenced offsets must fit in
16 bits without wrapping. Each allocated output section can have its own pair,
including low data sections used by far-data memory models.
Near absolute addresses use the same offset origin. A PC-relative near
reference involving a fixed-selector section requires both source and target
sections to declare the same selector; the linker adjusts for their offset
origins and rejects a cross-selector near transfer.
Sections without these symbols retain ordinary SEGELF behavior. These fixed
selectors are currently supported for ELF and binary links; MZ and NE links
with such references are rejected because their loaders manage selectors and
load-relative relocations differently. The runtime is responsible for loading
code at the physical address implied by its chosen selector and for enabling
A20 when accessing the HMA.

The checked near-call/jump relocation used by IA-16 tail outlining is also
available in flat-binary output. If its executable output section starts after
a ROM header or uses a load address different from its VMA, define the fixed
selector and offset-origin pair for that section. The offset origin must be a
paragraph-aligned segment base that covers the complete executable section.
Without fixed metadata, binary output infers the segment base from the section
VMA only when the VMA is paragraph-aligned and equals its load address; the
runtime must enter that section with the inferred VMA as the code-segment base.
The linker still rejects checked near transfers between output sections and
sections that extend beyond the selected 64 KB code segment.

If a referenced SEGELF companion is associated with primary input sections
in different output sections, and any of those sections declares fixed layout
metadata, the link is rejected. Place those primaries in the same output
section or give them distinct companions so their layout is unambiguous.

This fixed-selector metadata is separate from `ia16_loadds(segment)` and
`ia16_private_stack(..., segment)`: their linker declaration names a linear
segment origin processed by `R_386_SEG16`, so an origin of `0x10000` produces
selector `0x1000`.
