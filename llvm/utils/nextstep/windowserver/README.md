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
  -B /mnt/build/llvm/next98-compile-20261012/build \
  -DCMAKE_TOOLCHAIN_FILE="$PWD/llvm/utils/nextstep/windowserver/cmake/NeXTSTEPToolchain.cmake" \
  -DNEXT_BUILD_STAGE=DEVELOP \
  -DNEXT_SOURCE_ROOT=/home/blanham/projects/NeXT/references/original-source/NeXTDPS/ps-45.8 \
  -DNEXT_STARTUP_ROOT=/home/blanham/projects/NeXT/references/original-source/NeXTSrc/libc-34.1/libc/next/csu \
  -DNEXT_KERNEL_ROOT=/home/blanham/projects/NeXT/references/original-source/NeXTMach/mk-108.1 \
  -DNEXT_PUBLIC_INCLUDE_ROOT=/home/blanham/projects/NeXT/references/original-source/NeXTSrc/libc-34.1/usr.include \
  -DNEXT_COMPILER_INCLUDE_ROOT=/home/blanham/projects/NeXT/references/original-source/NeXTSrc/cc-31.1/include \
  -DNEXT_SYSROOT=/mnt/build/llvm/nextstep-bringup/sdk-nextstep31 \
  -DNEXT_TOOLCHAIN=/mnt/build/llvm/metachicken-llvm
ninja -C /mnt/build/llvm/next98-compile-20261012/build \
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
The build-only archival include overlay maps the old root-level `<mach.h>`
name through `adapters/mach.h` to the SDK's public `<mach/mach.h>` aggregate,
then includes the original NeXT `mach_extra.h` interface. The original
NeXTSrc `mach.h` pulls in private mk-108.1 `kern/mach_types.h` definitions,
while SDK Mach interface headers import their public counterparts; both sets
define structures such as `vm_statistics` under different guards. The adapter
keeps user-space declarations in the SDK's public interface and leaves the
original kernel include root available for legacy `nextdev/` and `sys/`
headers. The overlay also copies original `mach_extra.h` and `cthreads.h`, the
imported `rld.h`, and maps `<sys/loader.h>` to the unchanged SDK
`mach-o/loader.h`. Provenance records the adapter and SDK aggregate-header
hashes, the original compatibility headers, and the full NeXTMach header tree;
the kernel headers are watched for CMake regeneration. No replacement kernel
structures are fabricated.

Output-only adapters in `adapters/source-patches.json` require exact pinned
input hashes and unique replacement matches. They preserve the 32-bit
`StmRec.data` representation in `stream/unixfopen.c` and `product/ipcstream.c`,
remove contradictory private declarations for `AllocScreenPrivate`, `EventFlush`,
`ClearWdNRect`, and `TermNRects`, and retain the `readonly` qualifier on
`ipcStmProcs` across its header and local declaration. The NeXT Mach port
assignment is split into two statements that preserve both stored values while
removing a cast-lvalue. The bintree repairs align local prototypes with static
definitions, match the declared `const` operator-vector argument, and preserve
the externally referenced `WLAt` and `WLOffsetOf` symbols. The font builder
stores its pointer state explicitly in the existing 32-bit `string` fields,
and the graphics adapters split an extension-pointer cast-lvalue, convert
fixed-point coordinates before sending them to the floating-point trace helper,
export the trapezoid helper required by `product/start.order`, and remove a
redundant block-scope declaration. The M68k inline-assembly paths in
`mp/mpconv12.c` and `bitmap/bm34comp.c` retain their original GNU compiler
branches and select equivalent C operations under Clang; the rotate handles a
zero count without shifting by the word width, and the bitmap store retains
its 32-bit write and two-`pixel_t` pointer advance. Staging records each
adapter's input and output hashes; maintained tests check hash mismatch,
replacement count, header staging, unlisted-file passthrough, and the pinned
compatibility outputs.

At configure time, `generated/provenance.json` records source tree and manifest
hashes, the complete SDK tree, NeXTMach header tree, compatibility-header and
adapter hashes, the staging script hash, compiler/linker/archive tool hashes,
compiler-rt hash, and original startup object hash. A maintained identity test
modifies a temporary copy of the staging script and checks that the build
fingerprint changes. Ninja's CMake regeneration dependencies include the tools
and pinned build inputs; a changed tool or staging input updates the provenance
define in compile commands so target objects rebuild. Configure rejects build
directories that overlap the read-only DPS source, startup and kernel sources,
original compatibility-header trees, SDK, canonical toolchain, shared LLVM
source, or this project.

The latest `DEVELOP` archive sweep at source-adapter and staging fingerprint
`432827c2a4060bfd3c136cba5ae3cd1284410e935cef6db2d99d674d7b7def4c` used
shared Clang 24.0.0. The two new C fallback units were first built with:

```sh
ninja -C /mnt/build/llvm/next98-compile-20261012/build \
  nextstep-windowserver-manifest-tests \
  CMakeFiles/nextws_mp.dir/staged-source/mp/mpconv12.c.obj \
  CMakeFiles/nextws_bitmap.dir/staged-source/bitmap/bm34comp.c.obj
```

The full archive target compiled the other 213 C units and attempted all 9 raw
assembly units. Across these commands all 215 C units compiled and all 9 raw
assembly units failed. Twelve complete package archives were produced as
compile checkpoints: `bitmap` (9 objects), `devpattern` (18),
`fonts` (16), `graphics` (30), `language` (16), `mousekeyboard` (3),
`postscript` (7), `product` (23), `stodev` (4), `stream` (15, including two
pinned Adobe objects), `unix_product` (1), and `vm` (18). The product archive
SHA-256 is
`72117bd4c9f12678e20775f10e8c9458a1819e539d2c59c2b51a101cc4c65758`. These
archives are compile checkpoints only; they are not a linked WindowServer and
are not runtime acceptance.

The compiler gap remains reproducible independently: without the output-only
Clang fallbacks, the shared integrated assembler rejects M68k inline operands
`rorl %d1,%d0`, `movew %d1,%d0`, and `movel %d0, %a0@+` with
`unexpected token parsing operands`. The source adapters select equivalent C
operations for those two C files while leaving their original GNU compiler
branches intact. A standalone reproducer and exact command result are in
`/mnt/build/llvm/next98-compile-20261012/rollright-inline-asm-repro.c` and
`rollright-inline-asm-repro.log`.

The nine assembly sources remain untransformed in this branch and do not
assemble: `bintree/piece.030.s`, `mp/copyrect.030.s`, `coroutine/xfersun.s`,
`device/{blacktrap,whitetrap}.030.s`, `fp/{dpintmach,fixedmach}.030.s`, and
`pslib/{maxminsun,setjmpmach}.s`. A separate translator branch has a fail-closed
adapter for their Motorola syntax; it translates all nine originals, but the
shared assembler has accepted only two of nine translated units so far. Its
trap-only opt-in drops exactly two `.stabs` records per trap file, reported by
the translator; this does not claim debug fidelity or runtime acceptance. The
translator is not wired into this branch's CMake target yet.

The current source, SDK, NeXTMach header tree, toolchain, adapter and staging
script hashes, and build profile are recorded in
`/mnt/build/llvm/next98-compile-20261012/fresh-source-identity-receipt.json`.
Full-sweep failures, archive members, and hashes are in
`/mnt/build/llvm/next98-compile-20261012/archive-o0-inlineasm-fallbacks-receipt.json`,
with the full-sweep log in `archive-o0-inlineasm-fallbacks.log` and the targeted
compile log in `inline-asm-c-fallbacks.log`. The original `-g` and `-m68881`
profile remains enabled. No change was made to the read-only original source or
SDK.

Run the manifest and staging-safety checks with:

```sh
ninja -C /mnt/build/llvm/next98-compile-20261012/build \
  nextstep-windowserver-manifest-tests
```

The fixtures verify that an omitted declared source, a missing source file,
an input path escaping the source root, source-overlapping and symlinked output
paths, and a changed source hash are all rejected before staging.
`EXPORT`/`-O1` is an independent later validation profile, not a result of
this initial `-O0` checkpoint. No GNUstep substitute is used.
