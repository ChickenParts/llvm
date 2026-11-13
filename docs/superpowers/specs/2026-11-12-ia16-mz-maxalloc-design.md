# IA-16 MZ maximum allocation design

**Status:** Approved for implementation in the #306 task on 2026-11-12.

## Problem

LLD currently writes 0xffff to the MZ header's maximum-allocation field. DOS may then give a parent all remaining conventional memory, leaving no room for that parent to EXEC a child. Issue #306 reproduces this with a medium-model ChickenDOS parent. The linker must let callers choose a bounded maximum without changing the existing MZ layout or its minimum-allocation calculation.

## User-visible contract

Add the ELF LLD option:

    --mz-maxalloc=minimum|<paragraph-count>

When omitted, the header remains byte-for-byte compatible in this field: e_maxalloc = 0xffff.

- minimum sets e_maxalloc to the final e_minalloc computed for that link.
- An integer paragraph count is accepted from 0 through 65535. The parser follows the linker's existing integer syntax, including decimal and 0x values.
- A numeric value smaller than the computed e_minalloc is rejected; DOS must still be able to allocate the linked image and stack.
- Malformed values and values above 65535 are rejected.
- Any explicit use is rejected unless output format is MZ.
- Passing the option through Clang as -Wl,--mz-maxalloc=minimum must work.

## Implementation

Define the option in lld/ELF/Options.td, retain its parsed three-state value in lld/ELF/Config.h, and validate syntax and output-format applicability in lld/ELF/Driver.cpp. In lld/ELF/Writer.cpp, keep the current stack, segment, relocation, and minAlloc calculations intact. After minAlloc is known, select the default, minimum, or numeric value; reject numeric values below minAlloc; then write the selected value to the existing MZ header field.

No linker-script override, post-link header editing, or consumer-source change is part of this feature.

## Verification

- LLD tests inspect the MZ header and cover the unchanged default, minimum, numeric boundaries, malformed/out-of-range values, below-minimum values, and rejection for non-MZ output.
- A maintained Ruby acceptance runner compiles a minimal image for each IA-16 memory model and checks that e_minalloc, SS:SP, relocations, and load geometry stay unchanged while e_maxalloc follows the selected mode.
- A medium-model Clang driver link checks -Wl forwarding against the immutable ChickenDOS #301 runtime stage.
- A DOS parent executes the generated child under the existing memory cap; the header is inspected as emitted and is never rewritten.
