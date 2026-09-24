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
(including IA16), ARM, and experimental M68k backends. This is not an all-target
LLVM build; coordinate any target or project additions rather than silently
changing the shared configuration.

## Existing paths

The build was relocated with its Ninja state and object files intact. Existing
CMake files still reference the historical validation-build and source paths;
compatibility symlinks keep those paths working without forcing a full rebuild.
Do not remove those aliases while the build still uses them. New consumers and
commands should use the canonical paths above.

Retired LLVM directories are grouped under `/mnt/build/llvm/legacy/` where safe
to relocate, with compatibility aliases retained for existing consumers and Git
worktree metadata. These historical trees are not the shared toolchain.
