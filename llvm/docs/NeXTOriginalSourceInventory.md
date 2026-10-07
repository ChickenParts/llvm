# NeXT original-source inventory and build stages

This records the verified size of the external NeXT source tree and current
unmodified-source smoke targets; it does not claim the full system builds.
Original source and SDK files remain read-only inputs.

## Verified source inventory

The parent’s Ruby root walk (`inventory.json`) counted 20 components excluding
`.git`: 3,557 translation units, 163 Objective-C files, and 560 Makefiles.
These file counts do not indicate which targets build.

| Component | Translation units | Objective-C | Makefiles |
| --- | ---: | ---: | ---: |
| BTree-96 | 11 | 11 | 1 |
| appkit-105.2 | 131 | 120 | 2 |
| build_files-15.0.1 | 0 | 0 | 1 |
| cc-31.1 | 310 | 0 | 14 |
| ccplus-32 | 231 | 0 | 5 |
| cmds-42 | 1,363 | 1 | 360 |
| def-10.0.2 | 6 | 0 | 1 |
| files-46 | 1 | 0 | 26 |
| gnu-0.0.3 | 52 | 0 | 4 |
| libDL-32 | 20 | 16 | 1 |
| libNeXT-52.2 | 3 | 0 | 1 |
| libc-34.1 | 699 | 0 | 33 |
| libdb-25 | 23 | 0 | 2 |
| libm-11 | 40 | 0 | 3 |
| libs-14.0.1 | 317 | 0 | 32 |
| libsys-44.5 | 1 | 0 | 1 |
| netinfo-28 | 80 | 0 | 12 |
| objc-34 | 19 | 15 | 1 |
| relcontrol-9.7 | 1 | 0 | 1 |
| sgcmds-18 | 249 | 0 | 59 |

The three `libNeXT-52.2` translation units and one in `libsys-44.5` do not
represent a complete runtime; inventory counts do not establish buildability.

## Host tools and target evidence

QEMU, libslirp, and build tools run on the Linux host. Original NeXT programs
target `m68k-next-nextstep` and use the untouched NeXTSTEP 3.1 SDK.

The helper currently builds only original `echo` and `wc` sources from
`cmds-42` with the normal Clang driver, original SDK, and LLD. Both compile,
link, and pass the Mach-O format checker. Candidate binaries match the
separately generated parent-oracle binaries byte for byte (SHA-256):

| Target | SHA-256 |
| --- | --- |
| `echo` | `5a6e8c8efe4af9777e7d6fac3c92ce2f71218560ee316ef265bead03ceea8887` |
| `wc` | `cd520107f4561c0e4ff0400ac2e7d43df5fd0b9f1b0ab4419eea01e481872975` |

Candidate guest execution passes: echo prints the multiword arguments and
preserves its no-newline option; wc reports 2 lines, 3 words and 14 bytes for
the known fixture. All shell statuses are zero. Evidence is under
`/mnt/build/llvm/nextstep-bringup/guest-runs/original-source-candidate/`.
Shared-compiler builds are byte-identical and pass a repeated guest run;
`shared-source-acceptance.json` records the final shared evidence. Format
receipts include the SDK’s fixed-VM `/usr/shlib/libsys_s.B.shlib` reference
(minor version 55, header `0x05000000`). This does not establish full libc,
Objective-C, or framework runtime coverage.

## Maintained helper

Run from the LLVM checkout with the external source tree and SDK supplied:

```sh
ruby llvm/utils/nextstep/build-original.rb \
  --source-root /home/blanham/projects/NeXT/references/original-source/NeXTSrc \
  --sysroot /mnt/build/llvm/nextstep-bringup/sdk-nextstep31 \
  --toolchain /mnt/build/llvm/metachicken-llvm \
  --work-dir /mnt/build/llvm/nextstep-bringup/original
```

The default builds both utilities. Select with `--target echo`, `--target wc`,
or `--targets echo,wc`. `--generate-only` writes Ninja files without running
Ninja; `--manifest-only` refreshes hashes. The driver resolves SDK startup and
runtime inputs rather than using handwritten link arguments.

The work directory must resolve beneath `/mnt/build/llvm` without overlapping
the source root or sysroot, including through symlinks. The helper rejects
pre-existing symlinks at generated outputs and Ninja metadata. Outputs remain
in the work directory; shell and Ninja escaping support paths with spaces.
The receipt hashes both sources, 819 SDK inputs, Clang, LLD, helper, and format
checker, and records guest execution as `not checked`.

Twelve Ruby-only synthetic path-safety checks pass. They cover source/sysroot
overlap and symlink routes, generated-output and Ninja-metadata symlinks,
missing-input errors, safe paths with spaces, and work-root enforcement. They
validate helper path handling, not original software builds or execution.

## Staged acceptance

1. **Utilities:** `echo` and `wc` are the current compile/link/format targets;
   their candidate and shared guest behavior passes.
2. **Libc and Objective-C clients:** add original utilities and clients of
   `libc-34.1` and `objc-34`, each with an explicit acceptance case.
3. **Framework clients:** add `libNeXT-52.2` and `appkit-105.2` clients after
   the preceding stage has guest oracles.
4. **Kernel and ROM:** `NeXTMach` and `NeXTROM` are a separate milestone with
   their own build and validation criteria.

## Static libc component and recipe plan

This plan tracks the final `libc-34.1/libc/Makefile` STD `libc.a` recipe.
The current component archives and the separate `next/sys` assembly archives
are bounded acceptance targets; they do not yet make or validate that combined
archive. The [overlay README](../utils/nextstep/original/README.md) remains the
record of those existing targets and their fixtures. The archived source tree
and SDK remain read-only inputs.

The current overlay covers 171 CFILES entries in `ansi` (42), `gen` (71),
`stdio` (38), `next/gen` (14), `next/stdio` (1), `next/ansi` (1), and
`next/sys` (4). Its separate `next/sys` gate covers all 127 SFILES entries.
The remaining member groups from the exact `SUBDIR` list in
`libc-34.1/libc/Makefile` are:

| Makefile directory | CFILES entries not covered | SFILES entries not covered | Recipe-specific inputs |
| --- | ---: | ---: | --- |
| `libc/des` | 2 | 0 | Direct C recipe. |
| `libc/inet` | 6 | 0 | Direct C recipe. |
| `libc/net` | 19 | 0 | Preserve `-DRESDEBUG` and the original include path. |
| `libc/ns` | 2 | 0 | Direct C recipe. |
| `libc/compat-4.1` | 12 | 0 | Direct C recipe. |
| `libc/compat-sys5` | 14 | 0 | Direct C recipe. |
| `libc/gnu` | 27 | 0 | Preserve the archived GNU support source list and flags. |
| `libc/rpc` | 46 | 0 | Direct C recipe; validate exported RPC/XDR names against the SDK. |
| `libc/yp` | 12 | 0 | Direct C recipe. |
| `libc/netinfo` | 29 | 0 | 27 unique C members; two CFILES entries repeat generated sources. Requires RPCGEN and MIG outputs below. |
| `libc/mach` | 16 | 1 | Six C interfaces are copied from generated `usr.include` interfaces; also assembles `mach_traps.s`. |
| `libc/threads` | 12 | 2 | Copies four `next` machine-specific inputs and runs the `cthread_inline` transformation between compilation/preprocessing and assembly. |
| `libc/internat` | 18 | 0 | Direct C recipe. |
| `libc/next/gen` | 0 | 21 | Its 14 C entries are already covered; the assembly entries remain. |
| `libc/next/compat-4.1` | 0 | 1 | Assemble `reset.s`. |
| `libc/next/net` | 0 | 4 | Assemble `htonl.s`, `htons.s`, `ntohl.s`, and `ntohs.s`. |
| `libc/next/ansi` | 0 | 9 | Its `strtod.c` is covered; the assembly entries remain. |

Counts above are CFILES/SFILES entries in the archived Makefiles, not a count
of every `.c` file in the source tree. The exact ordered filenames and recipe
flags must come from each Makefile; an acceptance manifest must pin those
inputs and their hashes instead of treating directory enumeration as a build
recipe. `next/sys` is already separately assembled and archived, but the final
STD aggregate still needs to consume those members alongside the C component.

Several nearby recipes are intentionally outside the `libc.a` SUBDIR list:
`libcs/Makefile` builds a separate `libcs.a`; its `parsedate.y` is transformed
by Yacc and `parsedate.scr`. `libc/net/hosttable`, `libc/net/named`, and
`libc/net/redd` are standalone host lookup alternatives, and `libc/next-csu`
is a separate startup recipe. The aggregate specifically invokes
`libc/next/csu`, so these alternatives must not be silently substituted for
the listed components.

### Generated inputs and aggregate construction

The full build must stage generated outputs under its build directory and
record the archived generator inputs:

* `libc/netinfo/Makefile` uses `rpcgen` on
  `usr.include/netinfo/ni_prot.x`, `nibind_prot.x`, and `_lu_types.x`; it uses
  `mig` on `lookup.defs`. It also creates build-tree `_lu_types.x` and
  `lookup.defs` links, `_lu_types.h`, and `lookup.h`. `ni_prot_clnt.c` has an
  additional archived `sed` step that initializes generated statics. Preserve
  the exact CFILES order including its two repeated generated source entries,
  while checking unique archive member names.
* `libc/mach/Makefile` obtains `exc_u.c`, `mach_u.c`, `mach_host_u.c`,
  `exc_server.c`, `netname_u.c`, and `bootstrap_u.c` through the
  `usr.include` `interface` recipe. That include recipe generates MIG
  interfaces from the archived `.defs` inputs, and `mach` copies the
  interfaces into its object directory. Track the definitions, generated
  interface files, copied headers, and `mach_traps.s` as inputs.
* `libc/threads/Makefile` copies `next/spin.c`, `next/thread.c`,
  `next/lock.s`, and `next/null_csw.s`. Its C recipe compiles to assembly,
  applies `cthread_inline`, and assembles the result; its SFILES recipe
  preprocesses, applies the same transformation, then assembles. Track the
  helper and all copied machine sources, and preserve `-DMTHREAD` and the
  original include/assembly flags.
* The aggregate generates `libc_vers.c` with `vers_string` and copies the
  archived `libc/save/gnusoftfloat.o` into its temporary object directory.
  The top-level source recipe first unarchives every subdirectory's STD
  archive, then creates `libc.tmp` from `lorder *.o | tsort`, runs `ranlib -s`,
  applies `indr IND_LIST libc.tmp libc.a`, runs `ranlib -s` again, and moves
  the result to the parent directory. Leaf-name archive collisions such as
  `genlib`, `netlib`, `stdiolib`, and `ansilib` mean the manifest must retain
  the full source-directory-to-archive mapping.
* `IND_LIST` is generated from `ANSI_TEST.c`, the `libc/next/csu/crt0.o`
  startup object, and `libc.tmp` using the archived `nm`, partial-link, and
  sorted-symbol-difference recipe. NeXT `indr` then translates each listed
  symbol in the input archive and, unless `-n` is used, adds Mach-O indirect
  symbol objects. The final gate must verify that alias members precede the
  original members in `IND_LIST` order and that the original members retain
  their `libc.tmp` order; a plain `llvm-ar` archive of the CMake component
  libraries is not equivalent. The existing CSU check records that current `ld64.lld`
  does not accept the historical `ld -r` recipe, so do not claim complete
  `IND_LIST`/`indr` acceptance until a compatible partial-link path is
  validated.

### Mechanical acceptance sequence

1. Add recipe-pinned CMake archives and Ruby member checkers for the remaining
   direct-C groups. Preserve each Makefile's flags, source order, and include
   paths; stage only sources that need compatibility edits and fingerprint
   every staged input.
2. Add separate build-tree generators for NetInfo and Mach interfaces, then
   the threads source-copy/inline/assembly pipeline. Check generated outputs,
   source-to-member mapping, and required definitions before adding consumers.
3. Extend the existing assembly acceptance pattern to the remaining 38 SFILES
   in `next/gen`, `next/compat-4.1`, `next/net`, `next/ansi`, `mach`, and
   `threads`; keep each source's CPU, profile, relocation, and byte checks
   explicit.
4. Implement the full STD collection step with source-directory-aware archive
   inputs, `lorder`/`tsort`-equivalent ordering, `libc_vers.c`,
   `gnusoftfloat.o`, and the validated `IND_LIST`/`indr` transformation.
   Verify archive member order and aliases with `llvm-ar`/`llvm-nm` and compare
   a final link map against the expected original archive members.
5. Link a fixture that exercises symbols from multiple newly accepted groups
   against the resulting `libc.a`, explicit SDK import archive, startup
   objects, and compiler-rt. Run the format/provenance checks and the fixture
   in the pinned NeXTSTEP guest before marking the combined archive accepted.

The next small direct-C target should be `libc/inet`: its six ordered entries
are `inet_addr.c`, `inet_network.c`, `inet_netof.c`, `inet_ntoa.c`,
`inet_lnaof.c`, and `inet_makeaddr.c`. It has no generated inputs or assembly
members and gives a compact guest fixture useful address parsing, formatting,
and network/host-part coverage. Its archive should be checked against that
Makefile and its fixture's link map before moving to the larger networking and
RPC groups.
