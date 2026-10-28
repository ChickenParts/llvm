# sound-33 original native compile probe (issue #265)

This is an investigation record, not a sound provider or a passing archive,
link, or runtime qualification. At integration commit `f0d52d521859` the
original eight `CFILES` were compiled directly, without staging or editing
source, headers, or assembly. No PROF object or compatibility header was used.
Artifacts, full compiler argv and exit statuses, depfiles and diagnostics are
in `/mnt/build/llvm/next265-sound-20261027/probe/`; rerun the initial eight
commands with `ruby /mnt/build/llvm/next265-sound-20261027/probe/run.rb`.
That script reports individual statuses and itself exits successfully even
when members fail, so inspect `results.json`. The subsequent driver-only probe
adds `-fgnu-lvalue-casts` to the `sounddriver` argv from that JSON and writes
`sounddriver-gnu.log`. It replaces the initial driver output object.

The compiler was `/mnt/build/llvm/metachicken-llvm/bin/clang`, SHA-256
`287ea7c0af5d6798dd7fff82b3786b294f2e272e651ed2a00c6df82357cc0622`.
It reports clang 24.0.0git source revision
`b9f30b61ae196e66ccaa4a6a127e8fa83f056219`. The m68k target, O1, gnu89,
non-profile flags and original libc, compiler and kernel include roots follow
the existing native streams profile. The SDK supplies some headers, as the
recorded depfiles show; it supplies no linked binary imports in this probe.
These flags and header choices are probe conditions, not a complete pinned
build contract.

| Member | Initial result | Detail |
| --- | --- | --- |
| sounderror, utilsound, filesound | compile | Original source, non-profile |
| editsound | fails | Pointer and integer-to-pointer conversion diagnostics |
| sounddriver | fails | Included original `snddriver_client.c` uses cast assignments at lines 1627 and 2519 |
| accesssound, convertsound, performsound | compile | Original source, non-profile |

The existing `-fgnu-lvalue-casts` option makes the original `sounddriver.c`
compile; it does not edit the included client. In `editsound.c`, the K&R
helpers `vmalloc(char **)`, `vmcopy(char **, char *)`, and `vmfree(char *)`
are passed sound structure pointer types and integer addresses. Examples are
lines 111, 124, 154, and 185. The current pointer-target qualifier mode does
not cover these conversions. No broad diagnostic demotion was used. This
was subsequently investigated below using the existing GNU K&R call mode.

The actual initial `utilsound.o` has undefined `SNDReadSoundfile`,
`SNDSetCompressionOptions`, `SNDStartPlaying`, `strlen`, `task_self_`,
`vm_allocate`, and `vm_deallocate`. The driver compiled with the existing
cast mode references Mach message and port operations, allocation, and
`thread_reply`. `performsound.o` additionally references sound driver,
cthread, VM, timestamp and soft-float routines. These are object-level
observations, not evidence of actual archive extraction or a final link.
Playback, device support, cleanup and DSP resources remain runtime gates.

The recipe is `NeXTDSP/sound-33/Makefile`, SHA-256
`40c9c353df4a0c88ac1dcc7384dfc131eda6da853d50918ae7dad24d7b2b41fd`.
It requires a genuine `vers_string -l sound` generated `sound_vers.c` in
addition to the eight objects. No version output was generated in this probe.
The recipe treats the shipped `.snd` files as source and installs them under
`/usr/lib/sound`; it does not establish that these binaries were regenerated
here. For example, shipped `booter.snd` has SHA-256
`262d89f491abfa86ed50ee497a21f93075ba3180a0d496690e909b1c275e4ee0`.
No assets were regenerated, installed, or tested.

## Follow-up: old-style call mode

A direct `editsound.c` recompile with
`-fgnu-prototype-pointer-conversion` alone still reports the same ten
object-pointer and four integer-to-pointer errors. The three affected helpers
are K&R definitions, not actual prototypes, and this mode intentionally does
not cover their calls. The compiler's separately available
`-fgnu-knr-calls` mode alone compiles the untouched file successfully at O1;
adding the prototype mode as well also succeeds. The prototype mode is not
needed for this member. `editsound-prototype.log`, `editsound-knr-only.log`,
and `editsound-knr.log` in the probe directory record the respective
experiments. Each uses the initial `editsound` argv in `results.json`, with
only the described flag or flags inserted. The mode retains the compiler's
non-prototype call warnings, rather than demoting the conversion diagnostic
classes. It changes how all old-style calls in this translation unit are
compiled, so the candidate must be scoped and reviewed at that boundary.

All four original integer cases pass the first argument to the old-style
`vmfree(p, size)`, whose `p` is declared `char *` and which passes it as
`pointer_t` to `vm_deallocate`:

| Source line | Integer value | Evidence for address intent |
| --- | --- | --- |
| 124 | `extraPtr` | Calculated from `(int)s` plus data offsets and rounded to a page; `extraBytes` is its remaining tail length. |
| 185 | `s1->dataLocation` | Indirect block is copied from `(char *)s1->dataLocation`, freed, then replaced with `(int)newBlock`. |
| 212 | `s1->dataLocation` | Same copy, free, and replacement sequence in `insertIndirect`. |
| 251 | `s1->dataLocation` | The indirect block initialized by casting this field to `SNDSoundStruct **` is freed when emptied. |

`soundstruct.h` declares `dataLocation` as `int`, documented as an offset or
pointer; its SHA-256 is
`4b37ece855f42ed66cca49ad4641a4a7257fdef23c93df3d785b76e7ef62d869`.
The original `editsound.c` SHA-256 is
`dcb2facb0b9fb3a83c2428451b34ad4eba842611648c753c958ebff978b66205`.
These observations explain the values, but do not establish that their
lifetime, alignment, or freeing behavior is correct.

Archived `NeXTSrc/cc-31.1/cc/c-typeck.c` `build_function_call` and
`actualparameterlist` (around lines 990 and 1027–1114) apply default argument
promotions when no prototype types are available; prototype arguments instead
use `convert_for_assignment`. Its integer-to-pointer warning and conversion at
lines 3139–3145 therefore describes the *prototype* path, not these old-style
calls. This is historical source evidence rather than a historical compiler
binary run. At O0, the new compiler's `editsound-knr.ll` has a 32-bit pointer
layout and four `i32` calls to `vmfree`, whose definition takes `ptr`; its
`editsound-knr.s` shows 32-bit argument stack slots and the callee reading the
first at `8(%a6)`. Exact IR and assembly producer argv are recorded in
`editsound-knr-ir-argv.json` and `editsound-knr-asm-argv.json`, alongside their
logs. This is bounded ABI evidence, not proof of optimized behavior or runtime
correctness.

The smallest candidate is to use the already existing opt-in
`-fgnu-knr-calls` only for `editsound.c`, with normal warning behavior, and
`-fgnu-lvalue-casts` only for `sounddriver.c`. No new compiler mode or source
repair is needed to reach compilation in this probe. A maintained profile must
still pin and validate the exact compiler, arguments and dependencies, check
optimized outputs, generate authentic version input, and verify the archive
and actual extracted server link. Runtime sound playback, allocation and
cleanup must be tested separately. No mode was added, source patched, archive
built, or runtime test performed by this investigation.

## Maintained provider qualification

`SoundProviderTargets.cmake` is default-off and builds the eight original C
members at O0 or O1 with the K&R and lvalue-cast modes restricted to the two
files above. With a separately supplied, SHA-pinned guest-generation acceptance
receipt and generated C source, it adds `sound_vers.o` and checks a canonical
nine-member archive and index. The version member alone uses\n`-fkeep-static-consts`; its local `SGS_VERS` and exact generated stamp are\nverified in the object. The maintained manifest pins original source,
recipe, consumed headers, included C files and shipped DSP images. The receipt
records the shipped `.snd` asset hashes separately: they were not regenerated
or installed by this profile. The original `vers_string -l sound` output and
its guest evidence are required for the full archive, not for the object-only
investigation. These gates establish compile/archive evidence only. They do
not establish server link extraction, sound playback, device capability,
allocation/cleanup correctness, or DSP regeneration.
