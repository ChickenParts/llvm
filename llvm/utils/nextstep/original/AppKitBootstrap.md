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

The source-built yacc and lex were then run in the NeXTSTEP guest with the
archived skeletons. Their parser outputs matched the bootstrap copies and all
six recorded command/comparison statuses were zero. To build pswrap, set
`NEXT_APPKIT_GENERATED_DIR` to the extracted guest results and set
`NEXT_APPKIT_GENERATED_TAR` and `NEXT_APPKIT_GENERATED_RECEIPT` to the original
results tar and read-only extraction receipt. The staging helper pins these
artifacts and verifies the built lex and yacc against the executables that ran
in the guest. It stages byte-identical lexer, parser, and header files with
receipts recording the archived grammar and skeleton inputs. The
`nextstep-original-appkit-generators` target links all three M68k tools and
checks their receipts. It does not establish that pswrap outputs or AppKit
objects have executed in a guest.
