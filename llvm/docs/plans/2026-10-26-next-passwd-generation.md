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
- [x] Run the unchanged original vers_string.csh in the guest from logical
  sgcmds-18/usr.bin/rpcgen, with exact `vers_string -c rpcgen` arguments. Extract
  generated vers.c and its status/provenance. Do not synthesize version globals.
  Link the original source-built rpcgen at both optimization levels through
  the maintained Clang driver, retaining the genuine SDK/libsys_s import pair.
- [x] Add default-off maintained RPC generator build targets following existing
  original command/provider patterns. Require verified original version-source
  provenance for linking; leave object-only diagnosis possible without invented
  version code. Guard source/header/output identities, record the retained
  runtime dependency, and validate option-OFF separately. Independent review
  and root O0/O1 builds precede integration.
- [x] Run the pinned original source-built migcom on lookup.i, preprocessed
  without rewriting lookup.defs. In the same owned guest, run each new rpcgen
  on unchanged _lu_types.x with original -h and -c recipes, in separate profile
  directories. Record actual statuses and output hashes; compare O0/O1 outputs.
  Preserve failures instead of replacing either generator with a host tool.
- [x] Compile original getent_pw.c plus generated lookupUser.c and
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

## Generator and public-provider checkpoint (2026-10-26)

The unchanged original version script ran successfully in the owned guest.
Maintained rpcgen builds at O0/O1 use its verified `vers.c`; the O0 guard suite
passes 13 runs / 60 assertions. Source-built original MIG and both newly built
rpcgen executables generated the original NetInfo interfaces successfully.
O0/O1 rpcgen header and XDR output bytes match. The bootstrap still retains the
original SDK crt0/import library, guest csh/libsys_s and media preprocessor.
The old kernel cannot execute the media universal container; its unchanged
m68k slice was extracted and executed successfully. This is generator acceptance,
not a fully source-built bootstrap chain.

All five provider objects compile at O0/O1: original getpwent.c, lu_utils.c,
getent_pw.c, and generated lookupUser.c / _lu_types_xdr.c. The public provider
needs the already-qualified `-fnext-pointer-target-qualifier-compat` mode for
its mutable getpwnam parameter versus the original const-qualified declaration.
The strict-BSD experiment is invalid: original stdlib.h explicitly rejects it.
No original sources or headers were edited; failed diagnostics remain preserved.

The force-loaded symbol union includes the prior 200-member runtime, 11-member
libdb, two atof objects, this five-object slice, original CSU and builtins.
Both public passwd names resolve to getent_pw.c. Both profiles have the same
21-name provider worklist: dbm_close, dbm_fetch, dbm_open, endnetgrent,
getnetgrent, htonl, innetgr, setnetgrent, usingypmap, xdr_array, xdr_free,
xdr_int, xdr_opaque, xdr_pointer, xdr_string, xdr_u_long, xdrmem_create,
yp_bind, yp_first, yp_match and yp_next (Mach-O names carry a leading underscore).
The complete union also reports the previously explained four malloc-server
callbacks, the consumer main entrypoint, and five unwinder references caused by
force-loading the builtins archive. These counts do not establish ordinary
archive extraction, final-link or passwd guest-runtime acceptance.

Evidence: artifact-root `ACCEPTANCE.json`, `passwd-union-inventory.json`,
`public-provider-qualified-commands.json` and `results-final/validation.json`.
The owned guest is stopped and the parent disk hash remains
`bd3588ccb55dd726e2867be4f3ff9ccb286e4cc5124c14df5d43f6a2ac497293`.
The controller's unsupported mkdir -p warnings and the initial fat-container
execution failure are retained; all actual generator exit statuses are zero
and generator stderr is empty. Next: original XDR/byte-order provider closure,
then NDBM/YP/netgroup dependencies and bounded passwd guest tests.

## Public passwd static-link and guest checkpoint

The previous 21 provider-name worklist is now resolved at O0 and O1 without
editing original sources. Added 36 original provider objects per profile:

- RPC/XDR core: xdr, xdr_array, xdr_mem, xdr_reference; original next/net
  htonl and ntohl assembly.
- NDBM and fallback lookup: gen/ndbm, net/getnetgrent, net/innetgr,
  yp/yp_bind, yp_match, yp_enum and yp_data.
- Netgroup/protocol/client closure: netinfo/getent_netgr, yp/ypxdr,
  ypv1_xdr, ypprot_err, rpc/clnt_udp, pmap_prot, auth_none, bindresvport,
  pmap_getport, rpc_prot, rpc_comdata, rpc_dtablesz and compat-sys5/strpbrk.
- Original assembly: next/net/htons, next/gen/bcmp and strncmp,
  next/ansi/memcmp, and next/sys bind, connect, getsockname,
  getdomainname, recvfrom and select.

Initial yp_bind static-redeclaration errors are preserved. Its successful
build uses existing `-fgnu-static-redecl` only for that file. The initial
Clang assembly invocation rejected unprefixed registers in btst/moveq;
the established native assembly recipe, llvm-mc with
`-m68k-register-prefix-optional`, assembles the original files unchanged.
These were missing recipe options, not new compiler defects.

The authored `libc-passwd-smoke.c` calls the real public getpwnam("root")
and getpwuid(0), checking both results' UID and name. Both optimization
profiles link statically with no undefined symbols and no FVMLIB imports.
The normal link trace does not extract malloc_server.o or unused unwinder
providers. The complete diagnostic union still reports the same four optional
malloc-server callbacks, five force-loaded builtins unwinder references,
and the application's main; no further runtime-provider names remain.

The baseline and both candidate executables returned zero in the owned
headless source-kernel guest. Each candidate printed
`PASSWD217 name and uid lookup passed`; all three stderr files were empty.
Transferred programs/controller were extracted via read-only NBD/UFS and
rehash identically. Result archive SHA256:
`49dd0e2026d1902e76f93406e2fbaa7a1ac7ecaab34a642fe244185b7d44477e`.
Guest kernel matches the existing pin. The owned guest exited and the
host-visible process check found no owned QEMU remaining. Parent disk SHA
is unchanged. No shared compiler configuration or binary was changed.

Evidence under the artifact root: `PASSWD-ACCEPTANCE.json`,
`passwd-programs.json`, `passwd-network-tail-union-inventory.json`,
`xdr/commands.json`, `passwd-next/qualified-commands.json`,
`network-tail/qualified-commands.json`, and `results-passwd/validation.json`.
The earlier generator-only `ACCEPTANCE.json` is retained separately.

Remaining #217 acceptance work:

- [x] Promote the qualified passwd/network provider recipe into guarded,
  default-off maintained CMake/Ninja targets, including generated-input pins.
- [ ] Reconstruct the historical combined source-built archive selection,
  ordering, index and IND_LIST indirections, rather than promoting the raw
  diagnostic object union as the finished runtime.
- [ ] Broaden local passwd/XDR tests, then separately qualify real NetInfo/YP
  service behavior. This checkpoint proves the bounded single-user root
  lookups, not network-server interoperability or the whole OS.

Maintained-target implementation/validation: `2026-10-27-next-passwd-provider-targets.md`.
The new target's actual objects also pass the bounded static guest lookups at O0/O1.
