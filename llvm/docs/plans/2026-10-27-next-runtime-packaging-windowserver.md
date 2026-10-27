# Fresh runtime packaging and WindowServer return

Goal: expose the newly guest-qualified static runtime through maintained
packaging, then advance the original WindowServer consumer using the current
compiler. Bryce authorized this continuation and parallel Terra 6.1 High work.

The existing immutable importer is the implementation pattern: add two closed
selectors for the freshly accepted O0/O1 outputs without changing legacy or
expanded profiles. Normalize receipts and directory names while preserving
artifact bytes and the real eight-status guest ledger. Keep the original
recipe and full-build provenance separate from the frozen import operation.
Neither arbitrary profile substitution nor an unqualified installation is part
of this change. Acceptance remains the measured 241-object runtime subset.

Independent work assignments:

- [x] Packaging agent: add fresh immutable selectors/profiles, meaningful
  positive/negative tests and consumer documentation in an isolated sparse
  worktree. Validate real O0/O1 and legacy imports, default-off behavior,
  receipt mismatches and post-configure mutation through maintained Ninja
  targets. Preserve earlier frozen profiles byte-for-byte.
- [x] WindowServer agent: verify original/staged input hashes and retry the
  strict seven-object boundary with current shared Clang. Compare the existing
  GNU K&R mode separately, retaining genuine prototype and missing-argument
  diagnostics. Attempt linking only if honestly built unchanged objects exist;
  otherwise return exact blockers and historical-oracle evidence.
- [x] Audit agent: independently verify archive/CSU/probe evidence and enumerate
  actual missing historical libc membership/functionality, separately from
  intentional duplicates, variant objects and libdb/ObjC companions. Map the
  #217 acceptance checklist to measured evidence and remaining limits.
- [x] Startup agent: build the original POSTSCRIPT-specific raw CSU through
  a separate opt-in native target. Review ordinary-CSU independence, startup
  relocations and maintained Ninja checks. Genuine indr and guest execution
  remain later gates; ordinary crt0 is not a replacement for pscrt0.
- [x] Root: review specification compliance, then implementation quality;
  independently run maintained packaging acceptance. Coordinate any guest
  execution centrally using owned headless children and stopped-image checks.
- [x] Root: integrate reviewed commits by rebase, push each commit, record
  exact results and update #217/#167 as warranted.

All implementation/review agents use gpt-6.1-terra with high reasoning for this
batch. Agent artifacts and sparse worktrees live under /mnt/build/llvm/.
The shared compiler/source are read-only for this packaging and boundary work;
there is no compiler build requirement unless an actual compiler defect is
established. No new source repairs, adapters, shadow headers, invented aliases,
diagnostic suppression, guest windows or paid Patty usage are authorized.

Input acceptance: /mnt/build/llvm/next217-current-replay-20261027/ACCEPTANCE.json.
Earlier source contracts: #167 and
2026-10-24-windowserver-runtime-return.md. Full shared-runtime, installation,
WindowServer execution and desktop acceptance remain distinct gates.

## Packaging and boundary checkpoint

The current-o0/current-o1 importer change passed independent SPEC and QUALITY
reviews and independent fresh CMake/Ninja import/check/test runs. Each test
target passes 21 tests/91 assertions. Root verifies normalized startup objects,
raw/final archives, guest binaries/controller/ledger and version provenance
against the current replay, and verifies all three previous profile files
remain byte-identical. Agent validation also covers legacy, unknown selector,
receipt mismatch, overlap, post-configure mutation and disabled import.

Agent implementation 9d6ba0290ed7 is rebased as 772047dd04c1 onto the root plan.
Evidence: /mnt/build/llvm/next217-current-import-20261027/ACCEPTANCE.json and
/mnt/build/llvm/next217-current-import-root-acceptance-20261027/ACCEPTANCE.json.
This packages measured fresh outputs; it does not rebuild or install libc.

Current Clang reproduces seven strict WindowServer object failures/16 errors.
Existing K&R mode compiles six units but preserves the typed msg_send mismatch.
All 339 staged original-backed inputs match before/after compilation: 314 main
paths and 25 PS.VM copies. This broader check supersedes the earlier 326 count;
the staged sources were not changed. Commands/logs/hashes and source-oracle
evidence: /mnt/build/llvm/next217-windowserver-current-20261027/REPORT.md.

NXPrintPageMessage starts with msg_header_t, so the intended conversion preserves
the first-member address, but the original call violates the visible prototype
and requires a C diagnostic. Archived cc-31.1 source warns and converts; that
is source-oracle evidence, not historical compiler execution. Current K&R mode
intentionally leaves real prototypes strict. No new mode, diagnostic downgrade
or maintained server flag change is introduced. Missing cache arguments, wrong
matrix indirection, fixed/floating structure arguments and a consumed missing
return remain separate original-source contracts under #167.

The current server helper selects original pscrt0.o and fixed-VM libsys_s.a;
its -static flag does not establish a static libc closure. The original CSU
Makefile builds pscrt0 with POSTSCRIPT, omitting the Objective-C startup call,
and applies original indr processing. Before an honest static server link,
build/process that matching CSU and verify a new link plan using the fresh
libc plus separate libdb/compiler-rt, original package order/forced symbols
and aliases where applicable. Account for fixed-VM-only assumptions explicitly;
require actual symbol ownership, no undefineds and no shared-runtime loads.
No stale/adapted archive link or guest execution is claimed.

Independent coverage audit rehashes all 2546 replay evidence files and all eight
companion inputs. It identifies 549 distinct historical group/source rows:
240 selected, 303 without a selected basename, four intentionally omitted
symbol-free thread objects and two selections owned by another canonical
group. Generated version metadata adds the 241st archive member. These are
source declarations, not a count of missing APIs or a prerequisite to build
WindowServer. Inventory and report:
/mnt/build/llvm/next217-current-coverage-20261027/{inventory.json,REPORT.md}.

## Original PostScript startup prerequisite

The separate opt-in nextstep-original-libc-postscript-csu-relocatable target
builds pscrt0.raw.o with the original POSTSCRIPT preprocessing selection and
source-built init_shlibs.o. Its native raw pipeline does not translate assembly
or substitute for genuine indr. Independent SPEC and QUALITY reviews approve
after adding maintained Ninja checks for transitive default/ordinary target
isolation, the initializer file dependency and ordinary versus PostScript
Objective-C startup semantics. The ordinary CSU target remains unchanged.

Actual initializer deletion/rebuild triggers PostScript relinking, restores
identical initializer/PostScript bytes and leaves the ordinary baseline hash
unchanged. The PostScript raw object is 4e15c53f03d9; ordinary raw object is
32fee2748bc1 in the dedicated minimal configuration. Root independently builds
and checks the same bytes. This is raw-object acceptance only: no transformed
pscrt0, WindowServer link, PS.VM or guest qualification is claimed.

Agent commits through 5072d1add9d3 are rebased onto packaging as 3e7e82aaed6f,
c5d547c6a87f and a14c7e054060. Agent source/hash/rebuild evidence is under
/mnt/build/llvm/next217-postscript-csu-20261027/; root acceptance is under
/mnt/build/llvm/next217-postscript-csu-root-acceptance-20261027/.

Fresh combined integration configuration also passes the maintained PostScript
check, current-o0 package import/check and importer tests (21/91, no failures).
/mnt/build/llvm/next217-parallel-integrated-20261027/ACCEPTANCE.json pins logs,
combined artifacts and unchanged shared compiler. No guest was launched in this
batch. Next acceptance steps are genuine original indr processing and a bounded
startup guest check, followed by a source-faithful WindowServer link when its
separate source/prototype contracts are resolved.
