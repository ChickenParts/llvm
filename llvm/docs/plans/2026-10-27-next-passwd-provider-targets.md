# Original passwd provider targets implementation plan

Goal: maintain the already guest-qualified 41-object passwd closure through
explicit default-off CMake/Ninja targets, without modifying original inputs.

Architecture: PasswdProviderTargets.cmake uses the existing external original
source project. A checked-in JSON manifest pins original/generated inputs and
O0/O1 object symbol sets. The Ruby checker validates inputs before configuration
and before each build; the existing output validator runs before any generated
metadata or compiler output is written. No archive or link claim is added.

- [ ] Extract pins, source selection and expected symbols from the accepted
  41-object O0/O1 diagnostic recipes. Separate original source, kernel, SDK,
  original Mach MIG outputs and qualified NetInfo generator outputs.
- [ ] Add check-libc-passwd-providers.rb: reject unsafe/duplicate manifest paths,
  input drift, unsupported optimization profiles, missing objects and symbol
  drift. Keep source validation independent of build outputs.
- [ ] Add PasswdProviderTargets.cmake and include it from CMakeLists.txt.
  Keep NEXT_ENABLE_ORIGINAL_LIBC_PASSWD_PROVIDERS default OFF. Require explicit
  kernel/Mach-MIG/NetInfo directories only when ON. Guard all object, depfile,
  assembly intermediate and JSON output paths before writing them. Reuse the
  proven GNU/static/qualifier and optional-register-prefix options only where
  the accepted recipes used them.
- [ ] Add Ruby mutation tests for changed original/generated input bytes,
  missing input, wrong symbol inventory and unsafe output symlink/hard-link
  paths. Use copied fixture inputs; never mutate original archives.
- [ ] Configure option-OFF and verify no provider target exists. Configure ON
  at O0/O1; build with Ninja and validate all 41 symbol sets at both levels.
  Verify output JSON symlink/hard-link rejection before CMake generation.
- [ ] Document supported options and targets, update #217, commit/push the
  tested module and integrate by rebase. Leave the shared compiler untouched:
  this adds external build support, not compiler behavior.
