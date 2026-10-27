# PostScript import and defaults closure checkpoint

Closed current-ps-o0/current-ps-o1 selectors now package the measured current
runtime archive with its genuine PostScript startup under the actual pscrt0.o
name. The startup_object_name enum permits only crt0.o/pscrt0.o and defaults to
crt0.o for old profiles. Five existing profile JSON files, ordinary package
outputs and provenance bytes remain unchanged. Import remains default-off.

Agent commit 7afb1094ea61 rebases as d3891c41fc84. Independent SPEC and QUALITY
reviews approve. Root fresh O0/O1 CMake/Ninja import/check/test runs pass; tests
24/111, no failures. Root compares genuine startup/probe bytes, full sixteen-
status ledger/controller, version provenance and original archive derivation
inputs. Agent also verifies legacy/current consumers, default-off, cross-receipt
and post-configure raw-input mutation rejection. Frozen import does not rebuild
or install libc or establish WindowServer/desktop acceptance.

Consumer inputs: /mnt/build/llvm/next217-postscript-import-20261027/o{0,1}/,
containing acceptance.json, input/ and guest/. Set existing import receipt,
input and guest variables to these paths, select current-ps-o0/current-ps-o1,
and use the maintained import/check targets. Output contains
libnext-original-libc-runtime.a, pscrt0.o, IND_LIST and provenance.json; it does
not disguise PostScript startup as ordinary crt0.o. Root evidence/commands:
/mnt/build/llvm/next217-postscript-import-root-acceptance-20261027/ACCEPTANCE.json.
Agent normalization and compatibility/negative logs are in the bundle root.

## Actual defaults closure

Matching O0/O1 localeconv consumers compile and partial-link, selecting
localeconv.o; final links fail on __NXGetDefaultValue/__NXRegisterDefaults.
The raw libdb definitions use one underscore while processed libc needs two.
No defaults DB member was selected, so its NXCopyStringBuffer dependency is
still conditional. Exact commands/why-load/hashes/exit receipts:
/mnt/build/llvm/next217-libdb-closure-20261027/{REPORT.md,receipt.json}.

Original profiled libsys aggregates raw components before one genuine indr
pass; that is a precedent, not a proved standalone static libc/db contract.
Do not process already-indirected libc twice or fabricate aliases. Qualify the
actual Objective-C hash-table provider and transitive extraction if needed.

A direct defaults consumer separately triggers LLD #258: a valid N_INDR alias
to an Undefined referent fails during -r. Native reduction matches genuine
INDR00006.o. The reviewed candidate preserves the pending alias through -r;
final missing-provider links remain errors. This does not fix the DB mismatch
or the pre-existing chained-alias TODO. Independent root acceptance and shared
rollout are still required before claiming canonical availability.

The proposed server static link preserves original 18-package order, nine
forced roots and 36 aliases, replacing only explicitly fixed-VM libsys_s inputs.
No complete current source-clean server archive set exists, so no partial link
is claimed as server acceptance. Proposal/symbol inventory:
/mnt/build/llvm/next217-server-static-plan-20261027/.

The new compiler mode and exactly two derived source repairs are explicitly
approved in 2026-10-27-windowserver-prototype-source-proposals.md. Their WIP
branches must pass independent review and feature acceptance before integration.
