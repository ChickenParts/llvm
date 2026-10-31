# Original AppKit generator bootstrap

The optional `NEXT_APPKIT_BOOTSTRAP_DIR` points to the initial NeXTSTEP guest
results of `vers_string -c lex`, `vers_string -c yacc`, and the guest yacc
`-d` run on the archived lex `parser.y`. The exact outputs and the command
status log are pinned in `appkit-bootstrap-inputs.json`. The two version files
retain the guest's original build timestamps and are not regenerated on the
host. These are bootstrap inputs, not proof that the source-built tools ran.

With `NEXT_ENABLE_APPKIT_GENERATORS=ON`, Ninja targets
`nextstep-original-appkit-lex` and `nextstep-original-appkit-yacc` compile the
archived sources and bootstrap inputs and link M68k executables against the
configured SDK and compiler runtime. Each target rechecks source and bootstrap
hashes and all object and executable receipts on every invocation, including
when Ninja considers outputs up to date. Linking records hashes of the linker,
compiler, startup object, libraries, and compiled objects.

These targets do not run the tools. Acceptance of downstream lexer and parser
outputs requires a separate guest run of these source-built executables, with
archived skeletons and comparison against the bootstrap parser. Guest pswrap
execution and the complete AppKit compilation remain separate requirements.
