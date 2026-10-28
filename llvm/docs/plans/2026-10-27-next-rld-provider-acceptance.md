# Original non-profile RLD provider

**Status:** The standalone module passed O0 and O1 archive qualification.
Parent-project integration, the actual WindowServer link and runtime loading
remain separate acceptance gates.

This profile builds the sixteen unmodified C files named by the archived
cc-31.1/ld Makefile, plus the genuine guest-generated ld_vers.c, in the
Makefile's order. It uses `-DRLD` without `-DSHLIB` or profiling, original
headers and SDK defaults. The compatibility option `-fgnu-zero-ifdef` is
scoped to symbols.c; the existing pointer-target qualifier mode is used for
original declarations. The profile does not demote conversion diagnostics.
The genuine version object contains external SGS_VERS and VERS_NUM and its
original stamp is checked as well as its external symbol kinds.

The generation receipt and its fixed local inputs are required; these are not
a relocatable SDK package. The version source SHA256 is
`d37549ff9417e2a21285acdd70d99dc577e89b0cd82fce8f0a51ac4f76ab3162`;
the generation acceptance SHA256 is
`0091467e46243246ebbfe248356c4c2cda51fac544fd2ee8b2aeea7424a541da`.
The receipt records the original generator, recipe, controller, cwd, stopped
guest extraction and successful generation. The original recipe and every
actual compiler dependency are hash-pinned in `rld-provider-manifest.json`.

The default-off module requires `NEXT_ENABLE_ORIGINAL_RLD_PROVIDERS=ON`,
`NEXT_LIBC_MACH_KERNEL_ROOT`, `NEXT_RLD_VERSION_ROOT`,
`NEXT_RLD_VERSION_SHA256`, `NEXT_RLD_VERSION_ACCEPTANCE`, and
`NEXT_RLD_VERSION_ACCEPTANCE_SHA256`, alongside the ordinary source, sysroot,
toolchain, Ruby, compiler and O0/O1 settings. The `NEXT_CLANG` compiler must
include the narrow conditional option. The targets are
`nextstep-original-rld-providers` and `nextstep-test-original-rld-providers`.
The producing target checks source, dependency and producer identities, exact
external definitions and kinds, object hashes, archive producer and inputs,
canonical ordered archive and index, and the version stamp before writing its
live receipt. Failed qualification invalidates the receipt. Tests exercise
input and provenance mutations, scoped flags, warning escalation, archive and
version corruption, default-off configuration, O2 rejection, output symlinks,
and missing depfile and sidecar recovery.

An archive qualification does not establish a successful WindowServer link or
runtime loading, lookup, call or unload. Those remain separate acceptance gates
for issue #264.

## Standalone qualification

The feature Clang at `/mnt/build/llvm/gnu-prototype-feature-build-20261027/bin/clang`
has SHA256 `3ecbce844a4fbdcb9ee58674250c1c51381fc028a46bfc55f861600992770902`;
its source commit is `f7cc54db58e2`. The selected archiver and nm come from
`/mnt/build/llvm/metachicken-llvm`. The standalone wrappers and builds are in
`/mnt/build/llvm/next264-rld-providers-20261027/`; their CMakeLists set the
source root to `/home/blanham/projects/NeXT/references/original-source/NeXTSrc`,
the kernel root to `/home/blanham/projects/NeXT/references/original-source/NeXTMach/mk-108.1`,
the SDK to `/mnt/build/llvm/nextstep-bringup/sdk-nextstep31`, and the version
root to `/mnt/build/llvm/next264-265-version-generation-20261027/results/extracted/vers217`.
The version acceptance path is
`/mnt/build/llvm/next264-265-version-generation-20261027/GENERATION-ACCEPTANCE.json`.

Both `ninja -C <build> -j2 nextstep-test-original-rld-providers` runs
completed successfully. The final producing targets were run again to refresh
the receipts. Logs are `test-o0.log`, `test-o1.log`, `final-o0.log` and
`final-o1.log` in that artifact directory. The manifest pins 119 original
inputs; the separately accepted generated version makes 120. It records 139
external definition name/kind pairs across the 17 members. No conversion or
return warning demotions were necessary. The O0 archive SHA256 is
`812efef7fbf80da7e10e3de8a34d10c590f200ecdff585d6f399fe3424dcea27`;
the O1 archive SHA256 is
`afafd0576c09ef6a1901bea1011f5e83efe600a70a8c074ddee2b4a0f200daef`.
These results use a standalone include of the module; they do not assert
that the parent project or downstream WindowServer has accepted it.

## Host-crash recovery, 2026-10-28

Recovered clean integration branch at `fe922fa65520`; verified this tip and
native-fixture/completion branches against GitHub. Shared compiler remains at
built revision `b9f30b61ae19`; it has not been replaced with the feature compiler.
The private feature compiler retains SHA256
`3ecbce844a4fbdcb9ee58674250c1c51381fc028a46bfc55f861600992770902`.

Fresh Ninja provider qualification passed at O0 and O1 for both RLD and the
Mach-O segment provider. Logs are under
`/mnt/build/llvm/next264-parent-coexistence-20261027/post-crash-o{0,1}.log`.

The preserved WindowServer graph, with those qualified original providers,
now completes both partial and final static linking. Post-link inspection
finds zero undefined symbols, real text definitions for `_rld_load`,
`_rld_lookup`, `_rld_unload_all`, and `_getsegbyname`, and no fixed-VM library
load command. No new aliases or source changes were added by this replay.
Evidence: `/mnt/build/llvm/next264-complete-server-replay-20261028/` contains
`INPUTS.json`, `RESULT.json`, Ninja commands, maps, logs, and inspected headers.
Executable SHA256:
`a03de839a0b690f7874808b431266e180cd285aeec9e5e6c613b8c2b668501fe`.
This establishes static-link closure only: native RLD guest execution and
WindowServer startup/desktop acceptance remain open.

Cleanup receipts also survived: 59 idle clean source worktrees were thinned,
reclaiming approximately 39.4 GB without deleting branch history. Restore with
`git -C WORKTREE_PATH sparse-checkout disable`. Full receipts are under
`/mnt/build/llvm/cleanup-20261027-large-worktrees/`.

## Native source-linked runtime acceptance, 2026-10-28

The maintained parent runtime-completion profile and its input/artifact/config
negative tests passed after integration. It builds four untouched original
assembly sources: standard setjmp/longjmp, sigstack, fsync, and ftruncate.
No additional aliases, runtime source edits or SDK libraries were used in the
standalone native RLD fixture link. SDK headers compile the new test itself.
The fixture project plan, configuration and forged-producer/stale-output checks
also passed. Evidence is under
`/mnt/build/llvm/next264-native-acceptance-20261028/`.

The resulting native executable SHA256 is
`2f880dec26b30abf40e07869f463bce45235442507346e22c98c245f608916df`.
It ran successfully under the pinned source-built mk-108.1 kernel and reviewed
M68k QEMU. Both cycles loaded the actual executable base, rejected a missing
lookup and missing module, appended error-stream bytes, loaded a genuine
MH_OBJECT with an external helper relocation, resolved/called its entry point
and returned 42, then unloaded with deallocate=1. Stale lookup and repeated
empty unload checks passed. Guest result: `NATIVE_RESULT=0` and
`RLD_NATIVE_PASS cycles=2`.

The stopped guest disk was exported read-only. Extracted executable, module,
and script bytes match the host payload hashes. The exact result archive has
SHA256 `7e073bccfd85a38c02a4e898a7b70ed9c462d82817e2baaf437e61fa5bde0cd3`.
`GUEST-ACCEPTANCE.json`, `verify-results.rb`, the extracted logs and link plan
record evidence and limits. The screenshot is
`/mnt/build/llvm/next264-native-runtime-20261027/guest/native-run-20261028.png`.
Owned QEMU and NBD processes were stopped and host-visible cleanup verified.

This qualifies the fixture's exercised paths, not direct proof of VM unmapping,
full ISO longjmp(env,0) behavior, all RLD relocation formats, or WindowServer
startup/desktop operation. Those remain separate acceptance work.

## Shared compiler rollout and interpreter bootstrap, 2026-10-28

Tested branch work was rebased into and pushed on `metachicken` at
`2ba294c4cdbc55f2944ec095ca12dea64f487491`. The coordinated shared source was
updated to that revision, and incremental `ninja -j8 clang` completed 902
steps without changing build configuration. Published Clang SHA256:
`be08c7319605595bfbc970f0267bdae4ca3ac1c72c46b826ddb8d678ed4448b9`.
The post-build focused GNU conditional/IA16 runtime driver tests passed 7/7.
IA16 and M68k compiler-rt runtime queries resolve existing archives correctly.

The three source provider profiles were built/live-qualified again with this
shared compiler. A fresh native fixture link produced byte-identical executable
and module files to the accepted guest payload. Evidence:
`/mnt/build/llvm/next264-shared-acceptance-20261028/`, including
`SHARED-TOOLCHAIN.json` and `GUEST-BYTE-EQUIVALENCE.json`. The ChickenOS session
was notified that normal compiler consumption could resume.

The actual source-linked WindowServer also passed a bounded interpreter
bootstrap in the disposable source-kernel guest. Original DEVELOP VMFLAGS,
STREAMKEY and VERSION were used. Archived names-registration scripts were
staged byte-for-byte in their expected relative layout; a new diagnostic
expression registered the names, evaluated 1+2==3, printed a marker, flushed,
and quit. Extracted result: `SERVER_RESULT=0`, `WS264_ARITH_PASS`.
Executable and all staged script bytes were verified against host hashes.
Evidence: `/mnt/build/llvm/next264-windowserver-bootstrap-20261028/`, notably
`BOOTSTRAP-SCRIPTS.json`, `verify-results2.rb`, and `results2/RESULT.json`.
Result tar SHA256:
`e8a38fbf08159ba75ba5d8dca3c02abced226ef20f5c3534675c78fa7b66dcbd`.

An earlier diagnostic omitted registration and used `==` before its defining
print.ps script; it aborted and is retained under `results/` as an invalid
bootstrap probe. A screenshot sampled too early during the repeat still
showed that old run; exported guest logs supersede that observation. Neither
run establishes a compiler crash. No original source was changed for these
probes. Owned guests and NBD exporters are stopped, with host-visible cleanup
verified. Full original PS.VM generation, WindowServer startup, rendering,
input, and desktop operation remain unqualified.
