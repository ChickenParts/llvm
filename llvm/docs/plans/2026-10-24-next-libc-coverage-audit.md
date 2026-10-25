# Original libc coverage after the frozen runtime import

The pinned `libc-static-archive-manifest.txt` inventories **22 original groups
and 551 listed C/assembly entries**, before original duplicate/override
resolution. This is an input inventory, not runtime acceptance.
The current frozen runtime package maps **113 component members** to nine
groups (plus its separately generated version object):

| Group | Profile members / original units |
| --- | ---: |
| ansi | 2 / 42 |
| gen | 10 / 71 |
| stdio | 38 / 38 |
| next/gen | 11 / 35 |
| next/stdio | 1 / 1 |
| next/sys | 18 / 131 |
| next/ansi | 2 / 10 |
| mach | 17 / 17 |
| threads | 14 / 14 |

The other thirteen groups have no members in this package. Matching a group's
inventory count does not extend its measured runtime checks to every API or
establish complete OS coverage. The archive's checked-in preparation manifest
and original Makefile pins are the source/coverage contract for this profile.

## Historical checkpoints that must not inflate original-source coverage

Read-only audit found that several older component results are adapter-backed:

- The old 42-unit ANSI target compiles modified `localeconv.c` and
  `strftime.c` from `prepare-libc-ansi.rb` outputs.
- The old 71-unit gen target uses staged sources modified by
  `prepare-libc-gen.rb`, including `random.c`, and copied SDK headers.
- The old DES target modifies/stages `des_soft.c`.
- The old full 127-SFILES next/sys checkpoint compiles translated assembly.

Those historical outcomes remain evidence for those transformed profiles.
They are not byte-preserved original-group acceptance, must not be folded into
this runtime profile, and do not authorize restoring the removed adapters.
The primary issue83 worktree and its branch were read only and left untouched.

The independent six-unit inet checkpoint is different: its preserved guest
receipt hashes the original Makefile and all six direct C inputs and records
O0/O1 runtime checks. It is still outside the current frozen runtime profile.
NS used direct original paths and has runtime checks, but its preserved receipt
lacks a per-source hash list; do not claim the stronger byte-preserved receipt
contract without fresh verification.

## Next coherent source-group gate

A fresh, source-preserving ANSI bringup is a candidate next unit: exactly the
42 CFILES from the original Makefile, compiled from read-only original paths,
with per-input hashes, exact archive membership/order, then link-map and O0/O1
guest checks. It is **not** promotion of the old adapted ANSI archive. Adding
its bytes to a larger runtime requires the original ordering/override rules,
fresh genuine indr processing, and new runtime receipts rather than changing
the frozen profile's pins.

Canonical `original/CMakeLists.txt` currently exposes neither `next_libc_ansi`
nor `nextstep-original-libc-ansi`; the default-off Ninja graph confirms this.
The old configure text saying that a 42-unit archive remained buildable was
stale and has been corrected. A cached SDK import archive does not itself
define an ANSI source-build target.

The WindowServer compile boundary remains #167; these inventory findings do
not establish a missing libc provider as its immediate blocker. #217 remains
open for broader original coverage and maintained guest recipe re-execution.
