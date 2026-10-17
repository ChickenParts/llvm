# Approved #185 design: original GNU escaped-hash macros

The original cc-31.1/cc/cccp.c collect_expansion routine (around lines 3180–3193)
explicitly drops a backslash immediately preceding # in a macro replacement
list and includes that # as a literal token. This occurs outside the traditional
mode branch. Quotes have their own handling. The source comments describe it
as useful for preprocessing non-C text. Normal # and ## behavior is separate.

Current shared Clang rejects function-like definitions containing \#0 in C,
but object-like macros and assembler-with-cpp retain the backslash. MC correctly
rejects that retained character. The original contract therefore belongs in CPP.

Recommended approach: add default-off -fgnu-escaped-hash (and its negative form)
to the driver/cc1 and language options. Under this explicit mode, both function-
and object-like macro replacement lists recognize adjacent logical \# outside
string/character literals, drop only that backslash, and retain the hash as a
literal preprocessing token. A following parameter still substitutes normally;
the escaped hash must not be mistaken for stringification. Preserve the prior
leading whitespace and logical adjacency after normal line splicing. Spaces
or comments between backslash and hash do not count as escaping. Keep ordinary
stringification, token pasting and diagnostics unchanged.

Alternative: enable the extension unconditionally in GNU modes. This changes
existing behavior more broadly and makes historical qualification less explicit.
Alternative: accept backslash/hash in the M68k assembler. That leaves C-mode
macro rejection unresolved and does not match the archived CPP contract.
Traditional preprocessing also changes ordinary #/## behavior and is unsuitable.

No MC behavior change, source rewrite, source adapter or post-preprocessing
filter is planned. Do not extend quoting of arbitrary characters. Initially
qualify the flag only for the unchanged NeXT kernel profile; default compilation
retains existing behavior.

Tests: C and Objective-C definitions, object/function macros, #parameter literal
versus ordinary stringification, mixed ## pasting, whitespace/comments, line
splicing, literals and malformed/unescaped hashes; explicit disable and default
controls; assembler-with-cpp output with no residual backslash; actual M68k link
instruction bytes (ordinary #0 versus escaped macro) and malformed operand
rejection. Test macro redefinition/PCH compatibility as relevant to LangOptions.

Acceptance: build feature compiler in isolation, run relevant LLVM lit suites,
compile unchanged kalloc/trap and libc/monitor using their actual RELEASE profile,
then retry locore and report any next distinct boundary without masking it.
Verify original source/generated input inventories. Only after compiler tests
and consumer checks pass, commit and immediately push, rebase onto metachicken,
push integration, and incrementally update the shared compiler with Ninja.
Document #185 closure only for the proven acceptance criteria. Other kernel
blockers (#184/#186/#187 etc.) remain explicit.

Baseline reproductions: BASELINE.json in this directory. The user approved this design on 2026-10-17. Implementation and validation
are tracked by the adjacent plan and the acceptance report. No paid Patty run is authorized by this draft.
