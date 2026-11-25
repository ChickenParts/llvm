# IA16 checked epilogue outlining plan

Goal: add an explicitly enabled 8086 machine-outliner path that emits only
checked cross-function near jumps and leaves unsupported inputs unchanged.

1. Add a failing LLVM code-generation test using three minsize nounwind IA16
   functions in the same explicit section. Require a checked jump relocation,
   one helper and an actual text-byte reduction; require disabled output to
   retain the original epilogues. Add negative section, unwind and return cases.
2. Mark the existing tail-jump pseudo with a dedicated IA16 target flag; the
   assembly printer emits an E9 byte, checked relocation and implicit -2
   addend. Verify assembly and object emission, including 8086 opcode legality.
3. Integrate the machine-outliner hooks behind an explicit opt-in. Only exact
   near-return sequences of verified byte sizes are eligible; require static
   ELF IA16, minsize, same explicit section, compatible target attributes,
   nounwind, no unwind tables, CFI, personality or COMDAT. Use real byte costs
   (three bytes per jump and one helper copy). Preserve all other cases.
4. Test final links with one, two and no live callers, plus an intentionally
   split layout that the existing checked linker relocation rejects. Measure
   text size both before and after GC; a single surviving caller can grow.
5. Run the focused IA16 and adjacent outliner regressions, request independent
   review, then commit and push only the completed compiler stage.

Validation: the synthetic three-caller object shrank from 161 to 152 text
bytes; after section GC, three callers saved 9 bytes, two saved 3, one grew
by 3, and no callers retained no helper. A synthetic headless 8086 boot test
verified return values and stack/callee-register restoration. Two isolated
consumer builds at b4c7229ce8c0 measured CORE text 0xb79c versus 0xb6b9
(227 bytes saved), with INIT and SERVICE unchanged. An original-source DOS
list-of-lists guest probe passed on the outlined build. The final file size
was unchanged due to layout padding. This is not broad kernel qualification.

The prototype requires both LLVM options `-enable-machine-outliner=always` and
`-x86-ia16-outline-epilogues`; it is off unless explicitly enabled. For LTO,
pass both to the linker through `-mllvm`. Keep it off for a consumer until its
link uses the checked-relocation-aware linker. A link that separates a caller
and its helper is rejected rather than silently using a cross-segment jump.
