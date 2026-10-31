# NeXTSTEP setprivexec compatibility acceptance

Issue: [#278](https://github.com/ChickenParts/llvm/issues/278).

The default-off source-kernel overlay at `881d758b47d6` restores the
NeXTSTEP 3.1 `setprivexec` syscall, its task-security consumers, the
privileged task-lookup side effect, and the `suser` null-process guard. The
independent acceptance fixture is commit `c6345aa962a9` on
`work/issue278-privexec-acceptance-20261031`.

A fresh candidate kernel was built with the frozen `a6a0bac4c7c2` compiler,
using the separately pinned M68k builtins archive. Its SHA-256 is
`0cc5c9871729f91aa72383a0a77794b93544e97c1776cba8c6e7a610345a2a44`.
Enabled and default-off builds passed overlay integrity, target structure
layout, compiler dependency, task-lookup, and `suser` controls. Generator
outputs reused previous guest execution only after byte-identical generator
and input checks; no new generator guest execution is claimed.

The same independently built fixture and runner were exercised on retained
NeXT Mach 3.1 and the source-kernel candidate. Their SHA-256 values were
respectively `c688d8e28bcf7f8df83743f321dc2f9ab1e6375738f92057f6651d79a8669232`
and `7c35889bf6ba2c6adb679e4d35ec635bfb861e15c00b3be555adcfccb69ae576`.
The stopped candidate disk was exported read-only; the fixture was confirmed
root-owned with its setuid bit set, and its extracted bytes and installed
kernel matched their pinned inputs. The disk hash was unchanged by export.

Both runs returned `fixture=0`, reported lifecycle status 0, all eight
exception-port and held-task-port security cases status 0, all three task
lookup cases status 0, and the `NEXT_PRIVEXEC_ACCEPTANCE_PASS` marker. Their
fixture logs were byte-identical, SHA-256
`46a4e205679a63afcc9d3d6e737e9b9535c0157e9dd0ab65e31bd1d459416927`.
The lifecycle fixture covers signed prior values, nonzero arguments, fork,
vfork, and flag persistence across exec. It checks that a later child starts
clear after a prior child exits with the flag set, but does not independently
prove that the same process-table slot was reused. Host controls cover the
null-process `suser` edge; this guest fixture does not create that edge.

This is bounded syscall and security compatibility evidence. Desktop and
application acceptance are tracked separately under #98.
