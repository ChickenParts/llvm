# Original non-profile RLD provider

**Status: pending.** The profile and complete archive have not yet been
qualified; the feature compiler is still building. The statements below
describe the intended checks and scope, not completed archive acceptance.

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
