# NeXTSTEP kernel SR operand-width repair (#272)

## Diagnosis

Two disposable guest runs reached Workspace and failed after Tab/Space input.
The first panic was `thread_continue`; its later shutdown sync caused the
displayed `assert_wait` panic. The intact exception frame identified a user
instruction fetch at the instruction following an SR write inside `dma_intr`.

`SPLU_MACRO` permits an int-valued `Jdm` input for a word-sized SR instruction.
At O0 the memory alternative reads the high word of the big-endian int
temporary, clearing supervisor mode. A reduced compile test reproduces that
operand mismatch. This is an unsafe source constraint/template combination.

## Bounded repair

Cast that input to `short`, as the adjacent `splx` macro already does. A
hash-pinned Ruby helper generates only the corrected `next/spl.h` and its
receipt. `NEXT_KERNEL_SPL_OPERAND_FIX`, default OFF, adds the single-header
overlay ahead of the original includes for RELEASE C objects. Generated
dependencies ensure the header exists before compilation; depfiles track uses.
Assembly preprocessing and archived files retain their existing inputs.
The final image receipt includes the corrected header and repair receipt.

Changing compiler operand selection would affect correctly constrained asm
outside this source. Forcing optimization or a register alternative would
leave the original width mismatch intact. An explicit cast states the actual
instruction width independently of register allocation and optimization.

## Acceptance

1. Require the pinned original hash; reject changed input and archive aliases.
2. Verify exactly the one expression changes and receipt hashes match.
3. Compile the generated macro with a runtime input at O0; require an i16
   inline-assembly input for the SR write.
4. Build the complete RELEASE image with source/generator provenance checks.
5. Confirm the DMA object stores/reads the same 16-bit temporary.
6. Boot explicitly with the candidate kernel and repeat the failing input;
   preserve any further exception separately before claiming #272 complete.

No shared compiler rebuild is required for this source overlay.
