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
requires a separately justified compiler solution or an explicitly approved
alternative before the eight-member build can be claimed.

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
