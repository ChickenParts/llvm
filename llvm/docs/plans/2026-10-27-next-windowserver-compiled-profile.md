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
