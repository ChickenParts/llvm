# IA16 size and ABI corrections (#321–#328)

Baseline: `8551790b3201`. Integration branch: `work/ia16-321-328`.

All original consumer sources remain unchanged. Sources and coordination live
in this repository; generated test/build output belongs under `/mnt/build/llvm/`.
The published compiler remains unchanged until the candidate passes its tests.

## Work allocation

* #321: Luna implementation agent, Clang interrupt builtin lowering and tests.
* #322: Luna implementation agent, calling conventions, driver and ABI tests.
* #328: Luna implementation agent, LLD SEGELF section identity and GC tests.
* #323–#327: coordinator investigation, then independent agent assignments as
  slots become available. These touch related X86 lowering and require explicit
  file ownership to avoid overlapping edits.

Agents share this feature checkout with disjoint file ownership. The coordinator
owns Git integration and private Ninja builds; agents never build or configure
the shared compiler. Each validated commit is pushed, and integration uses rebase.

## Acceptance

For each issue, reproduce the reported failure on the baseline, add a regression
that detects it, fix its cause, and verify the candidate plus adjacent regressions.
Measure code size for optimization reports without treating a guessed ideal byte
count as a semantic contract. Preserve real interrupt clobbers, segmented pointer
semantics, and C ABI guarantees.

* #321: local-frame input/output liveness; all five memory models; arbitrary
  interrupt register changes, segment restoration and observable output values.
* #322: register arguments, mixed widths, overflow arguments, varargs and near/far
  calls; explicit conventions and defaults remain coherent.
* #323: constant-size zeroing for stack/near/far data, odd sizes, volatility and
  correct segment/count widths.
* #324: boolean AND/OR and relational conditions, boolean returns and byte
  comparisons, preserving signedness and flags dependencies.
* #325: repeated far-member accesses with constant offsets; correct 16-bit offset
  wrap and huge-pointer carry semantics; volatile ordering and ES clobbers.
* #326: the supplied outliner reproducer emits valid instructions; an unsupported
  mode must be rejected or excluded safely rather than emit 64-bit calls.
* #327: dense lookup/jump tables use encodable 8086 addressing and correct data/code
  segments; disabling tables remains effective.
* #328: same-named unique sections and companions have exact identity for GC and
  relocation evaluation, including COMDAT and relocatable output cases.

After integration, update the shared compiler incrementally with maintained
Ninja targets. Run the IA16 compiler/linker regressions and maintained DOS runtime
acceptance before reporting publication. Record actual results in the completion
commits and issue comments without exposing local infrastructure details.

## Candidate acceptance (2026-11-21)

Implementation commits: #321 `eca5c02fd007`, #322 `fe55b94265fd`,
#323 `b5b80a2a542d` plus `390fbc37d070`, #324 `9c6ea08374b3`,
#325 `787ae4d391d5`, #326 `38c9ba12b7e5`, #327 `f11d073bd042`,
and #328 `36644c719815`. All were pushed individually. Original consumers
were not patched. Independent review found and corrected the jump-table
addressing and split-block OMF issues before acceptance.

Candidate regressions pass: 157 IA16 backend tests (including top-level tests),
74 Clang CodeGen/driver tests, 22 MC tests, 54 IA16/link-order/COMDAT linker
tests, and eight adjacent ordinary X86 tests. The private LLD site configuration
selects the candidate linker explicitly; an `ld.lld` lit parameter alone does
not override the normal LLD suite's tools directory.

Runtime qualification:

* `compact-intcall-runtime/run.rb`: 45 candidate configurations, with all five
  models at O0/O2/Oz for native 8086 and both 386 compatibility routes; the
  old-compiler control passes 15 configurations.
* `fastcc-runtime/run.rb`: all five models pass the WatCall default at Os and
  actual internal fastcc at Oz. Optimized IR confirms two dynamic fastcc calls.
* The same runner with `size-checks.c`, the issue's `ia16-dense-switch.c`, and
  `jump-dispatch.c` passes all five models at Oz/O2. Separate external callees
  ensure the latter exercises a real indirect jump, not just a value lookup.
* The same runner with `far-member-test.c` passes all five models at Oz/O2,
  covering fixed-segment offset wrap, huge boundary loads/stores, ES clobbers
  and dynamically allocated DOS memory. Integer-to-huge conversion requires a
  linear address; feeding it a packed `mkfp` integer invalidates that test.
* Final review added typed-GEP versus packed-integer carry cases. Typed AS3
  and compact/large AS0 GEPs wrap only the offset; explicit packed integer
  arithmetic retains its 32-bit carry. Generated narrowing/component offsets
  are recovered from MachinePointerInfo and reapplied at offset width, rather
  than folding arbitrary packed additions. The extended far fixture passes
  all five models at Oz/O2, including narrowed high-byte reads with both an
  underlying integer carry and an offset wrap. The original 45-byte member
  repro remains unchanged. Publication was stopped before this correction;
  the already completed shared build objects were retained.

Measured complete functions under the reported small-model Oz flags:

| Function | Baseline bytes | Candidate bytes |
| --- | ---: | ---: |
| generic local-frame key | 161 | 146 |
| escaping full register frame | 317 | 243 |
| AXBX-only interrupt | 30 | 22 |
| far-member set_error | 79 | 45 |
| is_ok, including call/return | 14 | 12 |
| byte answer_for | 51 | 46 |
| dense value switch, code + table | 89 | 25 + 16 |
| dense call-argument switch, code + table | 90 | 26 + 16 |

`-fno-jump-tables` restores the original 89/90-byte compare chains. Normal
ELF/OMF tables and custom16 MIR roundtrip pass; splitting basic blocks uses
compare chains because OMF cannot encode cross-section entry differences.
The machine outliner safely excludes 16-bit functions rather than emit
64-bit calls/returns. These are explicit behavior limits, not ISA claims
based solely on execution under a newer x86 emulator.

Shared publication remains a separate gate: integrate by rebase, rebuild the
canonical shared Ninja targets without changing configuration, verify all
target runtime queries and DOS SDK artifacts, and repeat acceptance against
the published tools. Candidate results alone do not claim publication.

## Shared-build qualification and COMMON selector follow-up

The shared tools and maintained `builtins` target were incrementally built at
`addde1699dfe`. The shared run passed 253 IA16 compiler/MC tests, 54 linker
tests and eight adjacent X86 tests, all 45 interrupt configurations, and the
five-model internal-fastcc, switch and far-pointer runtime suites. Nineteen
target runtime queries resolve to nonempty archives; all five DOS SDK models
retain their startup objects, libraries and linker scripts.

The unchanged general SDK acceptance then exposed a separate linker failure
in compact/large argv comparison. The weak `__argv!` auxiliary in legacy
`dos-argv.o` occupies an empty `.bss!` without a primary `.bss` section; the
actual common variable is allocated in synthetic `COMMON`. Resolving the
auxiliary's empty section produced selector zero instead of the variable's
data segment. Current objects can also associate the auxiliary with an empty
default `.bss` placeholder. This was not a Boolean-lowering defect.

The follow-up resolves only these named, nonlocal empty default-BSS auxiliaries
to the prevailing synthetic COMMON allocation. It preserves nonempty exact
primaries, ambiguous associations, local auxiliaries and absolute symbols.
Both MZ origins and explicit ELF segment metadata use the actual allocation;
both GC traversal paths retain only the referenced common symbol. The new
`ia16-mz-common-companion-origin.test` covers current and legacy objects,
relocated MZ layouts, fixed ELF selectors and selector-only GC with an unused
common negative control. The private linker passes all 58 IA16, link-order,
COMDAT and common-GC tests. The unchanged SDK native, full-LTO and ThinLTO
matrices pass all five models through both driver and direct linking. Final
shared publication remains pending at this checkpoint.

`llvm/utils/ia16/condition-runtime` retains the separate LLVM-owned diagnostic
and control used to isolate the argv comparison. Its optional branch patcher
is diagnostic only; patched objects are never acceptance evidence. Original
consumer sources and installed DOS libraries were not modified for this fix.
