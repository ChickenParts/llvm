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
