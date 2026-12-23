# Shared metachicken compiler

Use `/mnt/build/llvm-chickenparts` as `LLVM_IA16_ROOT` (or the equivalent
toolchain root in another project). Executables are in its `bin/` directory.
The source checkout is this repository,
`/home/blanham/projects/llvm-scalar_storage_order`.
`/mnt/build/llvm-chickenparts` currently points to `/mnt/build/llvm/powerpc`,
the validated successor with PowerPC enabled. The previous build remains at
`/mnt/build/llvm/metachicken-llvm` for existing consumers. Keep both intact;
use the published alias for new consumer configurations.

Only reproducible build and test output belongs under `/mnt/build/llvm/`.
Sources live in this repository. Never place Git repositories, source worktrees,
unique patches or irreplaceable evidence under `/mnt/build`. Do not create
sibling source or recovery directories without explicit approval. Keep maintained
recovery instructions in the repository. Deleting or thinning the shared build
requires explicit permission for that specific action. Use separate feature
builds when testing changes not yet accepted into `metachicken`.

## Updating the shared compiler

Coordinate with other agents before changing this source checkout or building
in the shared directory. Preserve local changes. After a tested compiler change
is pushed to `github/metachicken`, update the clean shared source using rebase:

```sh
git fetch github metachicken
git rebase github/metachicken
ninja -C /mnt/build/llvm-chickenparts -j8 clang llc lld llvm-ar llvm-mc llvm-objcopy llvm-objdump llvm-readobj llvm-nm llvm-as llvm-dis opt FileCheck
```

Ninja reuses existing objects. Do not delete the build directory or routinely
clear its CMake cache. Report the actual source revision and validation performed
when publishing an update. Consumers should avoid starting builds while the
shared compiler is being relinked.

When reapplying a runtime cache profile, use the native CMake executable recorded
by `CMAKE_COMMAND:INTERNAL` in the existing `CMakeCache.txt`, as well as the
recorded source/build path spellings. A different CMake found through `PATH`
can change generated archive and dependency commands and invalidate otherwise
reusable build steps. Inspect Ninja's dry run before starting the rebuild.

Keep `-DCLANG_ENABLE_CIR=OFF` when configuring the shared compiler. Upstream
now enables ClangIR and its MLIR dependency by default; this toolchain's
existing build profile uses the LLVM IR frontend.

The current configuration enables Clang and LLD, assertions, and the X86
(including IA16), ARM, AArch64, LoongArch, Mips, RISCV, PowerPC, and experimental
M68k and VAX backends. `LLVM_EXPERIMENTAL_TARGETS_TO_BUILD` is `M68k;VAX`.
The shared build enables VAX builtins through a separate runtime
option. Coordinate additions to the backend and runtime lists before
reconfiguring the shared build.

## Linux host sanitizers

The canonical x86_64 Linux compiler supports host tests with
`-fsanitize=address,undefined` and standalone UBSan. Build and maintain the
host compiler-rt libraries alongside the existing target builtins by applying
`clang/cmake/caches/HostSanitizers.cmake` once to the shared cache. On a new
build, apply this after `RoosterBuiltins.cmake`.

```sh
/usr/bin/cmake -C clang/cmake/caches/HostSanitizers.cmake \
  -S llvm -B /mnt/build/llvm/powerpc
ninja -C /mnt/build/llvm/powerpc runtimes-x86_64-unknown-linux-gnu
```

The per-target compiler-rt output is under
`lib/clang/<version>/lib/x86_64-unknown-linux-gnu`. The ordinary `runtimes`
target and full Ninja build maintain those libraries, and
`install-runtimes-x86_64-unknown-linux-gnu` installs them into a staged toolchain.
Clang computes its resource directory relative to its executable; through
the shared symlink this normally reports the resolved `powerpc` build path.

## Native DOS32 SDK

The `i386-pc-msdos` runtime archive and public headers are installed as a
matched set in Clang's resource directory by the standalone DOS32 Ninja
project. Follow the [native C SDK install instructions](DOS32Parity.md#link-a-c-program-with-clang)
when refreshing those resources. Use a normal Clang driver link and test
formatted and binary stdio in the pinned DOS guest before publishing.

## Rooster compiler-rt builtins

The shared build also carries compiler-rt builtins for every Rooster bare-metal
clang target (i386, x86_64, aarch64, arm-none-eabi, loongarch64, mips, riscv64,
riscv32, powerpc-unknown-none-elf) at
`lib/clang/<version>/lib/<triple>/libclang_rt.builtins.a`. Rooster
links them instead of libgcc and finds them by asking this clang with
`--rtlib=compiler-rt -print-libgcc-file-name`. The settings are
`clang/cmake/caches/RoosterBuiltins.cmake`, which also sets up IA-16 exactly as
`IA16Builtins.cmake` does. For a new build:

```sh
cmake -G Ninja -C /home/blanham/projects/llvm-scalar_storage_order/clang/cmake/caches/RoosterBuiltins.cmake \
  -S /home/blanham/projects/llvm-scalar_storage_order/llvm -B /path/to/llvm-build
ninja -C /path/to/llvm-build clang lld llvm-ar llvm-nm llvm-objcopy llvm-readelf builtins
```

A new Rooster clang target or ABI needs a matching entry in that profile.

The shared build additionally enables the VAX integer and soft-IEEE archive. To reproduce
that configuration, pass `-DROOSTER_BUILD_VAX_BUILTINS=ON` before the
`-C` argument above. The other runtime targets remain enabled. Rebuild or
stage VAX alone with `builtins-vax-unknown-none-elf` and
`install-builtins-vax-unknown-none-elf`, respectively. Clang reports the
archive with `--target=vax-unknown-none-elf --rtlib=compiler-rt
-print-libgcc-file-name`. See [VAX builtins](VAXBuiltins.md) for the
supported helper set and SIMH acceptance.

## DOS sysroots are part of a complete restoration

Building LLVM and compiler-rt alone does not restore the DOS SDK. Restore the
maintained IA16 Newlib package too: startup objects, headers, libc, libm, linker
scripts and all five `libdos-*.a` variants are required by consumers.
Keep that source inside the current repository's `.worktrees/ia16-newlib`
directory; never keep its Git repository in `/mnt/build`.

```sh
ruby .worktrees/ia16-newlib/libgloss/ia16/tools/build-clang-sysroot.rb \
  --source-root "$PWD/.worktrees/ia16-newlib" \
  --tool-root /mnt/build/llvm-chickenparts \
  --builtins-root /mnt/build/llvm-chickenparts/lib/clang/24 \
  --build-root /mnt/build/llvm/dos-runtime \
  --install-prefix /mnt/build/llvm-chickenparts --jobs 24
```

The small-model DOS library is
`/mnt/build/llvm-chickenparts/ia16-pc-msdos/small/lib/libdos-s.a`.
Newlib revision `444bb56` adds the optional exit-provider hooks to all five
Clang DOS profiles. The standard startup still runs constructors and
finalizers, with registered exit procedures and stdio cleanup linked when
their providers are used. The `libgloss/ia16/tests/exit-hooks/run.rb` test
checks this behavior and the raw small-model MZ entry.
Source the generated `profile.sh` to use matching compiler and linker settings
for each model. Validate all five models through the maintained Newlib
`libgloss/ia16/tests/memory-models/run.rb` acceptance harness before claiming a
complete DOS runtime restoration. Rebuild these sysroots against a successor
compiler before switching the published compiler alias to that successor.

## IA-16 compiler-rt builtins

The canonical shared build is configured with the maintained IA-16 builtins
profile. After updating its source worktree, build the archive incrementally:

```sh
ninja -C /mnt/build/llvm-chickenparts builtins
```

For another top-level build, enable the same profile during configuration:

```sh
cmake -C /home/blanham/projects/llvm-scalar_storage_order/clang/cmake/caches/IA16Builtins.cmake \
  -S /home/blanham/projects/llvm-scalar_storage_order/llvm \
  -B /path/to/llvm-build
```

For an existing build adopting the expanded model matrix, reapply the cache
profile once with the same source/build path spellings already recorded in
its CMake cache. Ninja's automatic CMake regeneration does not reload initial
`-C` cache files. This adds the four new instances to existing Rooster/NeXT
entries; subsequent `builtins` and install targets maintain them normally.

This uses the normal `LLVM_BUILTIN_TARGETS` machinery. The aggregate `builtins`
and `install-builtins` targets maintain every configured target, including
five independent IA-16 8086 ABI builds. Each depends on the newly built Clang
and archiver. The model suffixes below name build instances; each compiles for
the real `ia16-none-elf` target triple with its matching memory-model flags.

| Model | Ninja build target | Clang resource archive directory |
| --- | --- | --- |
| small/default | `builtins-ia16-none-elf` | `lib/baremetal` |
| tiny | `builtins-ia16-none-elf-tiny` | `lib/baremetal/tiny` |
| medium | `builtins-ia16-none-elf-medium` | `lib/baremetal/medium` |
| compact | `builtins-ia16-none-elf-compact` | `lib/baremetal/compact` |
| large | `builtins-ia16-none-elf-large` | `lib/baremetal/large` |

Each directory contains `libclang_rt.builtins-ia16.a`. Prefix a build target
with `install-` to install only that model. The historical small build/install
targets and root archive remain compatible; only small creates the legacy
`lib/libclang_rt.builtins-ia16.a` relative symlink. IA-16 cache loading appends
missing model instances without removing Rooster, NeXTSTEP or other configured
targets, and keeps model flags local to their external compiler-rt builds.
Ordinary Clang links and `--print-libgcc-file-name` select the archive matching
`-mmemory-model`; omitting the option retains the root small archive.

Stage a compiler and IA-16 runtime together. Use
`install-clang-resource-headers` for the resource headers; `install-clang-headers`
installs Clang's C++ API headers instead:

```sh
DESTDIR=/mnt/build/llvm/stages/metachicken-ia16-new \
  ninja -C /mnt/build/llvm-chickenparts install-clang install-lld \
    install-clang-resource-headers install-builtins
```

The staged archive is under `DESTDIR/<configured-install-prefix>/lib/clang/<version>/lib/baremetal`;
the legacy `lib/libclang_rt.builtins-ia16.a` path is a relative symlink into
that resource directory. Model-specific subdirectories move with the same prefix.
The Clang resource headers are installed under
`lib/clang/<version>/include`, alongside the archive.

For a consumer handoff, use the maintained packager. It installs the Clang,
LLD, LLVM inspection tools, Clang resource headers, and IA-16 builtins into a
fresh staging directory; relocates the configured install prefix; verifies
that `ia16intrin.h`, `stddef.h`, and `stdint.h` compile from that relocated
prefix with ambient include paths cleared; then writes hashes for the complete
installed tree and makes it read-only.

```sh
source_revision=$(git -C /home/blanham/projects/llvm-scalar_storage_order rev-parse HEAD)
handoff_prefix="/mnt/build/llvm/stages/metachicken-ia16-${source_revision}/usr/local"
ruby /home/blanham/projects/llvm-scalar_storage_order/llvm/utils/ia16/package-handoff.rb \
  /mnt/build/llvm-chickenparts \
  /home/blanham/projects/llvm-scalar_storage_order \
  "$handoff_prefix"
export LLVM_IA16_ROOT="$handoff_prefix"
```

The packager refuses an existing prefix, staging path, or published
`IA16-HANDOFF.json`; use a new prefix for every handoff. Do not point it at or
modify the existing f09242055584 handoff. Its manifest records the source
revision, compiler version, every model archive query and code/data ABI,
relocated resource-header probe,
file hashes, and symlink targets. This packaging step does not claim DOS guest
or application-runtime acceptance. The source checkout must have no tracked
changes or untracked files other than a root `.ninja_log`.

## M68k NeXTSTEP compiler-rt builtins

The `NeXTSTEPBuiltins.cmake` top-level profile composes with
`RoosterBuiltins.cmake`: it appends `m68k-next-nextstep` to the existing fourteen
builtins targets (five IA-16 and nine Rooster), yielding fifteen targets, and limits the NeXTSTEP CPU and ABI
flags to that target. When reconfiguring the existing shared build, preserve
the source and binary path spellings recorded in its CMake cache. The paths are compatibility
aliases for the canonical source and build directories; changing their
spelling causes needless command-hash and PCH invalidations.

```sh
cmake -G Ninja \
  -C /home/blanham/projects/llvm-scalar_storage_order/clang/cmake/caches/RoosterBuiltins.cmake \
  -C /home/blanham/projects/llvm-scalar_storage_order/clang/cmake/caches/NeXTSTEPBuiltins.cmake \
  -S /home/blanham/projects/llvm-scalar_storage_order/llvm \
  -B /mnt/build/llvm/powerpc
ninja -C /mnt/build/llvm-chickenparts clang lld clang-headers \
  builtins-m68k-next-nextstep
```

For a new build, use the canonical source and build paths instead. Query the
archive selected by the normal Clang driver with:

```sh
/mnt/build/llvm-chickenparts/bin/clang \
  --target=m68k-next-nextstep --rtlib=compiler-rt \
  -print-libgcc-file-name
```

Stage the standard toolchain and target-runtime install targets with:

```sh
DESTDIR=/mnt/build/llvm/stages/metachicken-nextstep \
  ninja -C /mnt/build/llvm-chickenparts install-clang install-lld \
    install-clang-resource-headers install-builtins-m68k-next-nextstep
```

The query resolves to `lib/clang/<version>/lib/m68k-next-nextstep/` under the
selected toolchain prefix; the archive filename is
`libclang_rt.builtins.a`.

After a compiler target ABI change, verify that the runtime objects were
actually recompiled. Ninja in an existing runtime sub-build can retain objects
when the compiler executable changes at the same path. Refresh only that
target's generated objects through Ninja, keeping its configuration intact:

```sh
ninja -C /mnt/build/llvm-chickenparts/runtimes/builtins-m68k-next-nextstep-bins \
  -t clean clang_rt.builtins-m68k
ninja -C /mnt/build/llvm-chickenparts builtins-m68k-next-nextstep
```

The #268 shared-toolchain update used this scoped refresh and reproduced the
guest-qualified interoperability executable with the rebuilt archive.

## Existing paths

The build was relocated with its Ninja state and object files intact. Existing
CMake files still reference the historical validation-build and source paths;
compatibility symlinks keep those paths working without forcing a full rebuild.
Do not remove those aliases while the build still uses them. New consumers and
commands should use the canonical paths above.

Cold LLVM material is archived under `/mnt/e/archives/llvm/`. The retirement
bundles preserve the original relative paths and include SHA-256 sidecars.
See [the restoration and triage report](ToolchainRecovery-20261117.md) for
the historical inventory. To recover an entry from the old `crap` directory:

```sh
cd /mnt/e/archives/llvm
sha256sum -c llvm-crap-20261129.tar.zst.sha256
tar -I zstd -tf llvm-crap-20261129.tar.zst
tar --acls --xattrs -I zstd -xf llvm-crap-20261129.tar.zst \
  -C /path/to/existing/recovery-directory -- crap/path/to/entry
```

Use a recovery directory outside `/mnt/build` for source and Git data.
Build products can be extracted into their original build path when a replay
requires it.

## M68k Linux compiler-rt builtins

`M68kLinuxBuiltins.cmake` appends Linux soft-float 68000, 68010 and 68020
instances and a 68040 hard-float instance to the existing builtins list.
Reapply it to an existing canonical
fifteen-target build using the same source and build path spellings recorded
in its CMake cache. Reapplying an initial cache is necessary: Ninja's automatic
CMake regeneration does not reload it.

```sh
cmake -G Ninja \
  -C /home/blanham/projects/llvm-scalar_storage_order/clang/cmake/caches/RoosterBuiltins.cmake \
  -C /home/blanham/projects/llvm-scalar_storage_order/clang/cmake/caches/NeXTSTEPBuiltins.cmake \
  -C /home/blanham/projects/llvm-scalar_storage_order/clang/cmake/caches/M68kLinuxBuiltins.cmake \
  -S /home/blanham/projects/llvm-scalar_storage_order/llvm \
  -B /mnt/build/llvm/powerpc
ninja -C /mnt/build/llvm-chickenparts \
  builtins-m68k-unknown-linux-gnu builtins-m68k-unknown-linux-gnu-m68010 \
  builtins-m68k-unknown-linux-gnu-m68020 builtins-m68k-unknown-linux-gnu-hard-float
```

The archives install below `lib/clang/<version>/lib/m68k-unknown-linux-gnu/`
in `m68000`, `m68010`, `m68020`, and `hard-float` subdirectories. The compiler
driver selects the matching tier
for `--rtlib=compiler-rt`, without falling back across tiers.
Build and stage them with the corresponding `install-builtins-...` targets.
Use `--target=m68k-linux-gnu --rtlib=compiler-rt -print-libgcc-file-name`
with the intended `-mcpu` and `-msoft-float` or `-mhard-float` to inspect
driver selection. Code built for 68000 can read SR in user mode; that
instruction is privileged on 68010 and later, so the archives are not
interchangeable merely because the arithmetic ABI matches.
The hard archive and ABI require a 68040 or 68060 and a matching hard-float
libc, libm, and loader. Real 68040 systems must provide an unsupported-data
handler for denormal operands. The soft runtime uses the soft ABI and
nearest-even arithmetic. Keep its libc and loader separate from the hard ABI.
The compiler-rt instances build the freestanding builtins subset and do not
require hosted target headers. The runtime and guest qualifications do not
establish physical-hardware exception-trap or asynchronous signal behavior.
