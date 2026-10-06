# Original NeXT WindowServer and Display PostScript overlay

This is the initial external CMake/Ninja project for LLVM issue #98. It reads
the original `NeXTDPS/ps-45.8` source tree and NeXTSTEP 3.1 SDK without changing
either one. Generated staging files, archives, logs, and provenance receipts
belong in a separate build directory below `/mnt/build/llvm/`.

The pinned `make-config` selects MC68020, Mach, and the 68881 floating-point
unit. `DEVELOP` preserves `-g -m68881` and builds at `-O0`; `EXPORT` maps the
archived `-O -g -m68881` profile to Clang `-O1`. Both keep `-m68881`, which
Clang lowers to the explicit `+isa-68881` target feature. The overlay also uses
GNU89 and common symbols to retain the old compiler's language and tentative
definition behavior.

The checked-in manifest is derived from the top-level `make-config`,
`makefile.common`, and all 18 package/product Makefiles. In `DEVELOP` it names
215 C files, 9 assembly files, and two opaque stage-specific Adobe object
inputs. It records the original package flags, all declared headers and misc
inputs, operator/name-table generator inputs and outputs, the configured
MC68020/Mach profile, and the product initialization PostScript list. The
manifest pins SHA-256 values for its inputs and the complete 7.7 MB DPS source
tree identity.

Configure and attempt every original package archive at `-O0`:

From the LLVM checkout root:

```sh
cmake -G Ninja \
  -S llvm/utils/nextstep/windowserver \
  -B /mnt/build/llvm/nextstep-bringup/windowserver-98-20261005/build \
  -DCMAKE_TOOLCHAIN_FILE=llvm/utils/nextstep/windowserver/cmake/NeXTSTEPToolchain.cmake \
  -DNEXT_BUILD_STAGE=DEVELOP \
  -DNEXT_SOURCE_ROOT=/home/blanham/projects/NeXT/references/original-source/NeXTDPS/ps-45.8 \
  -DNEXT_STARTUP_ROOT=/home/blanham/projects/NeXT/references/original-source/NeXTSrc/libc-34.1/libc/next/csu \
  -DNEXT_KERNEL_ROOT=/home/blanham/projects/NeXT/references/original-source/NeXTMach/mk-108.1 \
  -DNEXT_PUBLIC_INCLUDE_ROOT=/home/blanham/projects/NeXT/references/original-source/NeXTSrc/libc-34.1/usr.include \
  -DNEXT_COMPILER_INCLUDE_ROOT=/home/blanham/projects/NeXT/references/original-source/NeXTSrc/cc-31.1/include \
  -DNEXT_SYSROOT=/mnt/build/llvm/nextstep-bringup/sdk-nextstep31 \
  -DNEXT_TOOLCHAIN=/mnt/build/llvm/metachicken-llvm
ninja -C /mnt/build/llvm/nextstep-bringup/windowserver-98-20261005/build \
  -k 0 nextstep-windowserver-archives
```

`-k 0` keeps Ninja building other files and package groups after a source
failure. The resulting `libnextstep-windowserver-*.a` files are compile
checkpoints only. The CMake project does not link the WindowServer executable
or claim it can run.

`cmake/NeXTSTEPToolchain.cmake` selects only the external M68k target compiler,
assembler, SDK sysroot, and LLVM archive tools. It does not add the modern
NeXTSTEP soft-float policy. For assembly, the staging step copies original
bytes to output-only `.S` files so Clang runs the historical preprocessor path
before assembling them. The initial static archives omit the old linker's
post-assembly `-r -x` local-symbol stripping step; they are not link acceptance.

The original `update_registered_names` script generates C and PostScript from
the package name headers. CMake invokes it as a host stage when `csh` is
available. On the initial host `csh` is absent, so the stage records that limit
and compiles against the hash-pinned generated files already present in the
source tree. The host outputs are never run as M68k target programs. The
`nextstep-windowserver-host-generators` target prints `UNSUPPORTED` when csh
is unavailable. Inspect `build/staged-source/stage-status.json` for details.

The original `product/Makefile` makes `PS.VM` by running
`DEVELOP-$(OBJTAG)/PS` with its `makevm.ps` program, memory flags, stream key,
and version. This overlay stages and hashes the exact initialization inputs,
and `nextstep-windowserver-psvm` reports the guest-runner requirement. PS.VM
generation remains unsupported until a linked target PS executable and a
reproducible NeXTSTEP 3.1 guest runner are available.

The original product link also takes `pscrt0.o` from the NeXTSrc `csu`
directory rather than the SDK's regular `crt0.o`. The manifest and provenance
receipt pin that original object, its `csu/Makefile`, and `crt0.s`/
`init_shlibs.c` recipe inputs. This compile checkpoint does not substitute the
SDK startup object or rebuild the historical partial link.

The compile includes original NeXTMach `mk-108.1` headers for the historical
`nextdev/` and `sys/` include namespaces that the SDK no longer installs.
The build-only archival include overlay copies original NeXTSrc `mach.h`,
`mach_extra.h`, and `cthreads.h`, plus the imported `rld.h`; it also maps the
old `<sys/loader.h>` include name to the unchanged SDK `mach-o/loader.h`.
Those exact compatibility headers and the full NeXTMach header-source tree
are hashed in provenance; the kernel headers are watched for CMake
regeneration. No replacement kernel structures are fabricated.

At configure time, `generated/provenance.json` records source tree and manifest
hashes, the complete SDK tree, NeXTMach header tree, and compatibility-header
hashes, compiler/linker/archive tool hashes,
compiler-rt hash, and original startup object hash. Ninja's CMake regeneration
dependencies include the tools and pinned build inputs; a changed tool updates
the provenance define in compile commands so target objects rebuild. Configure
rejects build directories that overlap the read-only DPS source, startup and
kernel sources, original compatibility-header trees, SDK, canonical toolchain,
shared LLVM source, or this project.

The first full `DEVELOP` attempt with the refreshed shared compiler attempted
all 215 C and 9 assembly units. It compiled 179 C units and failed 36 C units
plus all 9 assembly units; four package archives were rebuilt. The failed unit
list and archive hashes are recorded in `archive-o0-final-receipt.json` in the
build directory. A representative C unit succeeds with `-g0` but the
historical `-g` build hits non-absolute `.uleb128` expressions, so the original
debug profile remains enabled and those failures stay visible.

Run the manifest and staging-safety checks with:

```sh
ninja -C /mnt/build/llvm/nextstep-bringup/windowserver-98-20261005/build \
  nextstep-windowserver-manifest-tests
```

The fixtures verify that an omitted declared source, a missing source file,
an input path escaping the source root, source-overlapping and symlinked output
paths, and a changed source hash are all rejected before staging.
`EXPORT`/`-O1` is an independent later validation profile, not a result of
this initial `-O0` checkpoint. No GNUstep substitute is used.
