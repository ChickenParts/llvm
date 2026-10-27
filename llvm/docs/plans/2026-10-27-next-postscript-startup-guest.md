# Original PostScript startup qualification

Goal: apply genuine original indr processing to fresh POSTSCRIPT startup objects
and qualify their bounded startup contract with the current O0/O1 static libc.
This continues the reviewed raw-CSU work; it does not resolve WindowServer's
separate prototype or original-source defects.

- [x] Root: build profile-specific raw pscrt0 through maintained Ninja targets,
  retain source/command/compiler hashes, and create a new owned headless child
  of the frozen accepted current-runtime guest. Preserve every prior artifact.
- [x] Root: transfer raw startup, each matching accepted IND_LIST and original
  indr; run original indr -n, persist explicit statuses, sync/stop/freeze and
  independently extract/verify inputs and transformed objects.
- [x] Terra 6.1 High: add an authored startup-hook fixture and explicit object
  targets. The fixture's real test-only _objcInit function counts invocations;
  ordinary startup must call it and POSTSCRIPT must skip it. Check startup
  arguments/globals without changing original consumer source or initialization.
  Expected-count objects support positive and crossed negative guest controls.
- [x] Root: review fixture specification then quality; link bounded startup,
  allocation, port-state and passwd programs with matching new CSU/runtime,
  plus hook positive/negative controls. Require no undefineds or retained shared
  loads. Execute in the owned source-kernel child and independently verify the
  stopped disk's statuses and exact executable/controller bytes.
- [x] Root: stop all owned guests/NBD processes, verify parent/compiler/source
  identities, commit/push results, integrate by rebase and update #217.

Artifacts: /mnt/build/llvm/next217-postscript-guest-20261027/.
The compiler remains 380159f0ce0e; accepted runtime/guest evidence comes from
next217-current-replay-20261027 and the current immutable import profiles.
Raw pscrt0 is rebuilt separately in the existing owned O0/O1 preparation builds.
Retained SDK bootstrap dependencies, separate libdb/compiler-rt, the three
previously approved source repairs and full-libc/WindowServer limits remain.
The authored hook fixture does not qualify an actual Objective-C runtime.

## Completed guest acceptance

Maintained Ninja targets rebuild profile-specific raw pscrt0 objects from the
unchanged original source. An owned headless child of the immutable accepted
current-runtime disk runs the source-built original indr with each matching
IND_LIST. Both commands and the controller exit zero. Stopped read-only disk
extraction confirms all six packet inputs are unchanged, stderr/stdout empty,
and each transformed CSU preserves header attributes, code/data/relocation bytes
and every symbol attribute. Exactly four external names gain the original
underscore prefix: environ, NXArgc, NXArgv and mach_init_routine.

| Runtime/CSU profile | Raw pscrt0 SHA-256 prefix | Genuine-indr output prefix |
| --- | --- | --- |
| O0 | 4e15c53f03d9 | 392b272756d1 |
| O1 | 5e4d29c9328a | 28c953e63550 |

The authored hook fixture is integrated as 97bc45f908d7 (agent 34c03557870a).
Independent Terra 6.1 High SPEC and QUALITY reviews approve. Its explicit
nextstep-original-csu-hook-fixtures target builds expected-zero and expected-one
objects; neither joins the default build. Root independently builds those
objects through Ninja. The test-only _objcInit function counts calls; main
checks count and authentic startup argc/argv/environment globals. Wrong count
returns one, argument/global mismatch returns two and success returns zero.

Native static links use each new transformed PostScript CSU with the maintained
current-o0/current-o1 runtime package and separate source-built libdb/compiler-rt.
Every linked executable has no undefineds or retained FVMLIB/dylib loads. The
same O0 hook-fixture objects exercise both runtime/CSU profiles; this does not
claim independently optimized O1 hook-fixture coverage. Existing startup,
allocation, port-state and profile-specific passwd objects are retained inputs.

Guest outcomes, verified from a stopped image with exact returned executable
and controller byte identities:

- Eight PostScript startup/allocation/port/passwd probes return zero.
- Four hook positives return zero: PostScript skips the hook, ordinary startup
  invokes it once, in each runtime profile.
- Four crossed controls return one: the same expected-count objects reject the
  opposite CSU behavior. Their intentional FAIL messages are negative controls.
- The overall controller returns zero and persists the exact sixteen-status
  ledger. Source-kernel identity matches the accepted kernel throughout.

The independent acceptance-harness and final receipt audits approve object/CSU
selections, input pins, symbol transformation, controller status capture,
returned executable hashes and exact ledger checks. All owned QEMU/NBD
processes are stopped according to the host-visible process list. Parent and
ancestor disk pins, original CSU source hashes and the shared compiler hash
remain unchanged. A clean pushed full fixture checkout was also thinned to the
requested sparse paths, reclaiming about 2.7 GB.

Evidence: /mnt/build/llvm/next217-postscript-guest-20261027/ACCEPTANCE.json pins
commands, input hashes, genuine-indr verification, link inputs, fixture build,
screenshots, stopped-image extraction and exact guest binaries/statuses. Its
embedded launch-manifest status is historical; top-level qualification records
the completed bounded result. Qualified transformed objects are under
results-indr/extracted/ps217/o{0,1}/pscrt0.o. Ordinary import profiles are unchanged.

This qualifies the measured PostScript startup/static-runtime subset, not an
installed startup package, real Objective-C runtime, complete libc, WindowServer
link/PS.VM/execution or desktop. The original server prototype/source contracts
and a coherent static server link plan remain separate gates.
