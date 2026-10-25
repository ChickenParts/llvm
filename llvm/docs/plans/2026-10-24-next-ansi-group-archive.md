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

- [x] Implement the source manifest, Ruby identity checker/mutation tests and
  default-off object-group module. Files belong under
  `llvm/utils/nextstep/original/`; add only its include to `CMakeLists.txt`.
- [x] Verify missing/changed source, modified private/kernel header and changed
  CFILES order fail. Verify disabled configuration does not expose new source
  targets or require ANSI inputs. Build the explicit group using Ninja on the
  real original inputs and shared compiler at O0/O1.
- [x] Root independently checks object count, source/SDK dependency hashes,
  target-scoped options, all eight private cache symbols, absence of source
  adapters/diagnostic demotion and identity with previously compiled objects.
- [x] Audit original lorder/tsort ordering and qualify an archive through the
  historical recipe with preserved source/object/tool hashes. Keep original
  tool execution distinct from source-derived reimplementation evidence.
- [x] Review spec compliance and implementation quality, fix blockers, commit
  and immediately push feature work, integrate using rebasing, and update #217
  and the coverage audit. This stage does not close #217 or establish full
  libc ownership, indirection/indexing, linking or runtime behavior by itself.

Implementation reuses an isolated existing feature checkout to avoid another
LLVM source/build tree. All artifacts remain under `/mnt/build/llvm/` and no
new LLVM compiler rebuild is needed. Guest runs, if needed, are headless and
owned; originals and frozen handoffs remain read-only. No paid-agent budget is
authorized for this batch.

## Maintained source-group result

Luna implemented commit `6886cbdf30d3a7773b3366393066f0e3aad18ead`, pushed
on `work/next-ansi-source-group-20261024`. Separate spec and quality reviews
found no blockers. The source-contract mutation suite passes 6 tests / 19
assertions. Default-off configuration succeeds with no kernel root and exposes
none of the new group, identity or test targets.

The explicit O0/O1 group builds each produce 42 object paths in original
CFILES order. All 84 objects are byte-identical to the corresponding previous
shared-compiler compile-gate objects. Root separately verified the three object
targets' commands: no diagnostic demotion/injected headers, only localeconv's
kernel search, and only the two selected files' compatibility options. All 96
measured source/SDK/resource inputs per optimization still match their earlier
compile-gate hashes. Compiler code remains the tested shared `98f228e887b5`;
this batch adds overlay tools and requires no LLVM compiler rebuild.

Example supported configuration (repeat with optimization level 1 and another
build directory for O1):

```sh
overlay=/mnt/build/llvm/metachicken-source/llvm/utils/nextstep/original
cmake -S "$overlay" -B /mnt/build/llvm/next-ansi-o0 -G Ninja \
  -DCMAKE_TOOLCHAIN_FILE="$overlay/NeXTSTEPToolchain.cmake" \
  -DNEXT_SOURCE_ROOT=/home/blanham/projects/NeXT/references/original-source/NeXTSrc \
  -DNEXT_SYSROOT=/mnt/build/llvm/nextstep-bringup/sdk-nextstep31 \
  -DNEXT_TOOLCHAIN=/mnt/build/llvm/metachicken-llvm \
  -DNEXT_LIBC_MACH_KERNEL_ROOT=/home/blanham/projects/NeXT/references/original-source/NeXTMach/mk-108.1 \
  -DNEXT_ENABLE_ORIGINAL_LIBC_ANSI_GROUP=ON -DNEXT_OPTIMIZATION_LEVEL=0
ninja -C /mnt/build/llvm/next-ansi-o0 \
  nextstep-test-original-libc-ansi-group nextstep-original-libc-ansi-group
```

Actual paths are exported in `libc-ansi-group/objects.json`. These targets
produce objects; they do not silently replace the frozen runtime or create a
claimed historical archive using CMake's default source-list ordering.

## Original-tool guest archive result

One owned headless child of the stopped runtime-archive guest booted the pinned
source kernel (`81f49bb723a2a27f63a6d70111d877669c8b3dc0ff6611f64a81275d8e87ff26`).
It uses the prior qualified original nm/ar/ranlib/tsort binaries, the unchanged
original lorder script, retained NeXTSTEP 3.1 shell/text utilities and the same
84 object bytes as the maintained group. All 91 transferred input files were
extracted and independently hash-verified.

For each optimization, the original lorder script receives the exact original
CFILES-derived object list, then original `tsort` determines order and original
`ar cr` creates the raw archive, matching the group Makefile recipe. Both orders
differ from CMake source-list order. All 42 objects appear exactly once in each
raw archive, and every member's bytes match its compiled input. Guest shell
exit is 0 and all fourteen individual command statuses are 0.

The group Makefile does not itself run ranlib. A **separate supplemental** copy
was indexed using original `ranlib -s` in the guest. Root's maintained independent
BSD-index parser verifies all 45 sorted index entries, their member-header
offsets, exact member order and byte preservation; the index matches all 45
actual external definitions reported from the individual objects by LLVM nm.
Independent LLVM ar/nm inspection also succeeds.

| Profile | Raw original `ar cr` archive SHA-256 | Supplementally indexed SHA-256 |
| --- | --- | --- |
| O0 | `11c47186530b37f6f25ce493a879d3d8124748f00f43a44a87965664184cbb2c` | `0fcfb3a5a0717a17422be283a5f8bcb2b68d784eab81b04742e3b49dce7a99b9` |
| O1 | `7fe6d9ce4114eb2137534338547619c7af05f5f6441e7b2bf4565f02c72a5778` | `45e7f786257d28a970afb242d859a2e2a1c94504c269d42d6d65ab92c1c55155` |

Results were extracted through a read-only NBD export and the existing UFS
reader, avoiding a full raw-disk copy. The actual guest kernel, BIOS and base
disk hashes were checked. The guest is stopped, its owned process is gone,
and its parent overlay remains byte-identical. No source or guest code was
patched for this run.

Evidence root: `/mnt/build/llvm/next217-ansi-group-20261024/`.
`ACCEPTANCE.json` SHA-256:
`ebc5a980258d3dac3f863d20e36590a9e14e676907279973f9b0355a64a60199`.
It binds tool/input/object hashes, the launch, actual guest statuses, extraction,
orders, archive/index checks and per-file compile policies. `guest-extracted/`
contains the original result archives and logs; `verify-acceptance.rb` performs
the root checks. This supersedes the diagnostic source-list archive limitation
for this named ANSI group only.

## Remaining gate under #217

The frozen 113-member runtime is unchanged. Integrating all 42 ANSI members
requires its original group/override rules, provider closure, full-library
indirection/index processing, startup/global ownership and fresh O0/O1 program
execution. No allocation, locale/strftime API, Mach-port, WindowServer or desktop
runtime acceptance follows from archive-tool execution. A maintained archive
import/re-execution target is also separate from these source-object targets;
the accepted original-tool products remain explicit artifacts.

A read-only O0 raw-symbol inventory (`provider-inventory.json`) compares the
new group with the prior original raw runtime subset and its raw CSU/compiler-rt
inputs. The group defines 45 external symbols. `__atexit`, `_atexit` and `_raise`
overlap the existing subset, so the original object-name/group override rules
must select ownership before integration. After accounting for raw startup
(`errno`) and compiler-rt soft-float helpers, nine referenced names remain
outside that measured provider set:

```text
_NXGetDefaultValue _NXRegisterDefaults _access _atoi _getrusage
_memcpy _open _remove _strcmp
```

This is a provider inventory, not a failed combined link or proof these
providers are absent from every original library. Trace them to their original
source groups and evaluate transitive dependencies before replacing the accepted
runtime; do not manufacture aliases, globals or stubs to close the list.

The reviewed source-group and acceptance commits were integrated through a
root-owned branch using rebasing and pushed to `metachicken` at `02f27724b824`.
#217 now records the supported targets, archive acceptance and next provider
gate. The guest launch retains prior bootstrap compiler/package metadata;
the new source-group compilation is independently pinned by its object hashes,
compile-gate receipts and the tested shared compiler `98f228e887b5`.
