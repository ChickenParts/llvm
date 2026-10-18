# Scoped implicit-function compatibility for original Mach C

Status: approved by Bryce on 2026-10-18; implementation and qualification follow
the plan below. Separate from #184/#186. Original NeXT files remain unchanged.

## Evidence and intended result

The kernel now compiles 247/250 C objects. Its remaining failures are an implicit
`int checksum_16()` call followed by a different-scope `u_short` declaration in
`sd.c`, an implicit call followed by a file-scope promotion-sensitive `st_rw`
definition in `st.c`, and an implicit `strcpy` call followed by a different-scope
`char *` declaration in `vfs_syscalls.c`.

Archived GNU C1.36 accepts isolated versions of all three in default mode and
emits native M68k assembly. This is measured with the archived ccplus-32 Mach-O
`cc1`, SHA256 `498cd83c165bdc7d6e72bb10e3019b315c252972c5a884b88f7d6a36881bbcdb`;
nearby source trees are explanatory references, not asserted binary provenance.
The C1.36 reference at `NeXTDimension/NDTools-4/gcc-1.36/c-decl.c:1119-1160`
places implicit declarations in the innermost block by default.

A second guest run preprocesses the independent probes first: direct cc1 input
must not contain comments. The initial extra-boundary attempt incorrectly passed
comments to cc1 and produced parser errors; those outcomes are superseded by
the preprocessed run, not interpreted as declaration-policy evidence.

The final ten probes, each run in default and traditional modes, record:

| Probe | Default | Traditional |
| --- | --- | --- |
| Compatible explicit declarations | accepts | accepts |
| Explicit conflicts in nested scopes | accepts | accepts |
| Explicit conflicts in the same scope | error | accepts |
| Implicit call, later prototype, second typed call | accepts | accepts |
| Implicit call, later static definition | accepts | accepts |
| Prior explicit prototype conflicts with definition | error | error |
| Same-block implicit call then incompatible explicit declaration | error | accepts |
| Each of the three kernel patterns | accepts | accepts |

The two-call assembly separately shows an integer argument before the visible
prototype and a string address after it. This is isolated ABI evidence, not full
kernel runtime acceptance. The outputs and 20 statuses are pinned in
`/mnt/build/llvm/kernel-closure-20261018/modes-qualification/CC1-PROBES-RESULT.json`.

## Recommended bounded option

Add default-off `-fgnu-implicit-function-redeclarations` for C/Objective-C, with
a negative form and PCH metadata. Reject the positive option in C++/Objective-C++.
Only call-created, non-builtin implicit function declarations qualify. When a
later external declaration is in another scope, let it establish its own typed
declaration chain without treating the earlier implicit declaration as a hard
type conflict. Do not retroactively change earlier calls, their implicit return
types, default promotions, or ABI. Later calls use their visible declaration.

Filter only eligible out-of-scope candidates before declaration merging, covering
both block linkage lookup and file-scope recovery of nonvisible local externs.
Preserve any visible explicit prior prototype, same-scope conflicts, builtin
rules, and linkage diagnostics. Keep static-after-implicit strict even though
the old compiler accepts it; also retain current checks between two explicit
declarations in different scopes. These narrower boundaries are deliberate and
sufficient for the observed kernel patterns. Do not enable traditional mode or
silence the ordinary implicit-declaration warning.

The extension can preserve historical ABI inconsistencies. Different return or
parameter widths are not proven equivalent merely by compiling, so runtime
acceptance remains a later gate. This option is independent of
`-fgnu-knr-calls`, which governs argument conversions at no-prototype call sites.

Alternatives: implementing broad traditional semantics would relax unrelated
contracts; editing the original declarations would violate the source-preserving
workflow and require separate authorization. A bounded opt-in mode fits this
qualification task while preserving ordinary compiler behavior.

## Required qualification after approval

Add default/positive/negative/last-option and C++ controls, PCH checks, explicit
prototype/same-scope/builtin/static-linkage rejection tests, and CodeGen tests
showing old and new call types remain distinct at O0/O1/O2. Test interaction with
the existing K&R mode. Compile the three unchanged kernel units and the complete
selected object graph; expose subsequent failures rather than patching sources.
Then refresh matching new-RELEASE generator provenance, integrate through rebasing,
and update/test the shared compiler. Final kernel link and boot remain separate
acceptance requirements.
