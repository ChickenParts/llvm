# External NeXT firmware build overlay

This project keeps the archived NeXTMach and NeXTROM trees read-only and builds
from their original source manifests. It requires CMake's Ninja generator,
Ruby, the NeXTSTEP 3.1 SDK, and an explicit maintained LLVM toolchain. All
generated files go into the selected build directory under `/mnt/build/llvm`.

Configure with the explicit source roots and toolchain:

```sh
LLVM_SOURCE=/path/to/metachicken-source
cmake -G Ninja \
  -S "$LLVM_SOURCE/llvm/utils/nextstep/firmware" \
  -B /mnt/build/llvm/nextstep-bringup/firmware-overlay-20261005/build \
  -DNEXT_MACH_ROOT=/home/blanham/projects/NeXT/references/original-source/NeXTMach/mk-108.1 \
  -DNEXT_ROM_ROOT=/home/blanham/projects/NeXT/references/original-source/NeXTROM \
  -DNEXT_LIBC_ROOT=/home/blanham/projects/NeXT/references/original-source/NeXTSrc/libc-34.1/libc \
  -DNEXT_SYSROOT=/mnt/build/llvm/nextstep-bringup/sdk-nextstep31 \
  -DNEXT_TOOLCHAIN_ROOT=/mnt/build/llvm/metachicken-llvm \
  -DNEXT_OPTIMIZATION_LEVEL=0
ninja -C /mnt/build/llvm/nextstep-bringup/firmware-overlay-20261005/build helper-tests
ninja -C /mnt/build/llvm/nextstep-bringup/firmware-overlay-20261005/build standalone-assembly-stage
ninja -C /mnt/build/llvm/nextstep-bringup/firmware-overlay-20261005/build boot diagnostics
ninja -C /mnt/build/llvm/nextstep-bringup/firmware-overlay-20261005/build release040
```

The target compiler flags use `--target=m68k-next-nextstep`, `-mcpu=M68040`,
GNU89, soft-float, common symbols, writable string literals, and `-O0`. The
standalone rules preserve `stand/Makefile`'s fixed addresses, source groups,
`libsa.a` member order, and startup/version/link inputs. The old `-bsd` dialect
flag is represented as `-std=gnu89`. Boot and diagnostics version C files are
generated from the archived `bootvers.c` and `diagvers.c` contents; this keeps
the recorded version bytes without inventing a new timestamp or invoking the
historical `vers_string` Mach-O tool.

Standalone `_memcpy` comes from the original NeXTSrc `libc/next/ansi/memcpy.s`
and stays outside the historical 19-member `libsa.a`. Its source and original
`.s.o` preprocessing recipe are SHA-256 pinned; the maintained adapter writes
only preprocessed, translated, and provenance files below the selected build
directory. Both `-nostdlib` links query the configured Clang for its
`m68k-next-nextstep` M68040 compiler-rt archive, check that it defines
`___modsi3` and `___umodsi3`, then pass it explicitly after `libsa.a` and the
separate `memcpy.o`.

For RELEASE040, the host-side Ruby parser reads `conf/RELEASE040`, `conf/files`,
and `conf/files.next`. It selects `standard` rows and optional rows enabled by
the release, preserves source order, and deduplicates repeated files such as
`dev/dma.c`. The target build applies its option defines and links the monitor
at the recorded `0x01000000` text address with 16-byte segment alignment. A
post-link guard rejects raw Mach-O files larger than the historical 65536-byte
limit. This is a conservative file-size gate, not a flattened PROM payload
size check.

The ROM `assym.h` is derived without running a target executable. Ruby invokes
the configured Clang to compile the unmodified `sys/genassym.c` to optimized
LLVM IR for `m68k-next-nextstep` with the RELEASE040 defines. It accepts only
the big-endian 32-bit M68k target layout, then extracts the constant arguments
to the original `printf` calls. Its include search order matches ROM object
compilation: generated headers, NeXTROM, then NeXTMach. The generated evidence
records the target triple and data layout, Clang version, output hashes, and
SHA-256 hashes for all 54 source/header inputs reported by Clang's dependency
scan. The extracted header contains all 42 original macros, including
`SIZEOFNVRAM=32` and `MG_nofault=0x1a4`.

The 2026-10-05 `-O0` Ninja attempts use `-ffreestanding`, which accepts the
archived firmware entry-point signatures, and keeps historical incompatible
pointer warnings visible without treating them as fatal. The maintained C
adapter now compiles `stand/en.c`, `stand/sys.c`, and `stand/diagnostics.c`.
It corrects the incomplete `struct u_char` declaration to match the original
`tftp.c` definition, matches `dlook`'s static definition, and translates the
inline register spelling and MOVEM masks without changing their registers.
Each input is SHA-256 pinned; transformed sources and their provenance live
only in the build tree. Original quoted-header lookup is retained. Adapter
tests reject modified inputs and output paths overlapping the source archive.

All three standalone assembly units now preprocess and translate independently
through `standalone-assembly-stage`, with pinned inputs, exact dependency-set
checks, historical `ASSEMBLER` handling and instruction/data inventories. The
original inventories remain 66/4/286 instructions and 15/0/272 data bytes.
The translated `misc.o` assembles; missing M68k MC operations still block
`sacrt0.o`, `libc.o`, `libsa.a`, boot and diagnostics (LLVM issue #100). No
raw-opcode substitution or source omission is used. The object checker records
the correct `lsr.l #8` bytes despite the disassembler printing zero (#101).
No successful boot or diagnostics link is claimed. LLVM issue #99's linker
fix supports static M68k `MH_PRELOAD` output, named `-segaddr` addresses,
`-seg1addr`/`-image_base`, and `-segalign`. Payload starts immediately after
the external header; segment sizes are padded independently. The supported
payload segments are `__TEXT` and `__DATA`, with `__LINKEDIT` metadata.
Unsupported segments and fixed-VM library dependencies are rejected. Referenced
legacy text/data boundary aliases are exported as section symbols when sections
exist. Both standalone link rules
now request `_entry` explicitly and reject outputs unless they are big-endian
M68040 `MH_PRELOAD` files with external headers, the recorded text address,
contiguous text/data payload, and the entry at the first loaded instruction.
The payload must begin within the original loader's initial 1024-byte read;
segment alignment must not move the first payload outside that buffer.
The text/data payload must cover the buffered copy and leave a positive second
read, as required by the unmodified `copyunix` routine. This loader-specific
gate is separate from general `MH_PRELOAD` or ROM layout validation.
An explicit linker `-e` sets `LC_UNIXTHREAD` for consumers that honor it;
the original standalone loader instead enters at the first segment's address,
so the boot/diagnostics gate independently requires `_entry` at that address.
Passing this layout check will still require guest execution acceptance.

The RELEASE040 keep-going build printed 34 of 35 planned actions and failed 12
object rules. Its target-derived assym generation succeeds; the target C and
assembly attempt still stops before monitor link. The main blockers include
historical lvalue-cast expressions in `dev/km.c` and `subr/prf.c`, incomplete
`struct u_char` uses, old assembler syntax in `sys/locore.s`, `subr/libc.s`,
and POT assembly, plus inline assembly operands rejected by the maintained
assembler. The receipt records exact failed object rules, compiler diagnostics,
tool identities, source and configuration hashes, and whether a link stage ran.
No `mon` output was linked, so the raw Mach-O file-size gate, S-record
generation, CRC, PROM programming, and hardware loading were not run.

The historical `conf/config`, `conf/srec`, `conf/srec2crc`, `loadrom`, and
`loadice` executables are Mach-O host tools from the original environment and
are never executed or cross-run here. The configured host phase is the fixed
RELEASE040 Ruby manifest/version generation only. S-record/CRC conversion and
programmer operations remain explicit unsupported stages. In particular,
the CRC routine is M68k assembly and is not presented as a native host tool.
Even a passing raw Mach-O file-size gate would not establish the size or
contents of a flattened PROM payload.

Build logs and generated manifests are under `build/`; `build/rom/RELEASE040/
generated/assym.inputs.json` is the target-layout and input-hash receipt.
