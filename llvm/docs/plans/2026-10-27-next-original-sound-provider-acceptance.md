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

## Source WindowServer direct-playback guest qualification

A disposable source-kernel guest exercised the deployed calibrated-color
WindowServer through the retained system `pft` client. The client used an
explicit local host and public server name, waited for successful name lookup,
and held its input context open. Its PostScript first invoked `playsound` with
an absent absolute pathname and then with an explicit stereo linear-16 sound
file. The client connected, the operator sequence returned, and the server
wrote the expected marker. The server's operator discards sound API return
codes, so this marker alone is not playback or error-status evidence.

The server, kernel, and PS.VM extracted from the stopped guest had these
SHA-256 values, respectively:

- `33d4682fced82a0803979437e7eb88df05d05ab64fb8466462599b596d43c9f8`
- `33f6a7ace6725d0ee194d130b59b721a164dd991062b0ab197e28d26cdc852d0`
- `540ef86075081365a5d589a51d5dd507796be6a42e1f1322b3904ddbcf48a586`

The server's saved link receipt and extraction map bind the sound library
archive SHA-256
`0a3e9529088c5fc82c18c547b66310fe5459e91808e3e6b31b74299bed186981`
to `utilsound.o`, `filesound.o`, `sounddriver.o`, `accesssound.o`, and
`performsound.o`. A fresh independent O0 build reproduced that archive hash.
The traced guest script and input sound bytes also matched their host payloads.

The repaired QEMU sound model was used with an explicit WAV backend. The
captured payload contained the entire expected 44,096-byte PCM sequence,
including stereo samples duplicated from 22.05 kHz to the backend's 44.1 kHz,
at byte offset 62,720. The WAV file SHA-256 was
`36d0433edf5d0cb8ab66840a7e2d1af6ab66eb0c3c7587a6ecbe14ed54532f03`.
QEMU did not finalize the RIFF size fields; the comparison reads the captured
PCM payload rather than treating the container as a finalized WAV file.

External M68k remote-protocol breakpoints recorded both pathnames at
`SNDPlaySoundfile` and matched readable guest instruction samples at every
traced entry/return location against the extracted server. An initial
`SNDStartPlaying` memory read returned `E14`; that retained failed sample is
excluded from code-identity evidence, and the subsequent sample at the same
address matched. For the valid request, `SNDStartPlaying`
received sound/tag `0x002ce000` and end callback `SNDFree`. The completion
handler and `SNDFree` received the same pointer. The original `SNDFree` path
called `vm_deallocate` for 22,076 bytes at that address, with a zero return;
the callback also returned zero. The separate source-linked C fixture checked
the missing-file error, explicit file read, start return, begin and end
callbacks, wait, and `SNDFree`, all with exit status zero. Its waveform also
matched in full. These are bounded direct-output results, not general sound
hardware or every failure-path qualification.

All fifteen sound-33 shipped DSP `.snd` inputs were independently checked
against the pinned manifest, copied into the disposable guest with its existing
files backed up, and verified there after the run. The tested stereo direct
output path does not execute those DSP programs; neither their execution nor
regeneration is claimed. Owned QEMU, debugger, and read-only disk exporter
processes were stopped.

Coordinator verification reran the evidence checker and independently opened
the stopped final image read-only. All fifteen installed DSP asset hashes
matched the archived sound-33 files, and the disk remained byte-identical.

Local evidence is under the `next265-windowserver-sound-20261031` experiment:
`RESULT.json`, `verify.rb`, `rsp5.log`, `resources5.json`, `sound5.wav`, and
the extracted guest payload and logs. Running `ruby verify.rb` checks the
identity, operator paths, guest code bytes, callback/deallocation data,
resource pins, and complete PCM sequence. The source-linked fixture and its
independent build are in `next265-sound-trace-20261031`.

The archived SDK control is separate: after a successful direct GET_STREAM
send and expected reply, a direct SDK NDMA probe returned `SEND_INVALID_PORT`,
and an SDK setup control did not return in a separate run. This diagnostic
does not prove the precise cause of the SDK setup stall; it does not negate
the observed source-built provider playback and must not be described as a
compiler defect without further isolation.

A later O0 Ninja test in the historical provider build regenerated its live
receipt using the current compiler while preserving the archive bytes. The
old server link receipt remains evidence of the originally pinned receipt,
not a claim that the present live receipt retains the old hash. Subsequent
consumer link plans must qualify and pin a coherent fresh cohort.
