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

Source-built pswrap was run in the NeXTSTEP guest on all eight original wrap
inputs with the AppKit Makefile flags `-a -r -S shlib.h`; all eight command
statuses were zero. The extracted result tar SHA-256 is
`584f46655492ab0e02bb863e21d461c64333bd75fc6cf66cc677cbefa0fd77eb`.
The pinned extraction receipt records the guest kernel, executable, input tar,
runner, and frozen disk evidence. Set `NEXT_APPKIT_WRAP_RESULTS_DIR`,
`NEXT_APPKIT_WRAP_RESULTS_TAR`, and `NEXT_APPKIT_WRAP_RECEIPT` to those guest
results and evidence to enable `nextstep-original-appkit-wraps` and 20 more
historical AppKit classes. Each generated file is byte-staged with its own
receipt covering the source wrap, pswrap executable, status log, tar, and
extraction receipt; the object targets recheck these receipts on every run.
With the qualified MIG inputs, the four historical object groups compile 89 of
the original 115 `.m` files. This is object compilation, not an AppKit link or
runtime acceptance. The remaining sources require further original interfaces
or resolution of compiler/source diagnostics.

`nextstep-original-appkit-wrap-objects` additionally compiles the eight
source-built pswrap outputs as separate objects. The image wrapper uses the
pinned original `ps-45.8/include/imagemessage.h` under its historical
`windowserver` namespace; the shared-library include comes from the pinned
`libNeXT-52.2/shlib.h`. These eight generated-source objects are separate from
the 89 original `.m` files counted above.

`appkit-wrap-lvalue-inventory-20261031.json` records the separate diagnostic
pass over all 115 original files with guest wrap headers, historical headers,
qualified MIG inputs, and both existing qualifier and lvalue compatibility
modes enabled for the entire probe. It records 83 successes and 32 first
failures: seven need `pbs.h`, one needs `ss.h`, and 24 stop at compiler or
source diagnostics. Those are first errors, so further blockers may appear
when they are resolved. The maintained targets enable compatibility modes only
for the individual files that need them. The original AppKit `pbs.defs` and
`ss.defs` are available, but their genuine generated outputs have not yet been
qualified for this build.

The original AppKit `pbs.defs`, `ss.defs`, and `app.defs` were subsequently
preprocessed using the qualified historical libc/Mach include roots and run
through the previously qualified libc source-built `migcom` in the guest. This
is the earlier libc generator (SHA-256 beginning `c4bd1afc`), not the separate
coherent-kernel MIG generator. All three guest statuses were zero; the result
tar SHA-256 is
`46dd4944150b8d227893482e5c2150c05d7ba3032331f7a6295e71209352c79a`.
The optional `NEXT_APPKIT_MIG_*` inputs bind its nine staged outputs to that
tar, the frozen-disk receipt, the input tar, preprocessing receipt, and the
qualified tool receipt. Their receipts recheck all recorded preprocessing
inputs, including when timestamps are preserved. With these inputs, three
more original classes compile. `appkit-wrap-mig-inventory-20261031.json`
records the updated diagnostic probe of all 115: 86 successes and 29 first
failures. One stops on missing `ldsyms.h`; 28 stop on compiler or source
diagnostics. Further blockers may appear after those are addressed.

The 2026-11-01 maintained build additionally exposes the byte-pinned original
`cc-31.1/include/ldsyms.h` and reproduces the parent `libNeXT-52.2/Makefile`
directory-derived `MINOR_VERS_STRING` input. This compiles `systemUtils.m`.
`Button.m` and `Cursor.m` explicitly disable modern Objective-C related-result
inference using the existing frontend option, without suppressing diagnostics.
The current driver drops its ordinary spelling (#283), so those two entries
temporarily forward it with `-Xclang`. Together these establish 89 maintained
original translation units plus the eight generated wrapper objects. The
earlier diagnostic inventories above remain unchanged historical checkpoints.
