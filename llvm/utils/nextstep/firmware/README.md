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

`NEXT_OPTIMIZATION_LEVEL` accepts `0` or `1` and defaults to `0`. To validate
the original O1 profile, configure a separate build directory with the same
source, SDK, and toolchain paths above, use `-DNEXT_OPTIMIZATION_LEVEL=1`, and
run the same Ninja targets. Keep the O0 and O1 build directories separate.
`helper-tests` exercises the default, both supported values, and rejection of
unsupported values. The standalone manifest records the selected level.

The target compiler flags use `--target=m68k-next-nextstep`, `-mcpu=M68040`,
GNU89, soft-float, common symbols, writable string literals, and the selected
optimization level. C and assembly compile actions receive the selected
`-O0` or `-O1`; generated `genassym.c` LLVM IR extraction remains at its
existing `-O1`. The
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
at the recorded `0x01000000` text address with 16-byte segment alignment. The
1988 ROM README describes a 65,536-byte 27C512 configuration. RELEASE040
enables `MEGABIT`: its original startup code selects a 1 Mbit EPROM and
128 KB CRC coverage. The maintained allocation gate and PROM packaging derive
capacity from the selected release: 128 KB with active `MEGABIT`, otherwise
64 KB (including explicit `MEGABIT=0`). The maintained guard measures
the virtual sizes of PROM-loadable Mach-O segments (`__TEXT`, `__DATA`, and any
other loadable segments), so `__DATA` includes zero-fill BSS. It excludes the
Mach-O header, load commands, and the known nonloaded `__LINKEDIT` symbol/debug
metadata, while reporting raw file and link-edit sizes separately. Other
segments are included in the allocation total; the package flattener rejects
segments it cannot emit.

The archived generic `size` utility groups Mach-O segment virtual sizes into
text, data, Objective-C, and other columns, then sums those columns. Its
`others` column can include a nonzero `__LINKEDIT`; that is not ROM-resident
memory in this build. The maintained gate therefore reports `__LINKEDIT`
separately and measures the PROM-loadable allocation instead of claiming to
reproduce that utility's total for files with linker metadata.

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
All three translated standalone units assemble, and the complete 19-member
`libsa.a` builds. Boot and diagnostics link with original memcpy and
driver-queried compiler-rt builtins; neither image has undefined symbols. No
raw-opcode substitution or source omission is used. The object checker records
the correct `lsr.l #8` bytes despite the disassembler printing zero (#101).
Pinned guest checks accept diagnostics startup and trap #13 return, and boot
startup followed by its handled second-stage read failure. Full kernel loading
and handoff remain open; these startup checks do not accept a complete boot.
LLVM issue #99's linker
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
The bounded guest startup checks above supplement this layout gate; complete
kernel handoff remains a separate acceptance requirement.

`rom-assembly-stage` preprocesses and translates the four remaining pinned
RELEASE040 units without changing the archive: MemoryTest (95 instructions),
POTUtils (76), fpu_utils (102), and locore (501). Their source and inventory
hashes are checked before emission. The shared compiler at `1d5e90a8ed2e`
assembles all four units, including the original immediate OR, MOVES, bit-field,
and FPU forms. ROM assembly keeps hardware FPU features enabled; ROM C keeps
its soft-float ABI. Translation does not substitute original instructions or
accept a linked monitor.

The RELEASE040 build now compiles all seven C objects that previously failed.
Pinned, output-only adapters translate cast-lvalue operations and inline
assembly, including the 16-bit status-register contract.
The original `subr/libc.s` now compiles through a pinned syntax adapter,
preserving all 245 instructions and 11 public definitions. The adapter also pins
its cframe/features headers and retains quoted data while removing Sun comments.
All four original assembly units now assemble with the shared compiler.

The O1 profile checkpoint on 2026-10-07 used shared compiler commit
`1d5e90a8ed2e`. Separate O1 and default-configured builds generated all 59
firmware compile actions: every action used `-O1` in the O1 build, and every
action used `-O0` in the build with no optimization option. All 25 standalone
objects and all 34 RELEASE040 objects compiled at O1 without omitting recipe
units. Boot and diagnostics linked as `MH_PRELOAD` images with 73,728-byte
loaded payloads each.

The first O1 RELEASE040 link exposed missing target inputs and interrupt entry
points. The ROM link now appends the same original memcpy object and compiler-rt
archive used by standalone links, resolving `___modsi3`, `___umodsi3`, and
`_memcpy`. The maintained adapter extracts the original interrupt entry
assembly from the unused static `intrSetUp` routine at file scope and marks its
five original static callees as used. Object tests verify that all five handler
and callee symbols are emitted and that the three ROM-referenced handlers begin
with the original MOVEM save, JSR, MOVEM restore, and RTE sequence, without a C
prologue. The complete O1 ROM link produces a 144,176-byte raw Mach-O file,
including 14,772 bytes of `__LINKEDIT` metadata. Its PROM-loadable footprint is
128,688 bytes: `__TEXT` is 99,744 bytes and `__DATA` is 28,944 bytes, including
31 bytes of BSS and one alignment byte beyond its 28,912 file-backed bytes.
At that checkpoint the historical 65,536-byte allocation guard rejected it.
That guard was subsequently corrected for RELEASE040's active `MEGABIT`
configuration (#116); see `llvm/docs/NeXTSTEPROMCapacityAcceptance.md` for the
new package evidence. The first actual source-ROM startup exposed large
address-register displacement truncation (#117). That compiler fix is now
integrated, and the source-built O1 ROM reaches an interactive monitor. Full
POST/boot was still open at that checkpoint. The original DMA header says the CSR must
be accessed as a 32-bit device on the 68040, and vendor ROM v66 performs a
longword read followed by a mask of `0x01000000` in the SCC wait path. The
maintained overlay stages `pot/POT.h` with only its two SCC/disk `dmacsr`
pointers made volatile; a pinned O1 source regression checks that the poll
loads a longword and masks the high-byte ENABLE bit. The input header's SHA-256
is `15f043d5b97aed676b9e6c64f2cd96a054442dbad96dd2f337811cc686a8c7fc`; the
DMA header and vendor-ROM hashes and instruction addresses are recorded below.
The later RTC/SCSI acceptance checkpoint below covers POST and disk-root boot.
The RTC test failure `0x91` (#125) is an old/new-chip register selection bug in
the ROM test: `RTC_SEC` at `0x20` is the old chip's seconds register, while the
new MCS1850 exposes the seconds counter least-significant byte at `RTC_CNTR3`
(`0x23`). The output-only adapter for pinned `pot/POT.c` (SHA-256
`6c9f7662e77483822f2271e173ce1ecf108996f48835221d4b0ea6a8cdf7b3aa`) uses
`RTC_STATUS & RTC_NEW_CLOCK` to select between those registers and preserves
the existing delay and retry limit. The register order is independently
documented by NeXTMach `next/clock.c`, which assembles the new chip's counter
from `CNTR0` through `CNTR3`. A maintained host regression demonstrates that
the original poll times out on the new counter's unchanged high byte while the
adapted poll sees its ticking low byte; it also checks the old-chip path and
that the archived source stays unchanged. The generated source receipt records
the input/output and adapter hashes plus both register addresses. Guest
acceptance now passes on the pinned default MCS1850 guest described below.
The independent NeXTMach reference is `mk-108.1/next/clock.c` (SHA-256
`67db915c80e9c79f89250a245666c72566bf3e39b0d9179c8611d2543cb3773c`): it
stores `tv_sec`'s low byte in `cntr3` and reconstructs seconds from `cntr0`
through `cntr3`. The QEMU source tree used for this guest was at
`cab637bf03bbf43eb458ba2116cba65473b9063b`; its `next-cube.c` defaults to
`mcs1850`, and its `next-rtc.c` reads the new counter as a big-endian value
(source SHA-256 `fdfe399e7a82f8840a33a6eff3476fc1f15d14cced9c96add6112c4557ce95fc`).
The SCSI adapter stages the seven `s5rp` pointers in pinned `dev/sc.c` as
pointers to volatile registers. Without this qualification, O1 combines the
two completion FIFO reads and reuses CHECK CONDITION status `2` as message
`2`, producing the reset loop in #126. Both O0/O1 object regressions require
two distinct byte reads, and source tests verify that only those seven
declarations change. Original sources remain untouched.

On 2026-10-11, the combined O1 RELEASE040 ROM passed all 100 helper tests
(580 assertions), full POST (`System test passed`), and disk boot of the
unchanged Mach 2.2 mk-108.28 disk through root mount and early userspace.
The comparison ROM reproduces `SCSI Unexpected msg:2` on the same pinned
machine and disk. Frozen evidence and limits are recorded in
`llvm/docs/NeXTSTEPROMRTCSCSIAcceptance.md`. Normal startup currently waits
at `netinfod`; a separate fresh `-s` disk boot reaches a root shell and
executes an echo command. This checkpoint does not accept a graphical desktop, every
device, the optional old RTC machine profile, or a source-built kernel.

The separate O1 standalone boot failure
was fixed by compiler commit `9a56f351eb9d` (#112): MOVEA.W incorrectly
sign-extended a large structure offset and corrupted the Ethernet buffer pointer.
A fresh normal-Clang-driver O1 build passes 91 helper tests (476 assertions) and
hands off to the unchanged Mach2.2 mk108.28 kernel. Frozen evidence is in
`guest-runs/next112-o1-fixed-20261007` under `/mnt/build/llvm/nextstep-bringup`.
This accepts standalone kernel handoff; it does not accept complete source-ROM
POST/boot, full-file EOF transfer, or userspace boot.

`ninja rom-package` depends on that monitor link and produces `mon.bin` (128 KB for RELEASE040),
`mon.srec` and `mon.prom`. The native Ruby packager checks the pinned original
`srec` and `srec2crc` algorithms, M68040 MH_PRELOAD segments, reset/CRC symbols,
and the release-derived loadable allocation limit. It separately checks
that initialized text/data fit the selected 64 KB or 128 KB physical PROM, then flattens those
bytes, zero-pads the PROM image, and updates the two original CRC fields only in
its output. Its receipt records raw Mach-O, loadable allocation, link-edit, and
output sizes/hashes, and leaves guest execution unaccepted. Format tests verify
that headers and link-edit metadata do not count toward the allocation budget,
while BSS and other loadable segments do. `ninja rom-package-probe` tests
packaging on a synthetic cross-linked format fixture; it does not replace or
accept the original monitor. The helper tests independently check CRC and
S-record bytes/checksums.

The historical `conf/config`, `conf/srec`, `conf/srec2crc`, `loadrom`, and
`loadice` executables are never executed or cross-run here. RELEASE040 manifest
and version generation use Ruby, as does the maintained packaging stage.
PROM programmer operations and ROM/device boot acceptance remain outstanding.

The hardware evidence for the #119 adapter is pinned to
`NeXTMach/mk-108.1/nextdev/dma.h` (SHA-256
`7d8cd4656561f05d3a8b5ff34c5a26eb3e3f19ef242ac1dd51320dec67c71aae`), whose
26-Sep-89 history says the DMA CSR responds as a 32-bit device and must be
accessed that way on the 68040, and `Rev_2.5_v66.BIN` (SHA-256
`1b753890b67095b73e104c939ddf62eca9e7d0aedde5108e3893b0ed9d8000a4`), whose
SCC wait path at `0x0100416e` loads a longword through the CSR pointer and at
`0x01004170` masks `0x01000000`. The sound-output DMA pointer is already
volatile in the archived C source and is not part of this adapter.

Build logs and generated manifests are under `build/`; `build/rom/RELEASE040/
generated/assym.inputs.json` is the target-layout and input-hash receipt.

Generated `standalone/generated/bootvers.c` and `diagvers.c` retain the
archived `SGS_VERS[160]` text and `VERS_NUM` value `"108"`, then include the
full maintained LLVM overlay Git revision inside `SGS_VERS`; dirty worktrees
are marked `(dirty)`. CMake rejects a missing or malformed revision and tracks
the checked-out `HEAD` and active ref so Ninja refreshes the identity after a
new commit.
The dirty marker is sampled at configuration time. Changes to the maintained
adapters also trigger configuration; edits outside those dependencies require
reconfiguration to refresh the marker.
