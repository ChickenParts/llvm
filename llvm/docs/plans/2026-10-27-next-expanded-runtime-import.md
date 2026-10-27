# Expanded NeXT runtime import implementation plan

Goal: expose the accepted O0/O1 439-member runtime archives and matching CSU
through maintained CMake/Ninja import/check targets, preserving the legacy
110/299-member default and all original sources. This continues #217's
receipt-backed packaging design; it does not implement historical guest replay.

Architecture: extend the existing importer with a closed built-in profile
selection (`legacy`, `expanded-o0`, `expanded-o1`). CLI `--profile-name` and
CMake `NEXT_LIBC_RUNTIME_ARCHIVE_PROFILE` select the same checked-in profile.
Reject unknown selections; never accept an arbitrary external profile file.
Existing enable flag, targets, output filenames and legacy default stay valid.
Expanded profiles pin four guest binaries, including passwd; legacy retains
its original three. Preserve every input/output ownership and overlap check.

Ruby handles receipts, inventories and tests; CMake generates Ninja targets.
No source compilation or shared toolchain rebuild is needed.

- [x] Root prepares normalized, byte-preserving per-profile archive and guest
  evidence under /mnt/build/llvm/next217-expanded-import-20261027/. Copy each
  selected 241-object pool and shared original tools/scripts; copy derived
  archive/CSU/IND_LIST and diagnostics; retain the actual eight-status guest
  ledger. Pin receipt, input/artifact maps, version object and four binary
  identities. Do not synthesize guest output or rename symbols.
- [x] Add the two checked-in expanded JSON profiles, with counts 241 raw,
  198 indirections, 439 final, 677 raw index and 875 final index entries.
- [x] Extend libc-runtime-archive-import.rb, RuntimeArchiveImportTargets.cmake
  and their Ruby tests for the closed selector and profile-specific guest
  binary inventory. Write and observe failing tests before implementation.
  Test unknown selectors, preserved legacy behavior, fourth-binary omission,
  archive/receipt/profile mismatch and byte/inventory corruption.
- [x] Configure the real overlay separately for both expanded profiles and
  the retained legacy profile. Run the maintained import/check/test Ninja
  targets. Verify package hashes equal the accepted artifacts. Exercise a
  stale input and an output-overlap negative through real CMake/Ninja.
- [x] Update README with explicit supported inputs, selectors, Ninja commands
  and scope. Obtain separate specification and quality reviews; fix findings.
- [x] Commit and immediately push implementation, integrate metachicken by
  rebase, update #217 with actual validation. Leave broader libc, guest replay,
  shared runtime and complete OS acceptance open. Do not update shared LLVM
  for a packaging-only change.

## Validation checkpoint

Real CMake/Ninja import and check targets pass for legacy, expanded-o0 and
expanded-o1. Each final maintained test target passes 20 tests/88 assertions.
Package archive/CSU/IND_LIST hashes match their accepted profile; provenance
keeps fresh rebuild/full coverage/install/desktop flags false. Real unknown
selector, receipt/profile mismatch, output overlap and post-configure stale
input controls reject safely. Disabled import hides its consumer target while
retaining the synthetic test target. Legacy profile bytes are unchanged.
Separate specification and quality reviews approve with no findings.

Evidence: /mnt/build/llvm/next217-expanded-import-20261027/ACCEPTANCE.json
pins configure/build logs, exact command/exit receipts, normalization recipe
and validation harness. No guest or compiler rebuild was needed.

Implementation a988b3cf2687 is pushed on the feature branch and integrated by
rebase into metachicken; GitHub#217 records the configuration and validation.
This bounded import plan is complete. Historical recipe replay, broader libc
coverage and full OS/runtime acceptance remain open.
