# IA16 compiler-rt builtins build and soft-float acceptance

## Integrated LLVM build

Configure the LLVM build with `clang/cmake/caches/IA16Builtins.cmake` (or apply
that initial-cache file while reconfiguring an existing Ninja build):

```sh
cmake -C "$SOURCE_ROOT/clang/cmake/caches/IA16Builtins.cmake" \
  -S "$SOURCE_ROOT/llvm" -B "$TOOLCHAIN_BUILD"
ninja -C "$TOOLCHAIN_BUILD" builtins-ia16-none-elf
```

The standard runtimes machinery builds the `builtins-ia16-none-elf` target with
the toolchain's Clang and archiver. It places the archive beneath that build's
resource root, as reported by `"$TOOLCHAIN_BUILD/bin/clang" -print-resource-dir`,
at `lib/baremetal/libclang_rt.builtins-ia16.a`.
For existing runtime consumers, it also creates a relative compatibility
symlink at `TOOLCHAIN_BUILD/lib/libclang_rt.builtins-ia16.a`.
To stage the installed runtime, run:

```sh
DESTDIR="$STAGE_ROOT" ninja -C "$TOOLCHAIN_BUILD" \
  install-builtins-ia16-none-elf
```

The staged archive is beneath
`STAGE_ROOT/<configured-install-prefix>/lib/clang/<version>/lib/baremetal` and
can be moved with that prefix to another installation root. `LLVM_BUILTIN_TARGETS`
routes compiler-rt's builtins into these standard targets; the rest of
compiler-rt does not need to be enabled as an LLVM runtime.
The install target also stages the legacy `lib/libclang_rt.builtins-ia16.a`
path as a relative symlink into the resource directory.

The profile selects the 8086 small-model near-call ABI. Its archive must only
be used for that memory model; the driver rejects models without a matching
archive.

## Standalone build for runtime validation

Build the complete archive with `bash build.sh SOURCE_ROOT TOOL_ROOT NEW_BUILD_ROOT`.
`TOOL_ROOT` contains the maintained IA-16 compiler in `bin/clang`; the build
directory must not already exist. The command configures compiler-rt's standard
`builtins` target with `compiler-rt/cmake/caches/IA16Builtins.cmake`. The
archive is emitted at `NEW_BUILD_ROOT/lib/baremetal/libclang_rt.builtins-ia16.a`;
`NEW_BUILD_ROOT/lib/libclang_rt.builtins-ia16.a` is a relative compatibility
symlink.

The target uses compiler-rt's maintained `ia16_SOURCES` list: generic builtins,
including soft floating point, plus the existing 8086 IA-16 assembly overrides.
It does not assemble a hand-picked archive.

To install into `TOOL_ROOT` for the compiler's normal resource-directory lookup,
run `DESTDIR="$TOOL_ROOT" ninja -C "$NEW_BUILD_ROOT" install-builtins`. The CMake
install prefix is `/`, and the configured install path is taken from the
compiler's `-print-resource-dir` result relative to `TOOL_ROOT`; this puts the
archive under `TOOL_ROOT/lib/clang/<version>/lib/baremetal` without hardcoding
the version. For a relocatable staged install, set `DESTDIR` to an empty staging
directory; its `lib/clang/<version>/lib/baremetal` tree can then be moved under
another prefix.

Run `python3 verify.py --tools TOOL_ROOT --archive ARCHIVE --sysroot SYSROOT
--dos-link-script DOS_COM_SCRIPT --dosbox DOSBOX_X --out NEW_OUTPUT_DIRECTORY`.
SYSROOT must contain target include and lib directories, generic newlib headers
under include/newlib, and a working DOS startup/runtime. DOS_COM_SCRIPT must be
the sysroot's LLD-compatible tiny-model linker script (without implicit GCC libs).
The output directory must not already exist. No installed tools or libraries are
replaced. DOSBox-X runs at its 8086 CPU setting and writes output plus exact DOS
exit checks for each executable. `results.json` records hashes and all verdicts.

The five lanes check:

* snprintf signed long-long, truncation, and floating formatting;
* binary32/binary64 arithmetic, ordered and NaN comparisons, conversions;
* a deliberately wrong addition expectation, which must exit 70;
* compiler-rt abort, whose INT3 handler returns twice and terminates on the third
  trap, proving that a returning handler cannot make the abort hook return;
* a replacement abort hook that returns, which the same harness rejects at exit 71.

The INT3 handler restores the original vector before terminating. The five lanes run in one
fresh DOSBox-X instance, so the fixture does not change a persistent DOS
installation. These are bounded arithmetic samples, not exhaustive IEEE-754
rounding, subnormal, exception-flag, or libm conformance tests.
