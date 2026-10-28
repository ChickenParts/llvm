# Original static WindowServer provider closure

This records the four-import baseline before the original sound library.
The [sound follow-up](2026-10-27-next-original-sound-provider-acceptance.md)
records the subsequent three-import replay and its acceptance limits.

## Scope

Issues #217 and #263 require a coherent original static runtime and native
syscall ownership before WindowServer execution acceptance. This batch adds
bounded, default-off CMake/Ninja profiles for the original sources. Archived
source, headers and assembly remain untouched. Existing explicitly approved
repair profiles are independent and are not enabled here.

The integration includes 88 bounded provider objects in 13 archives: math30,
direct C13, native server syscalls16, hostname1, group2, NetInfo client6,
RPC/inet9, streams9 and exception/strtod2. The old twelve-syscall profile remains
available independently and is not also passed into the consumer graph.

## Generation and provenance

NetInfo's six-member client library contains three original C members and
three outputs of source-built original RPCgen. A headless source-kernel guest
ran original RPCgen with the original CPP's exact M68k slice, original `.x`
inputs, and original Makefile commands. The client initializer `sed` expression
is the archived recipe, not a new repair. All six command statuses are zero.

Evidence:

- `/mnt/build/llvm/next217-ni-rpcgen-20261027/GENERATION-ACCEPTANCE.json`
- `/mnt/build/llvm/next217-ni-rpcgen-20261027/results/extraction.json`
- `/mnt/build/llvm/next217-ni-rpcgen-20261027/OWNED-PROCESSES-FINAL.json`

The guest and read-only NBD export were stopped after extraction. This receipt
qualifies generation only; it does not prove NetInfo client or server runtime
behavior. The profile rehashes absolute producer/source paths from the receipt
and therefore requires those local private qualification inputs to remain
available. It is not a relocatable SDK package.

The original processed runtime already contains `INDR00055.o`, which supplies
`_environ` as an indirect reference to startup's `__environ`. The actual graph
uses that existing object; no new environment alias or new indirection pass is
required by `execv`.

## Acceptance performed

The parent overlay was configured and tested with the shared tested Clang/LLD
and original sources/SDK/kernel headers. The independent profile reviews
covered pins, source selection, definitions, archive/index identity, producing
compiler/archive metadata, and failure guards.

- Original twelve and extended sixteen syscall profiles: recipe/order,
  definitions, artifacts, mutation, receipt invalidation and recovery checks.
- Hostname: original syscall recipe, sole `cerror` reference, artifact checks.
- Group, NetInfo and RPC/inet: O0/O1 builds; source/recipe/header tampering,
  object/archive identity, producing-tool replacement with preserved mtime,
  provenance/argv tampering and output symlink rejection.
- Streams: O1 only; live checks, archive symbol-index mutation rejection,
  default-off and profile guards, and missing dependency/sidecar recovery.
- Exception/strtod: O0/O1 builds; all defined external symbol names and kinds
  checked exactly, including rejection of an injected global data definition;
  archive index/provenance mutations, default-off/output guards and recovery.
- All seven new profile options verified OFF in a fresh default configuration.

Parent logs are under
`/mnt/build/llvm/next217-maintained-providers-20261027/`, including
`group-review-tests.log`, `client-build-tests.log`,
`rpc-hostname-build-tests.log`, `streams-group-build.log` and
`tail-o{0,1}-test.log`. Receipts attest as-built identities; consumers must run
the maintained live qualification target before consuming the archive.
Module-controlled failures invalidate receipts, but parent configure failure
or Ninja graph rejection before the guard runs can leave an old receipt.

## Remaining acceptance

The actual graph preserves the eighteen original WindowServer archives, nine
forced roots, thirty-six original aliases, source-built processed libc/runtime
and PostScript startup, raw libdb and compiler-rt. It replaces the earlier
diagnostic syscall input with native wrappers and adds the qualified provider
archives. Streams uses O1; the other bounded providers use O0.

The partial link succeeds. The final static link fails with exactly four
undefined names: `_rld_load`, `_rld_lookup`, `_rld_unload_all` and
`_SNDPlaySoundfile`, down from twenty-six before this provider work.
The original exception handlers and `strtod` are selected; streams'
original `globals.o` supplies the uncaught exception hook. No final executable
or guest runtime success is claimed. The linker also retains its observed
DWARF-unit warning for the combined original-source graph; this batch does not
qualify debug information.

Reproduction and captured hashes/maps are under
`/mnt/build/llvm/next217-complete-runtime-replay-20261027/`:
`prepare.rb`, `build.ninja`, `INPUTS.json`, `partial.log`,
`server.partial.map`, `final.log`, `verify.rb` and `RESULT.json`.
The partial object SHA256 is
`3f3d278402d05d4d4c94cdd7a3896c9d12cabcba258a657b975b8498d58cabf5`.
Ninja's final-link target is expected to fail; `verify.rb` checks the exact
remaining error set and the input/receipt hashes, rather than treating failure
as executable acceptance.

Source compilation and archive qualification do not establish runtime
behavior. Group fallback file/lookup semantics remain unchanged. Original
`strtod` scans its end pointer to whitespace/NUL and inherits original `atof`
behavior, including issue #254. Exception handler/setjmp/stream integration
still needs runtime fixtures. Streams' `EXPORT_BOOLEAN` setting selects an
original header interface, but the original external Makefile.lib setting has
not been recovered; it is an explicit modern profile choice.

RLD is tracked by #264 and sound by #265. Both require complete original
library recipes, generated version/data provenance, transitive dependencies
and actual guest acceptance. SDK fixed-VM imports and historical adapted
profiling objects are leads, not source-library acceptance. No stubs, ignored
undefined symbols, ignored duplicate definitions or new consumer aliases are
part of this batch. Static WindowServer linking and runtime acceptance remain
open in #217/#98/#82. Syscall/source-kernel guest acceptance remains #263;
shared libsys/FVMLIB work remains #218/#215.
