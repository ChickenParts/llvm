# Approved WindowServer compilation checkpoint

DEVELOP/O0 builds 224 native M68k Mach-O objects (215 C, nine assembly) and
18 archives. All 326 original-backed staged inputs remain unchanged. Two
compilation inputs use the exact approved cache and matrix repair profiles;
archived originals remain untouched. Mouse/trace candidates remain unapproved.

The default-off GNU89 prototype-pointer mode retains warnings, normal Werror
and strict defaults. Independent acceptance covers 44 maintained RUN commands,
four PCH combinations and the original consumer with 67 unchanged dependencies.
Repair tests cover isolation, tamper rejection, provenance and independent
original/derived behavior controls. Host tests do not prove target runtime safety.

Evidence under /mnt/build/llvm:

- next167-full-archives-20261027/ACCEPTANCE.json: successful build/test exits,
  exact flags, all object/archive/source hashes. Pinned original generated
  operator inputs were reused; host generators were not qualified.
- next167-mode-root-acceptance-20261027: independent private compiler tests.
- next167-repair-root-acceptance-20261027: enabled/default profile tests.
- next217-server-providers-20261027: actual selected-reference inventory.

The separate diagnostic static link retains original archive order, nine roots
and 36 aliases, explicitly removing the fixed-VM libsys_s root. Its original
numeric-literal failure is #260. The private candidate completes the partial
link; final linking fails with 51 undefined names (41 direct providers, ten
aliases). All 64 partial undefined names, including 13 alias bases, are accounted
for. Separate component archives remain candidate inputs, not accepted closure.
No synthetic providers or ignored undefineds are used. Direct N_INDR preservation
is #258; chained aliases remain #259.

PostScript import profiles retain real pscrt0.o and the complete positive/negative
startup ledger. No full server startup, PS.VM, graphics, input or client/IPC
acceptance is claimed. #167, #217 and #82 remain broader work.

The reviewed mode, repairs and #258 were pushed at 578f75168966; #260 followed
at a528fd16de44 after SPEC and QUALITY approval. Shared Clang and LLD now report
a528fd16de44. The unchanged-config incremental builds completed successfully;
shared validation passed 44 mode RUN commands, four PCH cases, the unchanged
consumer, 19 direct-alias commands and 51 word-literal commands. Actual shared
full-server partial linking succeeds and final linking rejects 51 missing names.
Deployment receipt: next217-shared-rollout-20261027/ACCEPTANCE.json. The 224-object
compilation receipt above used the independently validated private compiler.

A separate syscall replay selects the exact 12 missing wrappers when placed
after the runtime, but stops at mixed LLVM-generation text-section attributes.
This is tracked as #261, with native standalone and both-order controls in
next217-server-direct-provider-replay-20261027. Other O0 C candidates built for
M68040/soft-float were withheld pending compatibility proof with the server
M68020/68881 profile; no provider closure is inferred from archive existence.

## Text metadata follow-up and final deployment

#261 is fixed and integrated at 68e58794b1ca. The NeXT relocatable validator
permits differing PURE flags only for regular __TEXT,__text; output already
clears modern instruction flags. Other attribute/type/section checks stay strict.
Independent SPEC and QUALITY reviews approved; root ran 26 focused commands
with the earlier shared-linker rejection retained as a red control.

Shared Clang and LLD now report 68e58794b1ca after another successful unchanged-
configuration incremental Ninja build. Final shared validation passed all 44
mode, four PCH, 19 direct-alias, 51 literal and 26 text-attribute commands, plus
the unchanged consumer/dependency checks. The syscall diagnostic partial link
now succeeds, selecting exactly 12 wrappers and cerror from the existing runtime;
final linking still rejects 39 undefined names. No server execution is claimed.
The final rollout receipt is next217-shared-rollout-20261027/ACCEPTANCE.json;
syscall replay evidence is its syscall261 subdirectory.

The bounded profile audit corrects the earlier categorical withholding of O0
M68040 soft-float C providers: inspected integer/pointer call boundaries agree,
and eight candidate archive members match source/build receipts. They can be
considered for diagnostic replay and targeted 68040 guest qualification. Shared
structure layouts, callbacks, dependencies and emitted division instructions
still require tests; this does not establish real 68020 hardware support.
Evidence: next217-server-direct-provider-replay-20261027/profile-audit/REPORT.md.
