# Original ANSI group and archive acceptance plan

Goal: expose the 42 byte-preserved original ANSI CFILES through maintained
default-off CMake/Ninja targets, then establish the historical archive ordering
with original tool evidence before integrating a runtime. The user approved
this stage after the O0/O1 compile milestone in #217.

## Design

Add `AnsiGroupTargets.cmake`, included by the canonical original overlay after
its common policies. `NEXT_ENABLE_ORIGINAL_LIBC_ANSI_GROUP` defaults off. A
source manifest pins the original ANSI Makefile, its 42 CFILES in original
order, private header and matching kernel `sys/time_stamp.h`. A Ruby checker
rejects modified/missing inputs and a different CFILES inventory. The option
must not reactivate any historical source adapter or old combined-libc target.

Use separate object libraries for the forty baseline files, `localeconv.c`
and `strftime.c`. All use the existing common/soft-float policy, direct original
include paths and no diagnostic demotion. Only localeconv gets its previously
qualified pointer-compatibility option and `-idirafter` matching-kernel path;
only strftime gets pointer compatibility plus the GNU static-redeclaration
option. Export the actual object paths in a generated JSON list for acceptance
and archive tooling. Aggregate target: `nextstep-original-libc-ansi-group`.
Provide a maintained Ruby test target for source-contract mutation controls.

Keep compilation and historical archive qualification separate. A CMake
source-list archive is not proof of the original `lorder | tsort` recipe.
Inspect the original nm/lorder/tsort implementation and existing guest receipts;
prefer original tools for oracle acceptance. Do not silently inherit old Ruby
symbol transformations, source rewrites, alias injection or combined-runtime
claims. If guest ordering cannot be completed, preserve a precise intermediate
receipt and an explicit remaining gate on #217.

## Tasks and verification

- [ ] Implement the source manifest, Ruby identity checker/mutation tests and
  default-off object-group module. Files belong under
  `llvm/utils/nextstep/original/`; add only its include to `CMakeLists.txt`.
- [ ] Verify missing/changed source, modified private/kernel header and changed
  CFILES order fail. Verify disabled configuration does not expose new source
  targets or require ANSI inputs. Build the explicit group using Ninja on the
  real original inputs and shared compiler at O0/O1.
- [ ] Root independently checks object count, source/SDK dependency hashes,
  target-scoped options, all eight private cache symbols, absence of source
  adapters/diagnostic demotion and identity with previously compiled objects.
- [ ] Audit original lorder/tsort ordering and qualify an archive through the
  historical recipe with preserved source/object/tool hashes. Keep original
  tool execution distinct from source-derived reimplementation evidence.
- [ ] Review spec compliance and implementation quality, fix blockers, commit
  and immediately push feature work, integrate using rebasing, and update #217
  and the coverage audit. This stage does not close #217 or establish full
  libc ownership, indirection/indexing, linking or runtime behavior by itself.

Implementation reuses an isolated existing feature checkout to avoid another
LLVM source/build tree. All artifacts remain under `/mnt/build/llvm/` and no
new LLVM compiler rebuild is needed. Guest runs, if needed, are headless and
owned; originals and frozen handoffs remain read-only. No paid-agent budget is
authorized for this batch.
