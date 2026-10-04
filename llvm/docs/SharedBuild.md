# Shared metachicken compiler

Use `/mnt/build/llvm/metachicken-llvm` as `LLVM_IA16_ROOT` (or the equivalent
toolchain root in another project). Executables are in its `bin/` directory.
The source checkout is `/mnt/build/llvm/metachicken-source`.

All new LLVM worktrees, builds, logs, and experiments belong under
`/mnt/build/llvm/`. Use separate feature builds when testing changes that have
not yet been accepted into `metachicken`.

## Updating the shared compiler

Coordinate with other agents before changing this source checkout or building
in the shared directory. Preserve local changes. After a tested compiler change
is pushed to `github/metachicken`, update the clean shared source using rebase:

```sh
git -C /mnt/build/llvm/metachicken-source fetch github metachicken
git -C /mnt/build/llvm/metachicken-source rebase github/metachicken
ninja -C /mnt/build/llvm/metachicken-llvm -j8 clang llc lld llvm-ar llvm-mc llvm-objcopy llvm-objdump llvm-readobj llvm-nm llvm-as llvm-dis opt FileCheck
```

Ninja reuses existing objects. Do not delete the build directory or routinely
clear its CMake cache. Report the actual source revision and validation performed
when publishing an update. Consumers should avoid starting builds while the
shared compiler is being relinked.

The current configuration enables Clang and LLD, assertions, and the X86
(including IA16), ARM, AArch64, LoongArch, Mips, RISCV and experimental M68k
backends. This is not an all-target LLVM build; coordinate any target or project
additions rather than silently changing the shared configuration.

## Rooster compiler-rt builtins

The shared build also carries compiler-rt builtins for every Rooster bare-metal
clang target (i386, x86_64, aarch64, arm-none-eabi, loongarch64, mips, riscv64,
riscv32) at `lib/clang/<version>/lib/<triple>/libclang_rt.builtins.a`. Rooster
links them instead of libgcc and finds them by asking this clang with
`--rtlib=compiler-rt -print-libgcc-file-name`. The settings are
`clang/cmake/caches/RoosterBuiltins.cmake`, which also sets up IA-16 exactly as
`IA16Builtins.cmake` does. For a new build:

```sh
cmake -G Ninja -C /mnt/build/llvm/metachicken-source/clang/cmake/caches/RoosterBuiltins.cmake \
  -S /mnt/build/llvm/metachicken-source/llvm -B /path/to/llvm-build
ninja -C /path/to/llvm-build clang lld llvm-ar llvm-nm llvm-objcopy llvm-readelf builtins
```

A new Rooster clang target or ABI needs a matching entry in that profile.

## IA-16 compiler-rt builtins

The canonical shared build is configured with the maintained IA-16 builtins
profile. After updating its source worktree, build the archive incrementally:

```sh
ninja -C /mnt/build/llvm/metachicken-llvm builtins-ia16-none-elf
```

For another top-level build, enable the same profile during configuration:

```sh
cmake -C /mnt/build/llvm/metachicken-source/clang/cmake/caches/IA16Builtins.cmake \
  -S /mnt/build/llvm/metachicken-source/llvm \
  -B /path/to/llvm-build
```

This uses the normal `LLVM_BUILTIN_TARGETS` machinery. Its target depends on the
newly built Clang and archiver, compiles compiler-rt's complete IA-16 builtins
source list for the 8086 small-model near ABI, and places the archive in the
build's Clang resource directory at `lib/baremetal/libclang_rt.builtins-ia16.a`.
The build also provides the legacy `lib/libclang_rt.builtins-ia16.a` path as a
relative symlink for existing IA-16 runtime consumers.
The driver supports that archive for the same ABI and rejects other memory
models until matching archives are added.

Stage a compiler and IA-16 runtime together. Use
`install-clang-resource-headers` for the resource headers; `install-clang-headers`
installs Clang's C++ API headers instead:

```sh
DESTDIR=/mnt/build/llvm/stages/metachicken-ia16-new \
  ninja -C /mnt/build/llvm/metachicken-llvm install-clang install-lld \
    install-clang-resource-headers install-builtins-ia16-none-elf
```

The staged archive is under `DESTDIR/<configured-install-prefix>/lib/clang/<version>/lib/baremetal`;
the legacy `lib/libclang_rt.builtins-ia16.a` path is a relative symlink into
that resource directory. The Clang resource headers are installed under
`lib/clang/<version>/include`, alongside the archive.

For a consumer handoff, use the maintained packager. It installs the Clang,
LLD, LLVM inspection tools, Clang resource headers, and IA-16 builtins into a
fresh staging directory; relocates the configured install prefix; verifies
that `ia16intrin.h`, `stddef.h`, and `stdint.h` compile from that relocated
prefix with ambient include paths cleared; then writes hashes for the complete
installed tree and makes it read-only.

```sh
source_revision=$(git -C /mnt/build/llvm/metachicken-source rev-parse HEAD)
handoff_prefix="/mnt/build/llvm/stages/metachicken-ia16-${source_revision}/usr/local"
ruby /mnt/build/llvm/metachicken-source/llvm/utils/ia16/package-handoff.rb \
  /mnt/build/llvm/metachicken-llvm \
  /mnt/build/llvm/metachicken-source \
  "$handoff_prefix"
export LLVM_IA16_ROOT="$handoff_prefix"
```

The packager refuses an existing prefix, staging path, or published
`IA16-HANDOFF.json`; use a new prefix for every handoff. Do not point it at or
modify the existing f09242055584 handoff. Its manifest records the source
revision, compiler version, archive query, relocated resource-header probe,
file hashes, and symlink targets. This packaging step does not claim DOS guest
or application-runtime acceptance. The source checkout must have no tracked
changes or untracked files other than a root `.ninja_log`.

## M68k NeXTSTEP compiler-rt builtins

The `NeXTSTEPBuiltins.cmake` top-level profile composes with
`RoosterBuiltins.cmake`: it appends `m68k-next-nextstep` to the existing nine
builtins targets, yielding ten targets, and limits the NeXTSTEP CPU and ABI
flags to that target. When reconfiguring the existing shared build, preserve
the source and binary path spellings recorded in its CMake cache. The paths are compatibility
aliases for the canonical source and build directories; changing their
spelling causes needless command-hash and PCH invalidations.

```sh
cmake -G Ninja \
  -C /mnt/build/llvm/metachicken-source/clang/cmake/caches/RoosterBuiltins.cmake \
  -C /mnt/build/llvm/metachicken-source/clang/cmake/caches/NeXTSTEPBuiltins.cmake \
  -S /mnt/build/llvm-rebase-validation-source-20260920/llvm \
  -B /mnt/build/llvm-rebase-validation-build-20260920
ninja -C /mnt/build/llvm/metachicken-llvm clang lld clang-headers \
  builtins-m68k-next-nextstep
```

For a new build, use the canonical source and build paths instead. Query the
archive selected by the normal Clang driver with:

```sh
/mnt/build/llvm/metachicken-llvm/bin/clang \
  --target=m68k-next-nextstep --rtlib=compiler-rt \
  -print-libgcc-file-name
```

Stage the standard toolchain and target-runtime install targets with:

```sh
DESTDIR=/mnt/build/llvm/stages/metachicken-nextstep \
  ninja -C /mnt/build/llvm/metachicken-llvm install-clang install-lld \
    install-clang-resource-headers install-builtins-m68k-next-nextstep
```

The query resolves to `lib/clang/<version>/lib/m68k-next-nextstep/` under the
selected toolchain prefix; the archive filename is
`libclang_rt.builtins.a`.

## Existing paths

The build was relocated with its Ninja state and object files intact. Existing
CMake files still reference the historical validation-build and source paths;
compatibility symlinks keep those paths working without forcing a full rebuild.
Do not remove those aliases while the build still uses them. New consumers and
commands should use the canonical paths above.

Retired LLVM directories are grouped under `/mnt/build/llvm/legacy/` where safe
to relocate, with compatibility aliases retained for existing consumers and Git
worktree metadata. These historical trees are not the shared toolchain.
