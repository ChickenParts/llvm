# Original passwd generator and provider qualification plan

**Goal:** Bootstrap original rpcgen, generate the exact original NetInfo
MIG/XDR inputs, and compile/inventory the genuine public passwd provider slice
for #217. No original source repairs, fallback aliases or host replacements.

**Architecture:** Original Makefiles remain untouched. External Ninja
qualification builds compile original sgcmds-18 rpcgen at O0/O1 against the
matching SDK; original vers_string executes in an owned headless source-kernel
guest. The source-built target rpcgen and the previously pinned source-built
migcom then generate the original interfaces. Compiler inputs, outputs and
retained bootstrap runtime dependencies are recorded explicitly.

- [x] Independently audit exact generator recipes and source selection.
  The public provider is netinfo/getent_pw.c. Its direct generation inputs are
  usr.include/netinfo/lookup.defs and _lu_types.x; do not pull in the entire
  unrelated ni_prot/nibind client surface as a prerequisite.
- [x] Compile the eight rpcgen CFILES at O0 and original -O (O1), with
  GNU89, writable strings, NeXT_MOD and __STRICT_BSD__. Keep warnings visible.
  The original recipe also requires a real generated vers.o; compilation alone
  does not qualify the executable. This generator bootstrap uses the retained
  SDK import archive and guest libsys_s.B.shlib, not the new raw static runtime.
- [x] Compile gen/getpwent.c and netinfo/lu_utils.c at O0/O1. Preserve initial
  failure logs. Select the source's existing __GNU__ token-paste branch rather
  than translating comment pasting, and supply the already-qualified original
  Mach interface headers. Record these as build-input/configuration gaps, not
  new compiler defects.
- [ ] Run the unchanged original vers_string.csh in the guest from logical
  sgcmds-18/usr.bin/rpcgen, with exact `vers_string -c rpcgen` arguments. Extract
  generated vers.c and its status/provenance. Do not synthesize version globals.
  Link the original source-built rpcgen at both optimization levels through
  the maintained Clang driver, retaining the genuine SDK/libsys_s import pair.
- [ ] Add default-off maintained RPC generator build targets following existing
  original command/provider patterns. Require verified original version-source
  provenance for linking; leave object-only diagnosis possible without invented
  version code. Guard source/header/output identities, record the retained
  runtime dependency, and validate option-OFF separately. Independent review
  and root O0/O1 builds precede integration.
- [ ] Run the pinned original source-built migcom on lookup.i, preprocessed
  without rewriting lookup.defs. In the same owned guest, run each new rpcgen
  on unchanged _lu_types.x with original -h and -c recipes, in separate profile
  directories. Record actual statuses and output hashes; compare O0/O1 outputs.
  Preserve failures instead of replacing either generator with a host tool.
- [ ] Compile original getent_pw.c plus generated lookupUser.c and
  _lu_types_xdr.c at O0/O1 using the exact generated headers. Inventory the
  combined five-provider slice (including lu_utils/getpwent) against the
  previously qualified runtime/libdb/atof pool and original CSU/builtins.
  This is a compile/symbol-closure stage, not a claim of passwd runtime behavior.
- [ ] Extract and rehash transferred programs, original inputs and generated
  outputs through the read-only NBD/UFS path. Verify the kernel and parent pins,
  stop the owned headless guest, record receipts/limits in #217 and this ledger,
  commit/push and integrate tested work by rebase to metachicken.

Artifacts: `/mnt/build/llvm/next217-passwd-20261026/`. The eight rpcgen C units
compile without source/header changes at both levels (535 original warnings per
profile). The SDK libsys_s.a is an FVMLIB import archive naming
`/usr/shlib/libsys_s.B.shlib`; matching guest execution is still an explicit gate.
No paid-agent budget or new compiler semantics are assumed.
