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
