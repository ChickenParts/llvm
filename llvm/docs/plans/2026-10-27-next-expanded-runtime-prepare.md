# Fresh expanded runtime preparation plan

Goal: stage the selected 240 original libc members plus generated version
member from current maintained component builds. This is the prerequisite to
historical archive replay under #217, not frozen import or runtime acceptance.

Architecture: keep the legacy pinned 113-member/nine-archive preparation target
unchanged. Add default-off NEXT_ENABLE_ORIGINAL_LIBC_RUNTIME_EXPANDED_PREPARE
and nextstep-original-libc-runtime-expanded-prepare. A checked-in manifest pins
original source/Makefile identity and the selected historical member/provider
mapping; it does not pin old object hashes. CMake supplies current object
inventories, archive paths and version receipt through generated bindings.
Ruby verifies/extracts the selected inputs and atomically stages byte-identical
objects with a receipt of their actual hashes and supported O0/O1 profile.

The target requires the existing component build/check targets and all three
already approved repair profiles: ANSI atexit and provider strcmp via
NEXT_ENABLE_APPROVED_LIBC_SOURCE_REPAIRS, and strchr via
NEXT_ENABLE_APPROVED_STRCHR_CHAR_REPAIR. Select those providers explicitly;
do not accidentally stage startup's separate unmodified atexit object. Keep
libdb and Objective-C hash providers outside libc membership. Original sources,
headers and assembly remain unchanged; no additional repairs are authorized.

Files: ExpandedRuntimePrepareTargets.cmake, prepare-libc-runtime-expanded.rb,
test-libc-runtime-expanded-prepare.rb and
libc-runtime-expanded-prepare-manifest.json under llvm/utils/nextstep/original;
include the module after RuntimeArchiveVersionTargets.cmake and update README.

- [x] Build all 17 current component/check targets in fresh O0/O1 overlays;
  verify configuration compatibility and identify approved repair providers.
- [x] Finish independent member-to-target audit and create the maintained
  source/provider manifest for all 241 winners. Pin all 22 group Makefiles and
  generated source roots; record excluded providers and scope explicitly.
- [x] Implement helper, tests and default-off CMake target. Observe failing
  tests first. Reject missing/duplicate bindings, changed source/Makefile,
  absent or ambiguous object selectors, unsafe paths and foreign/overlapping
  output directories. Verify unchanged bytes and correct current receipts.
- [x] Run maintained preparation/test targets on both fresh real builds.
  Independently compare every staged member with its current inventory object
  or extracted archive member. Check changed-input and output-overlap rejection,
  default-off behavior and retained legacy target behavior.
- [x] Obtain separate specification and quality reviews, fix findings, commit
  and push every commit, integrate metachicken by rebase and update #217.

Investigation evidence: /mnt/build/llvm/next217-expanded-prepare-20261027/.
Both current configurations and all 350 Ninja component steps/profile pass.
The independent mapping audit finds no selected member without a maintained
compile producer. Existing generated MIG/NetInfo/version receipts remain
explicit bootstrap inputs. Future guest replay must requalify the resulting
fresh objects; prior frozen-profile acceptance does not automatically apply.

## Reviewed validation checkpoint

Both maintained O0/O1 preparation targets stage 241 current objects; independent
reads match every inventory/archive/version provider and every receipt hash.
New tests pass 21 runs/292 assertions and legacy preparation tests pass 9/139.
Actual provider-object and archive-member changes trigger Ninja restaging
without configure, with original build bytes restored afterward. Source-copy
tampering, foreign output, prefix overlap and missing repair options reject;
default-off retains only the synthetic test target.

Specification review found missing provider-file dependencies and unenforced
Makefile membership; both are fixed and regression-tested. Quality review found
a directory replacement visibility gap; Linux renameat2 now publishes with
RENAME_EXCHANGE (or initial RENAME_NOREPLACE). Actual failed-exchange probing
preserves the prior stage. Both final reviews approve with no open findings.
The Linux/Fiddle host requirement is documented.

/mnt/build/llvm/next217-expanded-prepare-20261027/ACCEPTANCE.json pins code,
commands/logs, independent audit, incremental/negative probes and source maps.
Current-object preparation is qualified; combined archive replay and fresh
guest/runtime acceptance remain pending. Implementation 41768d6ddbe0 is pushed\nand integrated into metachicken by rebase; GitHub #217 records this completed\npreparation checkpoint and its supported configuration.
