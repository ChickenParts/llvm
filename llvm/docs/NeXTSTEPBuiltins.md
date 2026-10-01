# M68k NeXTSTEP compiler-rt builtins (LLVM issue #80)

Maintained build support for the generic compiler-rt builtin archive targeting
original M68k NeXTSTEP (`m68k-next-nextstep`). The archive is built from current
compiler-rt source with the established machinery. It does not depend on the
hosted SDK or archival sources.

## Policy

- CPU: explicit 68020-class baseline (`-mcpu=M68020`), common to the 68030/68040
  NeXT hardware, so the archive's supported instruction baseline is explicit.
- Scalar alignment: original GNU style (`-mno-align-int`, the M68k default:
  32-bit scalars aligned to 16 bits).
- Floating point: software helper calls (`-msoft-float`, no 68881/68882).
- Freestanding, no PIC, no unwind tables.
- These flags configure the archive build. They do not change the CPU or ABI
  options used to compile a consumer program.

## Compatibility fix (root cause, not suppression)

`m68k-next-nextstep` defines `__MACH__` (with underscore
`__USER_LABEL_PREFIX__`) but not `__APPLE__`, so
`compiler-rt/lib/builtins/int_lib.h` hit `#error Unsupported target` for every
generic source (`adddf3`, `addsf3`, `absv*`, ...). `int_lib.h` now treats
`__MACH__` like `__APPLE__`: Darwin-style `alias = target` assembly with the
label prefix, keeping all exported equality/ordering aliases (including
`__nedf2`). No fake `__APPLE__` define, no alias disabling. This uses the same
directives the M68k Mach-O MC layer (`M68kMachOMCAsmInfo : MCAsmInfoDarwin`)
already supports. Generic-target behavior is unchanged: the `__ELF__` branch is
first and untouched, and the `__APPLE__` cases are a subset of `__MACH__`.

`detect_target_arch()` in `compiler-rt/cmake/Modules/CompilerRTUtils.cmake`
now probes `__m68k__` → `m68k` (previously missing despite `m68k` being in the
supported-arch and source lists). In `compiler-rt/cmake/base-config-ix.cmake`,
`test_targets()` tests the native `__m68k__` define when enumerating
architectures with `COMPILER_RT_DEFAULT_TARGET_ONLY` disabled. With
`COMPILER_RT_DEFAULT_TARGET_ONLY` enabled, it continues through the existing
`add_default_target_arch()` path.

The profile caches carry the NeXTSTEP-specific archive flags on the
`m68k-next-nextstep` target only. Other M68k targets retain their own CPU, ABI,
floating-point, PIC, and unwind settings.

## Profiles and targets

The top-level LLVM build is the recommended route. It enables the M68k backend
and registers the NeXTSTEP triple as a compiler-rt builtins target:

```sh
cmake -G Ninja -C clang/cmake/caches/RoosterBuiltins.cmake \
  -C clang/cmake/caches/NeXTSTEPBuiltins.cmake -S llvm -B <build>
ninja -C <build> builtins-m68k-next-nextstep
DESTDIR=<stage-root> ninja -C <build> install-builtins-m68k-next-nextstep
```

For a standalone compiler-rt build, provide a Clang that supports the target
and LLVM archive tools. Set the install prefix to that Clang's resource
directory so the staged archive follows the same per-target layout. The
standalone profile defaults to `CMAKE_BUILD_TYPE=Release` and can be overridden
with an explicit CMake cache value.

```sh
CLANG=/path/to/clang
LLVM_AR=/path/to/llvm-ar
LLVM_RANLIB=/path/to/llvm-ranlib
RESOURCE_DIR="$("$CLANG" --target=m68k-next-nextstep -print-resource-dir)"
STAGE_ROOT=/path/to/stage

cmake -G Ninja \
  -DCMAKE_C_COMPILER="$CLANG" \
  -DCMAKE_ASM_COMPILER="$CLANG" \
  -DCMAKE_AR="$LLVM_AR" \
  -DCMAKE_RANLIB="$LLVM_RANLIB" \
  -DCMAKE_INSTALL_PREFIX="$RESOURCE_DIR" \
  -C compiler-rt/cmake/caches/NeXTSTEPBuiltins.cmake \
  -S compiler-rt/lib/builtins -B <build>
ninja -C <build> builtins
DESTDIR="$STAGE_ROOT" ninja -C <build> install-builtins

# Inspect the path selected by Clang in the staged resource directory.
"$CLANG" --resource-dir="$STAGE_ROOT$RESOURCE_DIR" \
  --target=m68k-next-nextstep --rtlib=compiler-rt \
  -print-libgcc-file-name
```

The standalone cache supplies the target triple and archive flags. The
explicit compiler and tool paths ensure CMake uses the cross-capable toolchain.

## Archive filename / location

- Filename with `LLVM_ENABLE_PER_TARGET_RUNTIME_DIR=ON`:
  `libclang_rt.builtins.a` (the triple directory carries the target identity).
- Top-level install location: the Clang resource directory's
  `lib/m68k-next-nextstep/libclang_rt.builtins.a`, for example
  `<prefix>/lib/clang/<version>/lib/m68k-next-nextstep/libclang_rt.builtins.a`.
- Standalone install location: `lib/m68k-next-nextstep/libclang_rt.builtins.a`
  under `CMAKE_INSTALL_PREFIX`. With the command above, this is under
  `RESOURCE_DIR`; `DESTDIR` adds the staging root before that prefix.

## Validation status

Standalone Release configuration completed 123 Ninja build steps, including
the archive link. The archive contains 122 Mach-O32 objects; every member
header was checked and none is ELF. The top-level MinSizeRel profile built and
staged the archive, and the staged install worked after relocation. Both
normal-driver and direct-link probes passed 37 checks in the original
NeXTSTEP 3.1 guest with exit status zero, including original libc
floating-point calls. Selected Clang driver/target tests (10), M68k
code-generation tests (110), and M68k linker tests (4) passed.

Canonical acceptance passed with compiler code `230f51601c86`, assertions ON,
at `/mnt/build/llvm/metachicken-llvm`. Its Release archive is built from source
through `builtins-m68k-next-nextstep`. Normal and direct-link probes repeat all
37 guest checks with status zero. The relocated standard installation queries
its own archive and produces identical executables. All ten maintained target
runtime queries still resolve. Versioned `m68k-next-nextstep3.1` and
alternate-vendor `m68k-unknown-nextstep` spellings find the same compatible
archive; an existing version-specific or custom archive keeps priority.

The final shared suite passed 37 Clang, 110 M68k code-generation, and eight
linker tests. Fresh C, Objective-C, varargs, and unchanged original `echo`/`wc`
clients also built and ran with status zero. All 819 original SDK inputs remain
unchanged. This does not establish native FPU lowering, dynamic floating
environment behavior, or whole-source-tree acceptance.

Local evidence is under `/mnt/build/llvm/nextstep-bringup/floating-runtime/`:
`shared-acceptance.json` and `shared-staged-acceptance.json` record tool, archive,
source, SDK, executable, query and screenshot hashes. Final guest screenshots
are in `guest-runs/objc-shared/`; the earlier candidate/staged evidence remains
in `guest-runs/floating-runtime-candidate/`. The maintained probe is
`llvm/utils/nextstep/smoke-float.c`.

## Additional scope notes

- The builtins source list for M68k is generic C, so no assembly alias
  directives from `assembly.h` are exercised. If M68k assembly sources are
  added later, `assembly.h` may need the same `__MACH__` treatment.
- `comparedf2.c`/`comparesf2.c` keep the libgcc-compat `__cmpdf2`/`__cmpsf2`
  aliases ELF-only; all NeXT-required aliases (`__eqdf2`, `__nedf2`, ...) are
  unconditional and preserved.
