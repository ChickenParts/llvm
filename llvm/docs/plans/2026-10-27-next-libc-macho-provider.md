# Original libc Mach-O provider checkpoint

The remaining original RLD consumer requires `_getsegbyname`. The original
`libc-34.1/libc/next/gen/Makefile` lists `getsegbyname.c` in `CFILES`; that
unchanged source walks the executable's load commands using `_mh_execute_header`
and calls `strncmp`. The native M68k object has exactly the external symbols
`T _getsegbyname`, `U __mh_execute_header`, and `U _strncmp`. This provider
neither defines the linker header nor supplies a replacement implementation.

`MachoProviderTargets.cmake` is independently default-off. When enabled it
pins the source, recipe, original `ldsyms.h` and `sys/loader.h`, and all live
Mach header dependencies; captures the compiler, argv, dependencies, object,
archiver, Ruby executable, and compile/archive helpers; checks the exact external name/kind set and canonical
indexed archive; and guards output paths. It does not change the parent
project's existing profiles. Integration and guest runtime execution remain
separate work.

Validation used the shared compiler read-only and standalone Ninja builds in
`/mnt/build/llvm/next264-macho-provider-20261027/`: O0 ran
`nextstep-test-original-libc-macho-providers`, and O1 ran
`nextstep-original-libc-macho-providers`. Both succeeded. Tests cover default
off, invalid optimization, output symlinks, missing-output recovery, source pin
and CFILES mutation, archive index, producer and input identities (including mutated Ruby and compile-helper hashes), extra symbols,
and wrong symbol kind. Original headers produce 28 existing extra-token
warnings; no diagnostic suppression was added. Receipts are in the respective
`o0/libc-macho-providers/receipt.json` and `o1/libc-macho-providers/receipt.json`.
