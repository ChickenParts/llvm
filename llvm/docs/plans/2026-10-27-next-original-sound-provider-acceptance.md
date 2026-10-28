# Original sound provider and remaining RLD gate

## Source and generation

Issue #265 now has a default-off native CMake/Ninja profile for all eight
original sound-33 C members and the original generated version member. Original
sources, headers, included driver/conversion C and SDK bytes remain unchanged.
The existing GNU K&R call mode is scoped to editsound.c; the existing cast-lvalue
mode is scoped to sounddriver.c. No conversion-warning demotion is used.

The original vers_string.csh ran in a headless source-kernel guest using
`vers_string -c ld` under cc-31.1/ld and `vers_string -l sound` under sound-33.
Both commands exited zero with empty generator stderr. The transferred script,
controller, working directories, recipes and extracted outputs were verified
and independently reviewed. Both owned guest/export processes were stopped.

Generation receipt:
`/mnt/build/llvm/next264-265-version-generation-20261027/GENERATION-ACCEPTANCE.json`.
Sound version source SHA256:
`6bc32ed9a96dacf80183c79b2944ef0becb7b82b3f148ebddd5e8e7c184e3b30`.
The receipt and its fixed local prerequisite package must remain available;
this is not a relocatable SDK handoff.

Initial native version objects were empty because the generated SGS_VERS is
static and unused. The final profile uses existing `-fkeep-static-consts` on
only that member. Both O0/O1 objects retain the local SGS_VERS symbol and exact
original-script identifier. A stamp mutation is rejected even after the object
hash in its sidecar is updated. Generated source is not patched.

## Independent parent acceptance

`nextstep-test-original-sound-providers` completed successfully at O0 and O1
through the parent overlay, with source/recipe/header checks, all 86 external
definition name/kind pairs, actual producing compiler/archive tools and argv,
dependencies, canonical archive/index identity and version input/stamp checks.
Mutation, explicit warning escalation, default-off, O2 rejection, output
symlink guard and missing-output recovery tests passed. The final producing
target was run again before consumption to refresh live qualification.

Parent builds and logs:
`/mnt/build/llvm/next265-parent-acceptance-20261027/`:
`o{0,1}/sound-providers/receipt.json`, `final-test-o{0,1}.log`,
`final-qualify-o{0,1}.log` and `default-configure.log`.
The default graph exposes no sound provider targets. Consumer flags and paths
are documented in `llvm/utils/nextstep/original/README.md`.

The fifteen shipped DSP .snd files are pinned and identified as shipped
assets. They are not regenerated or installed by this target. Compilation and
archive qualification do not establish playback, driver or cleanup behavior.

## Actual WindowServer link

The new replay preserves the previous eighteen server archives, original
forced roots and aliases, source-built runtime/PostScript startup, existing
bounded providers, raw libdb and compiler-rt, adding only the qualified O0
sound archive. The bounded provider cohort now contains 97 objects in fourteen
archives; this does not count the larger preserved server/runtime archives.

Partial linking succeeds. The original sound archive supplies utilsound.o,
filesound.o, sounddriver.o, accesssound.o and performsound.o, including
SNDPlaySoundfile and its actual driver/playback transitive link references.
Other archive members build successfully but are not selected by this replay.
No undefined suppression, duplicate ignoring, SDK fixed-VM sound imports,
stubs or new aliases are used.

The final static link still fails with exactly `_rld_load`, `_rld_lookup` and
`_rld_unload_all` (#264), down from four names at the previous provider baseline.
The existing combined-graph DWARF-unit warning remains outside qualification.
No final executable, desktop or guest sound playback is claimed.

Evidence:
`/mnt/build/llvm/next265-windowserver-replay-20261027/`:
`prepare.rb`, `INPUTS.json`, `build.ninja`, `server.partial.map`,
`partial.log`, `final.log`, `verify.rb` and `RESULT.json`.
Partial object SHA256:
`abf6f5696b4540567232fe0e623beff4ff4673f748a37fb3d1b3be08a4c1c791`.
Ninja's final target fails as expected; the verifier checks the exact failure
set and captured input/receipt identities rather than claiming execution.

## Remaining RLD work

Fifteen of sixteen original RLD source members compile with existing qualified
options, without int-conversion or incompatible-function-pointer demotions.
The remaining source uses `#ifdef 0`, which Clang rejects. The original shipped
CPP selects the false branch for an absent numeric name and the true branch
for `#ifndef 0`. Its malformed define/undef fixture exits 33 and is not an
overall passing preprocessing run. See the separate RLD compile report for
the complete historical/source distinction and hashes.

A narrowly scoped default-off conditional mode has been proposed for approval;
no compiler change is part of this batch. RLD still needs that decision, its
complete archive and actual load/lookup/call/unload guest qualification. Sound
still needs file/playback/failure/completion/cleanup acceptance with explicit
sound-device and DSP-resource capabilities. Issues #264/#265/#217/#98/#82
remain open for their respective later gates.
