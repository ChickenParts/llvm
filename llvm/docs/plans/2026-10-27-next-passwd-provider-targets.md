# Original passwd provider targets implementation plan

Goal: maintain the already guest-qualified 41-object passwd closure through
explicit default-off CMake/Ninja targets, without modifying original inputs.

Architecture: PasswdProviderTargets.cmake uses the existing external original
source project. A checked-in JSON manifest pins original/generated inputs and
O0/O1 object symbol sets. The Ruby checker validates inputs before configuration
and before each build; the existing output validator runs before any generated
metadata or compiler output is written. No archive or link claim is added.

- [x] Extract pins, source selection and expected symbols from the accepted
  41-object O0/O1 diagnostic recipes. Separate original source, kernel, SDK,
  original Mach MIG outputs and qualified NetInfo generator outputs.
- [x] Add check-libc-passwd-providers.rb: reject unsafe/duplicate manifest paths,
  input drift, unsupported optimization profiles, missing objects and symbol
  drift. Keep source validation independent of build outputs.
- [x] Add PasswdProviderTargets.cmake and include it from CMakeLists.txt.
  Keep NEXT_ENABLE_ORIGINAL_LIBC_PASSWD_PROVIDERS default OFF. Require explicit
  kernel/Mach-MIG/NetInfo directories only when ON. Guard all object, depfile,
  assembly intermediate and JSON output paths before writing them. Reuse the
  proven GNU/static/qualifier and optional-register-prefix options only where
  the accepted recipes used them.
- [x] Add Ruby mutation tests for changed original/generated input bytes,
  missing input, wrong symbol inventory and unsafe output symlink/hard-link
  paths. Use copied fixture inputs; never mutate original archives.
- [x] Configure option-OFF and verify no provider target exists. Configure ON
  at O0/O1; build with Ninja and validate all 41 symbol sets at both levels.
  Verify output JSON symlink/hard-link rejection before CMake generation.
- [x] Document supported options and targets, update #217, commit/push the
  tested module and integrate by rebase. Leave the shared compiler untouched:
  this adds external build support, not compiler behavior.

Validation checkpoint:

- Default-OFF configuration has no passwd provider target and needs no new
  kernel/Mach/NetInfo input options.
- Both O0 and O1 build all 41 provider objects with all 152 input pins, observed
  compiler dependencies and external symbol inventories verified.
- Each profile passes 12 Ruby tests / 45 assertions, including actual CMake
  rejection of symlink/hard-link objects.json and output-guards.json before
  generation. Changed source/generated-header, missing input, unpinned compiler
  dependency and incorrect expected symbol controls are rejected.
- Independent Luna xhigh review found the custom-Clang resource-directory flag
  omission. Both compiler commands now inherit NEXT_RUNTIME_RESOURCE_DIR_FLAG;
  the reviewer confirmed the fix. A real private NEXT_CLANG override build
  verifies the resource flag in all 41 commands and passes object validation.
- Actual maintained-target O0/O1 objects link into static passwd fixtures with
  no undefineds. Baseline and both candidates return zero in the pinned
  headless source-kernel guest, checking public root name/UID lookups. Extracted
  input bytes match, stderr is empty, the guest is stopped and the parent disk
  remains unchanged. Guest result tar SHA256:
  d2cfffe1ecd31fa1820642a676bb7c4aade4d4d2f1e2a857681105dae808c707.
- Evidence: /mnt/build/llvm/next217-passwd-20261026/maintained-o{0,1}-tests.log,
  maintained-override-build.log, maintained-programs.json, maintained-roots.json,
  results-maintained/validation.json and MAINTAINED-ACCEPTANCE.json.

Historical archive reconstruction and broader local/network service acceptance
remain separate work under #217. This module introduces no compiler changes,
source repairs, archive-order substitutions or shared-library imports.
