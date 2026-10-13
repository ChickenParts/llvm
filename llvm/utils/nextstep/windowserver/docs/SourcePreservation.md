# WindowServer source-preservation audit

The supported overlay now stages the pinned consumer C files, headers, and
assembly files byte-for-byte. The independent host manifest still inventories
the original source. The generated `stage-status.json` records the path and
SHA-256 of every staged original input; the link helper checks those hashes
before using the original Makefile archive order. This prevents old build
directories from silently substituting transformed inputs.

## Removed consumer-source adapters

The historical `adapters/source-patches.json` contained 21 paths and 71
replacement records. These were output-copy edits, not edits to the archival
source tree. They are removed along with the patch composer and its test
machinery. Each path, purpose, and introduction checkpoint is listed here so
the real compile requirements remain visible.

| Original path | Removed rewrite and reason | Introduction checkpoint |
| --- | --- | --- |
| `stream/unixfopen.c` | Replaced cast-lvalue stores through `FileFd`/`FileSize` macros with direct `stm` fields. | `d2f82a85b54abd0b0e744bd0274d1a46b2daf4da` |
| `devpattern/patternpriv.h` | Removed the stale private `AllocScreenPrivate` declaration. | `ce69ce6840e5dfab1d8f6a9b67e43332c1f79b00` |
| `product/event.c` | Added a private forward declaration for the original event helper. | `1b9abf0c8996b5d8e1862ee7831f2fe0400105fc` |
| `product/ipcstream.c` | Replaced target-width cast-lvalue stores with explicit field assignments. | `1b9abf0c8996b5d8e1862ee7831f2fe0400105fc` |
| `product/ipcstream.h` | Changed the original procedure record to satisfy read-only use in the compiler. | `1b9abf0c8996b5d8e1862ee7831f2fe0400105fc` |
| `product/machportdevice.c` | Rewrote a chained port assignment as a compiler-accepted expression. | `1b9abf0c8996b5d8e1862ee7831f2fe0400105fc` |
| `product/pscontext.c` | Changed IPC and stream construction behavior; later checkpoints added return semantics, allocation handling, and independent Unix child output. These are runtime behavior changes. | Initial adapter `1b9abf0c8996b5d8e1862ee7831f2fe0400105fc`; follow-ups `47f5a06baf82af83d7a90aa257b70c2d2eeaa4f2` and `1cceb41eadefc17308a51e7a8f5bb6a4d44db653` |
| `postscript/contextimpl.c` | Added rollback and ownership changes for forked Unix streams; this changes runtime behavior. | `1cceb41eadefc17308a51e7a8f5bb6a4d44db653` |
| `product/windowops.c` | Added private forward declarations for internal helpers. | `1b9abf0c8996b5d8e1862ee7831f2fe0400105fc` |
| `bintree/causeset.c` | Added a private helper declaration. | `432d37c06967f9e9a71734242243654a99075673` |
| `bintree/extent.c` | Added private helper declarations. | `432d37c06967f9e9a71734242243654a99075673` |
| `bintree/drivers.c` | Changed the original operator vector declaration for const handling. | `432d37c06967f9e9a71734242243654a99075673` |
| `bintree/windowlist.c` | Changed internal procedure definitions/linkage to expose helpers. | `432d37c06967f9e9a71734242243654a99075673` |
| `bintree/layer.c` | Added private prototypes for static layer helpers. | `432d37c06967f9e9a71734242243654a99075673` |
| `fonts/fontbuild.c` | Replaced cast-lvalue pointer stores with explicit storage operations. | `432d37c06967f9e9a71734242243654a99075673` |
| `graphics/gstates.c` | Replaced a cast-lvalue extension store. | `432d37c06967f9e9a71734242243654a99075673` |
| `graphics/pathpriv.c` | Changed a coordinate debug trace to a compiler-accepted format. | `432d37c06967f9e9a71734242243654a99075673` |
| `graphics/pathreduce.c` | Changed helper visibility for ordered trapezoid reduction. | `432d37c06967f9e9a71734242243654a99075673` |
| `graphics/stroke.c` | Removed a redundant block-scope prototype. | `432d37c06967f9e9a71734242243654a99075673` |
| `mp/mpconv12.c` | Added C fallbacks for original m68k inline rotate operations. | `ea2af25771d0f93b8ecde1ecbb04626855a1ada8` |
| `bitmap/bm34comp.c` | Added C fallbacks for original m68k inline word stores. | `ea2af25771d0f93b8ecde1ecbb04626855a1ada8` |

The native archive and assembly inputs are not replaced with semantic
compatibility copies. In particular, the stream ownership changes above are
not carried into the source tree as fixes. The supported scope is compiler,
assembler, and linker support for the real inputs.

## Removed assembly and startup transformations

Commit `6a3a70a85d14cb1ad805a45d4bff2861af7d420a` added a translator that
converted the nine pinned Sun-style `.s` units into new `.S` files and emitted
translation receipts. The stage now copies the original lowercase `.s` bytes;
the assembler sees the source spelling directly. Unsupported syntax is a real
assembler failure tracked by [LLVM #154](https://github.com/ChickenParts/llvm/issues/154).

Commits `b293cda92e96534db1568bf91fce7742ec255589` and
`25ceffe37e2a038f4f6907fd47fa93e1136cd805` introduced a rewritten startup
assembly path, synthetic Mach declarations, and a compatibility archive for
the original `compat.c`. Those generated headers and startup shims are removed.
The link description uses only the pinned original `pscrt0.o`, whose manifest
hash and source-tree location are validated. This is an eligible prebuilt
original input; it is not a claim that the overlay builds startup from original
startup source.

The opt-in startup, event ABI, and screen negotiation diagnostic source
profiles are also removed. Their initial checkpoints were
`867a73e4f51a9fea7058695ad5144c2efdca7e6b`,
`00277de4b8933e41f79c3ebb10a52c57b696677a`, and
`060b06a0b260ad64eeba5fe187df0be28e124ed6`. The startup tracing was extended
by `873b1ef030bcf19c93b8e9ef8ee4b3e11ff5bfd2`,
`aa37d6f26f34555889b12f5ae14eae2949b59e3c`,
`45987e62d40337e5417a935c6aa6a7a2609f599e`,
`8dcce3922056b928624206ac2445b3ecfb508f2f`,
`326d3ebcd6a98b871d5f1bd23f72f45ea2257355`, and
`8faa18c7a6b463068c096fe86cc5184ccaf774e8`. All profiles, hash-guarded
adapter catalogs, composer, injected C harness templates, and source-aware
injection tests are removed. Old cache settings that enable these profiles
fail configuration. Historical diagnostic images and receipts remain separate
evidence and do not describe this byte-preserving profile.

## Current build evidence and exposed blockers

On 2026-10-13, a fresh Ninja `DEVELOP` configure completed with the pinned
manifest: 18 package groups, 215 C units, and 9 assembly units. The stage target
copied all 224 consumer inputs with matching source hashes. The independent
SDK event ABI target and maintained manifest/stage/provenance/PS link/PS.VM
bundle tests passed. The host `csh` generator was unavailable; the staged
operator-table outputs remain pinned generated inputs and the stage receipt
marks that host step unsupported.

The fresh `nextstep-windowserver-archives` build failed on original inputs.
The complete log is
`/mnt/build/llvm/nextstep-windowserver-rollback-20261013/archives.log`.
Ninja reported 18 failed object rules and 442 compiler/assembler error
diagnostics. The material classes are:

* **Original C declaration and linkage conflicts:** 26 “static declaration
  follows non-static declaration” errors in `bintree/causeset.c` (1),
  `extent.c` (5), `windowlist.c` (2), and `layer.c` (18), plus a conflicting
  `NXRegisterOps` type in `bintree/drivers.c`. These are exposed by removing
  inserted private declarations and linkage edits.
* **C language/target-width incompatibilities:** 12 cast-lvalue assignment
  errors in `fonts/fontbuild.c`; the removed fallback in `bitmap/bm34comp.c`
  fails on its two inline-assembly operands. The independent libdb compile
  receipt records the same cast-lvalue language gap in `db.c`/`internal.h`,
  tracked by [LLVM #153](https://github.com/ChickenParts/llvm/issues/153).
* **Original inline assembly spelling:** `mp/mpconv12.c` has six rejected
  inline-assembly operands; the three original `.s` units `mp/copyrect.030.s`,
  `bintree/piece.030.s`, and `coroutine/xfersun.s` account for 329 diagnostics
  (including invalid operands and one expected-register diagnostic). This is
  the native assembler gap tracked by LLVM #154, not a translated assembly
  acceptance.
* **Original declarations/types and legacy include collisions:** 19 callback
  pointer errors in `mp/moverect.c`, two cache pointer errors in
  `fonts/cacheimpl.c`, and a pointer argument error in `fonts/fontshow.c`;
  two missing-return diagnostics in `fonts/cicache.c` and
  `mousekeyboard/routines.c`; and 15 Mach struct redefinitions (45 diagnostics)
  when the original kernel headers and SDK Mach interface headers overlap in
  `mp/mp.c`.

These are failure evidence, not a request to rewrite source or force the
archives through. Root separately recorded the original libdb cast-lvalue
diagnostic in
`/mnt/build/llvm/next98-consumer-source-identity-20261013/libdb-ninja.log`
and native Sun-spelling assembler reproducers in
`/mnt/build/llvm/root-no-source-patching-audit-20261013/sun-original.log`.
The full WindowServer image and PS.VM remain unaccepted for this build profile.
